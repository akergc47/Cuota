import Foundation
import Network
import UIKit

// MARK: - Conexión con Cuota para PC
// El iPhone se vincula una vez escaneando el código QR de la PC. Desde ahí, mientras Cuota
// está abierta en el iPhone, pregunta a la PC cada pocos segundos si hay algo nuevo y le
// manda sus cambios. Todo va por el Wi-Fi de casa, sin pasar por internet.

struct PCPairing: Codable, Equatable {
    var host: String
    var port: UInt16
    var key: String
    var pcID: String
    var pcName: String
    var pairedAt: Date
}

/// Peticiones HTTP sencillas por TCP con Network.framework (la red local no pasa por App Transport Security).
enum PCHTTP {
    struct Reply {
        let status: Int
        let body: Data
        let remoteHost: String?
        let remotePort: UInt16?
    }

    enum Failure: LocalizedError {
        case unreachable
        case noAnswer
        case rejected(String)

        var errorDescription: String? {
            switch self {
            case .unreachable: return "No encontré la PC. Revisa que Cuota esté abierta en la PC y que los dos estén en el mismo Wi-Fi."
            case .noAnswer: return "La PC no respondió. Intenta otra vez en un momento."
            case .rejected(let m): return m
            }
        }
    }

    static func request(_ endpoint: NWEndpoint, method: String, path: String, headers: [String: String] = [:],
                        body: Data? = nil, timeout: TimeInterval = 30) async throws -> Reply {
        let conn = NWConnection(to: endpoint, using: .tcp)
        var head = "\(method) \(path) HTTP/1.1\r\nHost: cuota-pc\r\nConnection: close\r\n"
        for (k, v) in headers { head += "\(k): \(v)\r\n" }
        if let body {
            head += "Content-Type: application/json\r\nContent-Length: \(body.count)\r\n"
        } else if method == "POST" {
            head += "Content-Length: 0\r\n"
        }
        head += "\r\n"
        var request = Data(head.utf8)
        if let body { request.append(body) }

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Reply, Error>) in
            var finished = false
            var connected = false
            var remoteHost: String? = nil
            var remotePort: UInt16? = nil
            let lock = NSLock()
            func finish(_ r: Result<Reply, Error>) {
                lock.lock(); defer { lock.unlock() }
                guard !finished else { return }
                finished = true
                conn.cancel()
                cont.resume(with: r)
            }
            var received = Data()
            func receive() {
                conn.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { chunk, _, done, error in
                    if let chunk { received.append(chunk) }
                    if done || error != nil {
                        if let reply = parse(received, host: remoteHost, port: remotePort) {
                            finish(.success(reply))
                        } else {
                            finish(.failure(Failure.noAnswer))
                        }
                    } else {
                        receive()
                    }
                }
            }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connected = true
                    if case .hostPort(let host, let port)? = conn.currentPath?.remoteEndpoint {
                        if case .ipv4(let a) = host { remoteHost = a.rawValue.map { String($0) }.joined(separator: ".") }
                        remotePort = port.rawValue
                    }
                    conn.send(content: request, completion: .contentProcessed { error in
                        if error != nil { finish(.failure(Failure.noAnswer)) } else { receive() }
                    })
                case .failed:
                    finish(.failure(connected ? Failure.noAnswer : Failure.unreachable))
                case .waiting:
                    // Sin permiso de red local o la PC no está en esta red.
                    DispatchQueue.global().asyncAfter(deadline: .now() + 4) { finish(.failure(Failure.unreachable)) }
                default:
                    break
                }
            }
            conn.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                finish(.failure(connected ? Failure.noAnswer : Failure.unreachable))
            }
        }
    }

    private static func parse(_ raw: Data, host: String?, port: UInt16?) -> Reply? {
        guard let split = raw.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: raw[raw.startIndex..<split.lowerBound], as: UTF8.self)
        var body = Data(raw[split.upperBound...])
        guard let first = head.components(separatedBy: "\r\n").first else { return nil }
        let parts = first.split(separator: " ")
        guard parts.count >= 2, let status = Int(parts[1]) else { return nil }
        if head.lowercased().contains("transfer-encoding: chunked") { body = unchunk(body) }
        return Reply(status: status, body: body, remoteHost: host, remotePort: port)
    }

    private static func unchunk(_ data: Data) -> Data {
        var out = Data()
        var i = data.startIndex
        let crlf = Data("\r\n".utf8)
        while i < data.endIndex, let line = data.range(of: crlf, in: i..<data.endIndex) {
            let sizeText = String(decoding: data[i..<line.lowerBound], as: UTF8.self).split(separator: ";").first ?? ""
            guard let size = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16), size > 0 else { break }
            let start = line.upperBound
            let end = data.index(start, offsetBy: size, limitedBy: data.endIndex) ?? data.endIndex
            out.append(data[start..<end])
            i = data.index(end, offsetBy: 2, limitedBy: data.endIndex) ?? data.endIndex
        }
        return out
    }

    /// Busca la PC por Bonjour (_cuota._tcp) cuando cambió su dirección en la red.
    static func find(pcID: String, timeout: TimeInterval = 4) async -> NWEndpoint? {
        await withCheckedContinuation { (cont: CheckedContinuation<NWEndpoint?, Never>) in
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_cuota._tcp", domain: nil), using: .tcp)
            var done = false
            let lock = NSLock()
            func finish(_ e: NWEndpoint?) {
                lock.lock(); defer { lock.unlock() }
                guard !done else { return }
                done = true
                browser.cancel()
                cont.resume(returning: e)
            }
            browser.browseResultsChangedHandler = { results, _ in
                for r in results {
                    if case .bonjour(let txt) = r.metadata, txt["id"] == pcID {
                        finish(r.endpoint)
                        return
                    }
                }
            }
            browser.stateUpdateHandler = { state in
                if case .failed = state { finish(nil) }
            }
            browser.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { finish(nil) }
        }
    }
}

