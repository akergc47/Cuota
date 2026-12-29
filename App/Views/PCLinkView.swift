import SwiftUI
import AVFoundation
import Network

// MARK: - Vincular con Cuota para PC
// La PC muestra un QR con su dirección en la red local y una clave de un solo uso
// (cuota://pc?h=192.168.1.5:47821&t=CLAVE). El iPhone lo escanea y se vincula; desde ahí
// la sincronización es automática (ver PCSync).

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

struct PCLinkView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var sync = PCSync.shared
    var initial: URL? = nil

    @State private var target: PCTarget? = nil
    @State private var scanning = false
    @State private var pairing = false
    @State private var error: String? = nil
    @State private var confirmUnpair = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Sincronizar con Cuota para PC", systemImage: "arrow.triangle.2.circlepath").font(.headline)
                    Text("Vincula una vez y cada gasto, pago, dibujo o tatuaje que agregues, cambies o borres en el iPhone o en la PC aparece solo en el otro.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            if let p = sync.pairing {
                Section {
                    LabeledContent("PC", value: p.pcName)
                    LabeledContent("Última vez", value: lastText)
                    if let status = statusText {
                        Text(status).font(.footnote).foregroundStyle(statusColor)
                    }
                    Button {
                        Task { await sync.syncNow(force: true) }
                    } label: {
                        HStack {
                            Label("Sincronizar ahora", systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            if sync.phase == .working { ProgressView() }
                        }
                    }
                } header: {
                    Text("Vinculado")
                }
            }

            if let target {
                Section {
                    LabeledContent("PC", value: "\(target.host):\(target.port)")
                    Button {
                        Task { await pair(target) }
                    } label: {
                        HStack {
                            Label(pairing ? "Vinculando…" : "Vincular con esta PC", systemImage: "link")
                            Spacer()
                            if pairing { ProgressView() }
                        }
                    }
                    .disabled(pairing)
                } footer: {
                    Text("El iPhone y la PC deben estar en el mismo Wi-Fi.")
                }
            }

            Section {
                Button {
                    scanning = true
                } label: {
                    Label(sync.pairing == nil ? "Escanear el código de la PC" : "Vincular con otra PC", systemImage: "qrcode.viewfinder")
                }
                if sync.pairing != nil {
                    Button("Dejar de sincronizar", role: .destructive) { confirmUnpair = true }
                }
            } footer: {
                if let error { Text(error).foregroundStyle(.red) }
                else if sync.pairing == nil { Text("En la PC abre Configuración › Vincular tu iPhone para ver el código.") }
            }

            Section("Qué se sincroniza") {
                Label("Gastos y recibos, con pagos, precios y uso", systemImage: "creditcard")
                Label("Dibujos y tatuajes, con anticipos y entregas", systemImage: "paintpalette")
                Label("Precios del Estudio y stock de cuadros", systemImage: "tag")
                Text("El ahorro y la configuración se quedan en cada equipo. Si cambias lo mismo en los dos, se queda el cambio más reciente.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Cuándo") {
                Text("Mientras Cuota esté abierta en la PC y los dos estén en el mismo Wi-Fi: al abrir la app, cada vez que cambias algo y cada 15 segundos mientras la usas. Fuera de casa tus cambios se guardan y se pasan al volver.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(ThemeBackground(theme: store.data.settings.background))
        .navigationTitle("Sincronizar con PC")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scanning) {
            QRScannerSheet { text in
                scanning = false
                if let t = PCTarget(text) {
                    target = t; error = nil
                } else {
                    error = "Ese código no es de Cuota para PC."
                }
            }
        }
        .confirmationDialog("¿Dejar de sincronizar con la PC?", isPresented: $confirmUnpair, titleVisibility: .visible) {
            Button("Dejar de sincronizar", role: .destructive) { sync.unpair() }
        } message: {
            Text("Tus datos se quedan como están en los dos. Para volver a sincronizar, escanea el código de la PC otra vez.")
        }
        .onAppear {
            if let initial, target == nil { target = PCTarget(initial.absoluteString) }
        }
    }

    private var lastText: String {
        guard let d = sync.lastSync else { return "Todavía no" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }

    private var statusText: String? {
        switch sync.phase {
        case .idle, .working: return nil
        case .ok: return "Todo al día."
        case .away: return "No encuentro la PC en esta red. Tus cambios se pasarán cuando el iPhone y la PC estén en el mismo Wi-Fi con Cuota abierta en la PC."
        case .failed(let m): return m
        }
    }

    private var statusColor: Color {
        switch sync.phase {
        case .ok: return .green
        case .failed: return .red
        default: return .secondary
        }
    }

    private func pair(_ t: PCTarget) async {
        pairing = true; error = nil
        defer { pairing = false }
        do {
            try await sync.pair(with: t)
            target = nil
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
