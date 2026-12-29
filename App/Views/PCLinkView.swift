import SwiftUI
import AVFoundation
import Network

// MARK: - Conexión con Cuota para PC
// La PC muestra un QR con su dirección en la red local y una clave de un solo uso
// (cuota://pc?h=192.168.1.5:47821&t=CLAVE). El iPhone lo escanea y manda sus datos.

struct PCTarget: Equatable {
    let host: String
    let port: UInt16
    let token: String

    init?(_ text: String) {
        guard let comps = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              comps.scheme == "cuota", comps.host == "pc",
              let h = comps.queryItems?.first(where: { $0.name == "h" })?.value,
              let t = comps.queryItems?.first(where: { $0.name == "t" })?.value,
              t.count >= 16, t.allSatisfy({ $0.isHexDigit }) else { return nil }
        let parts = h.split(separator: ":")
        guard parts.count == 2, let port = UInt16(parts[1]) else { return nil }
        let ip = String(parts[0])
        // Solo direcciones de una red local: 10.x, 172.16–31.x, 192.168.x
        let o = ip.split(separator: ".").compactMap { Int($0) }
        guard o.count == 4, o.allSatisfy({ (0...255).contains($0) }),
              o[0] == 10 || (o[0] == 172 && (16...31).contains(o[1])) || (o[0] == 192 && o[1] == 168) else { return nil }
        host = ip
        self.port = port
        token = t
    }
}

/// Lo que se manda a la PC: por ahora gastos con sus pagos y los encargos sin terminar.
struct PCSyncEnvelope: Encodable {
    var format = "cuota-sync-1"
    var sentAt = Date()
    var device: String
    var appVersion: String
    var data: AppData
}

enum PCLink {
    static func payload(from data: AppData) -> AppData {
        var d = data
        d.savings = SavingsData()
        d.studio.jobs = d.studio.jobs.filter { !$0.finished }
        return d
    }

    static func encode(_ data: AppData) throws -> Data {
        let env = PCSyncEnvelope(
            device: UIDevice.current.name,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            data: payload(from: data))
        return try SharedStore.encoder().encode(env)
    }

    /// POST por TCP con Network.framework (la red local no pasa por App Transport Security).
    static func send(_ body: Data, to target: PCTarget) async throws -> String {
        let conn = NWConnection(host: NWEndpoint.Host(target.host), port: NWEndpoint.Port(rawValue: target.port)!, using: .tcp)
        let head = "POST /sync HTTP/1.1\r\nHost: \(target.host):\(target.port)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nX-Cuota-Token: \(target.token)\r\nConnection: close\r\n\r\n"
        var request = Data(head.utf8)
        request.append(body)
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            var finished = false
            let lock = NSLock()
            func finish(_ r: Result<String, Error>) {
                lock.lock(); defer { lock.unlock() }
                guard !finished else { return }
                finished = true
                conn.cancel()
                cont.resume(with: r)
            }
            var received = Data()
            func receive() {
                conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { chunk, _, done, error in
                    if let chunk { received.append(chunk) }
                    if done || error != nil {
                        let text = String(decoding: received, as: UTF8.self)
                        let status = Int(text.split(separator: " ").dropFirst().first ?? "") ?? 0
                        let message = text.components(separatedBy: "\r\n\r\n").dropFirst().joined()
                        let human = (try? JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any])?["message"] as? String
                        if status == 200 { finish(.success(human ?? "La PC recibió tus datos.")) }
                        else if status > 0 { finish(.failure(LinkError.rejected(human ?? "La PC respondió con un error (\(status))."))) }
                        else { finish(.failure(LinkError.noAnswer)) }
                    } else {
                        receive()
                    }
                }
            }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    conn.send(content: request, completion: .contentProcessed { error in
                        if let error { finish(.failure(error)) } else { receive() }
                    })
                case .failed(let e): finish(.failure(e))
                case .waiting(let e):
                    // Sin permiso de red local o la PC no está en la misma red.
                    DispatchQueue.global().asyncAfter(deadline: .now() + 6) { finish(.failure(LinkError.waiting(e.localizedDescription))) }
                default: break
                }
            }
            conn.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 60) { finish(.failure(LinkError.noAnswer)) }
        }
    }

    enum LinkError: LocalizedError {
        case rejected(String), noAnswer, waiting(String)
        var errorDescription: String? {
            switch self {
            case .rejected(let m): return m
            case .noAnswer: return "La PC no respondió. Revisa que los dos estén en el mismo Wi-Fi y que la ventana del código siga abierta."
            case .waiting: return "No se pudo llegar a la PC. Si apareció el permiso de red local, acéptalo y vuelve a tocar Enviar. Revisa también que la PC y el iPhone estén en el mismo Wi-Fi."
            }
        }
    }
}