@MainActor
final class PCSync: ObservableObject {
    static let shared = PCSync()

    enum Phase: Equatable {
        case idle, working, ok, away, failed(String)
    }

    @Published private(set) var pairing: PCPairing? = nil
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lastSync: Date? = nil

    private var ledger: SyncLedger
    private var running = false
    private var again = false
    private var poller: Task<Void, Never>? = nil
    private var pending: Task<Void, Never>? = nil

    private static let pairingKey = "cuota.pcPairing"
    private static var ledgerURL: URL { SharedStore.localDirectory.appendingPathComponent("sincronizacion-pc.json") }
    private static let pollSeconds: UInt64 = 15

    init() {
        var loaded = SyncLedger()
        if let raw = try? Data(contentsOf: Self.ledgerURL), let l = try? JSONDecoder().decode(SyncLedger.self, from: raw) {
            loaded = l
        }
        ledger = loaded
        if let raw = UserDefaults.standard.data(forKey: Self.pairingKey),
           let p = try? JSONDecoder().decode(PCPairing.self, from: raw) {
            pairing = p
        }
        lastSync = loaded.lastSync
    }

    private var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    private func saveLedger() {
        if let raw = try? JSONEncoder().encode(ledger) { try? raw.write(to: Self.ledgerURL, options: [.atomic]) }
    }

    private func savePairing() {
        if let p = pairing, let raw = try? JSONEncoder().encode(p) {
            UserDefaults.standard.set(raw, forKey: Self.pairingKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.pairingKey)
        }
    }

    /// Fechas de cambio de cada registro (las mismas que tendrá la PC tras sincronizar).
    /// Las usa Google Calendar para no reescribir lo que la PC ya mandó.
    func stamps(for data: AppData) -> SyncLedger {
        noteLocalChange(data)
        return ledger
    }

    // MARK: Cuándo se sincroniza

    /// Lo llama AppStore cada vez que guarda: si algo cambió, se manda a la PC en un momento.
    func noteLocalChange(_ data: AppData) {
        guard SyncEngine.refresh(data, ledger: &ledger) > 0 else { return }
        saveLedger()
        guard pairing != nil else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    /// Con la app abierta: al entrar y luego cada 15 segundos.
    func start() {
        guard pairing != nil else { return }
        poller?.cancel()
        poller = Task { [weak self] in
            await self?.syncNow()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.pollSeconds * 1_000_000_000)
                if Task.isCancelled { break }
                await self?.syncNow()
            }
        }
    }

    func stop() {
        poller?.cancel()
        poller = nil
    }

    // MARK: Sincronizar

    func syncNow(force: Bool = false) async {
        guard let p = pairing else { return }
        if running { again = true; return }
        running = true
        defer {
            running = false
            if again {
                again = false
                Task { await self.syncNow() }
            }
        }
        let store = AppStore.shared
        if SyncEngine.refresh(store.data, ledger: &ledger) > 0 { saveLedger() }
        do {
            var target = p
            // Sin cambios de este lado: primero solo se pregunta si la PC tiene algo nuevo.
            if !force && !ledger.dirty, let known = ledger.lastRev {
                let (raw, used) = try await call(p, method: "GET", path: "/rev")
                target = used
                if (try Self.object(raw)["rev"] as? String) == known {
                    phase = .ok
                    return
                }
            }
            if phase != .ok { phase = .working }
            let body: [String: Any] = [
                "format": SyncEngine.format,
                "device": UIDevice.current.name,
                "appVersion": appVersion,
                "items": SyncEngine.payload(store.data, ledger: ledger)
            ]
            let raw = try JSONSerialization.data(withJSONObject: body)
            let (answer, _) = try await call(target, method: "POST", path: "/sync2", body: raw)
            let json = try Self.object(answer)
            let items = json["items"] as? [[String: Any]] ?? []

            // Lo que haya cambiado aquí mientras tanto se fecha antes de mezclar.
            var d = store.data
            let changedMeanwhile = SyncEngine.refresh(d, ledger: &ledger)
            let changes = SyncEngine.apply(items, to: &d, ledger: &ledger)
            if changes.total > 0 { store.applySynced(d) }
            ledger.dirty = changedMeanwhile > 0
            ledger.lastRev = json["rev"] as? String
            ledger.lastSync = Date()
            saveLedger()
            lastSync = ledger.lastSync
            phase = .ok
            if changes.total > 0 { store.showToast("Llegaron cambios de la PC: \(changes.summary)") }
            if changedMeanwhile > 0 { again = true }
        } catch PCHTTP.Failure.unreachable {
            phase = .away
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private static func object(_ raw: Data) throws -> [String: Any] {
        guard let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { throw PCHTTP.Failure.noAnswer }
        return obj
    }

    private static func check(_ r: PCHTTP.Reply) throws -> Data {
        if r.status == 200 { return r.body }
        let message = (try? JSONSerialization.jsonObject(with: r.body) as? [String: Any])?["message"] as? String
        throw PCHTTP.Failure.rejected(message ?? "La PC respondió con un error (\(r.status)).")
    }

    /// Llama a la PC en la dirección guardada; si no está, la busca en la red y guarda la nueva.
    private func call(_ p: PCPairing, method: String, path: String, body: Data? = nil) async throws -> (Data, PCPairing) {
        let headers = ["X-Cuota-Key": p.key]
        let port = NWEndpoint.Port(rawValue: p.port) ?? 47821
        do {
            let r = try await PCHTTP.request(.hostPort(host: NWEndpoint.Host(p.host), port: port),
                                             method: method, path: path, headers: headers, body: body)
            return (try Self.check(r), p)
        } catch PCHTTP.Failure.unreachable {
            guard let found = await PCHTTP.find(pcID: p.pcID) else { throw PCHTTP.Failure.unreachable }
            let r = try await PCHTTP.request(found, method: method, path: path, headers: headers, body: body)
            var updated = p
            if let host = r.remoteHost { updated.host = host }
            if let port = r.remotePort { updated.port = port }
            if updated != p, pairing?.key == p.key {
                pairing = updated
                savePairing()
            }
            return (try Self.check(r), updated)
        }
    }

    // MARK: Vincular

    func pair(with target: PCTarget) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["device": UIDevice.current.name, "appVersion": appVersion])
        let port = NWEndpoint.Port(rawValue: target.port) ?? 47821
        let r = try await PCHTTP.request(.hostPort(host: NWEndpoint.Host(target.host), port: port),
                                         method: "POST", path: "/pair",
                                         headers: ["X-Cuota-Token": target.token], body: body)
        if r.status == 404 {
            throw PCHTTP.Failure.rejected("Actualiza Cuota para PC a la versión más nueva para sincronizar.")
        }
        let json = try Self.object(try Self.check(r))
        guard let key = json["key"] as? String, let id = json["pcId"] as? String else { throw PCHTTP.Failure.noAnswer }
        stop()
        pairing = PCPairing(host: target.host, port: target.port, key: key, pcID: id,
                            pcName: (json["pcName"] as? String) ?? "PC", pairedAt: Date())
        savePairing()
        ledger.lastRev = nil
        ledger.dirty = true
        saveLedger()
        await syncNow(force: true)
        start()
    }

    func unpair() {
        stop()
        pending?.cancel()
        pairing = nil
        savePairing()
        phase = .idle
        ledger.lastRev = nil
        saveLedger()
    }

    /// Al borrar todos los datos del iPhone: se deja de sincronizar para no borrar también la PC.
    func forget() {
        unpair()
        ledger = SyncLedger()
        lastSync = nil
        saveLedger()
    }
}