struct PCLinkView: View {
    @EnvironmentObject var store: AppStore
    var initial: URL? = nil

    @State private var target: PCTarget? = nil
    @State private var scanning = false
    @State private var sending = false
    @State private var result: String? = nil
    @State private var error: String? = nil

    var body: some View {
        let payload = PCLink.payload(from: store.data)
        let pending = payload.studio.jobs
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Manda tus datos a Cuota para PC", systemImage: "desktopcomputer").font(.headline)
                    Text("En la PC abre Configuración › Conectar con iPhone para ver el código. El iPhone y la PC deben estar en el mismo Wi-Fi.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Qué se envía") {
                LabeledContent("Gastos y recibos", value: "\(payload.subscriptions.count)")
                LabeledContent("Pagos registrados", value: "\(payload.subscriptions.reduce(0) { $0 + $1.payments.count })")
                LabeledContent("Dibujos pendientes", value: "\(pending.filter { $0.kind == .drawing }.count)")
                LabeledContent("Tatuajes pendientes", value: "\(pending.filter { $0.kind == .tattoo }.count)")
                Text("Incluye cuándo y cuánto pagas, el uso de cada gasto y tus precios del Estudio. El ahorro no se envía por ahora.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section {
                if let target {
                    LabeledContent("PC", value: "\(target.host):\(target.port)")
                    Button {
                        Task { await send(to: target) }
                    } label: {
                        HStack {
                            Label(sending ? "Enviando…" : "Enviar a la PC", systemImage: "paperplane.fill")
                            Spacer()
                            if sending { ProgressView() }
                        }
                    }
                    .disabled(sending)
                    Button("Escanear otro código") { scanning = true }
                } else {
                    Button {
                        scanning = true
                    } label: {
                        Label("Escanear el código de la PC", systemImage: "qrcode.viewfinder")
                    }
                }
            } footer: {
                if let result { Text(result).foregroundStyle(.green) }
                if let error { Text(error).foregroundStyle(.red) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ThemeBackground(theme: store.data.settings.background))
        .navigationTitle("Conectar con PC")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scanning) {
            QRScannerSheet { text in
                scanning = false
                if let t = PCTarget(text) {
                    target = t; error = nil; result = nil
                } else {
                    error = "Ese código no es de Cuota para PC."
                }
            }
        }
        .onAppear {
            if let initial, target == nil { target = PCTarget(initial.absoluteString) }
        }
    }

    private func send(to target: PCTarget) async {
        sending = true; error = nil; result = nil
        defer { sending = false }
        do {
            let body = try PCLink.encode(store.data)
            result = try await PCLink.send(body, to: target)
            self.target = nil   // la clave de la PC sirve una sola vez
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = error.localizedDescription
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Escáner de códigos QR

struct QRScannerSheet: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var denied = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if denied {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.fill").font(.largeTitle)
                        Text("Cuota necesita la cámara para leer el código.").multilineTextAlignment(.center)
                        Button("Abrir Ajustes") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .foregroundStyle(.white)
                    .padding()
                } else {
                    QRScannerView(onCode: onCode).ignoresSafeArea()
                    RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.8), lineWidth: 3)
                        .frame(width: 250, height: 250)
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("Escanea el código de la PC")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .task {
                switch AVCaptureDevice.authorizationStatus(for: .video) {
                case .authorized: denied = false
                case .notDetermined: denied = !(await AVCaptureDevice.requestAccess(for: .video))
                default: denied = true
                }
            }
        }
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let c = ScannerController()
        c.onCode = onCode
        return c
    }

    func updateUIViewController(_ uiViewController: ScannerController, context: Context) {}

    final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCode: ((String) -> Void)?
        private let session = AVCaptureSession()
        private var preview: AVCaptureVideoPreviewLayer?
        private var done = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            preview = layer
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview?.frame = view.bounds
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { if !s.isRunning { s.startRunning() } }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { if s.isRunning { s.stopRunning() } }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let text = obj.stringValue else { return }
            done = true
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onCode?(text)
        }
    }
}
