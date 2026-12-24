import SwiftUI
import UniformTypeIdentifiers
import LocalAuthentication

struct JSONBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum Backup {
    static func exportJSON(_ data: AppData) -> Data {
        (try? SharedStore.encoder(pretty: true).encode(data)) ?? Data()
    }

    static func importJSON(_ raw: Data) throws -> AppData {
        try SharedStore.decoder().decode(AppData.self, from: raw)
    }

    static var fileStamp: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: - CSV para Excel

    private static func csvField(_ s: String) -> String {
        let needsQuotes = s.contains(",") || s.contains("\"") || s.contains("\n")
        let escaped = s.replacingOccurrences(of: "\"", with: "\"\"")
        return needsQuotes ? "\"\(escaped)\"" : escaped
    }

    private static func number(_ v: Double) -> String { String(format: "%.2f", v) }

    private static func dateString(_ d: Date?) -> String {
        guard let d else { return "" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Una fila por suscripción. Se agrega BOM para que Excel respete los acentos.
    static func subscriptionsCSV(_ data: AppData) -> Data {
        let ledger = Ledger(data: data)
        let home = data.settings.homeCurrency
        var rows: [[String]] = [[
            "Nombre", "Tipo", "Categoría", "Estado", "Monto", "Moneda", "Monto en \(home)", "Ciclo",
            "Próximo cobro", "Costo mensual (\(home))", "Costo anual (\(home))", "Método de pago", "Detalle del pago",
            "Cobro automático", "Prueba hasta", "Compartida con", "Te pagan por cobro", "Uso", "Notas"
        ]]
        for s in data.subscriptions.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
            let monthly = ledger.toHome(Billing.monthlyCost(s, onlyMine: false), s.currency)
            rows.append([
                s.name, s.kind.label, s.category.label, s.status.label,
                number(s.amount), s.currency, number(ledger.toHome(s.amount, s.currency)), s.cycleDescription,
                dateString(Billing.due(s)?.date), number(monthly), number(monthly * 12),
                s.paymentMethod.label, s.paymentLabel, s.autoPay ? "Sí" : "No",
                dateString(s.trialIsRunning ? s.trialEndDate : nil),
                s.members.map(\.name).joined(separator: " / "), number(s.othersShare),
                s.usage.label, s.notes
            ])
        }
        return encode(rows)
    }

    /// Historial de pagos registrados.
    static func paymentsCSV(_ data: AppData) -> Data {
        var rows: [[String]] = [["Fecha del cobro", "Pagado el", "Servicio", "Monto", "Moneda", "Nota"]]
        var all: [(Subscription, PaymentRecord)] = []
        for s in data.subscriptions { for p in s.payments { all.append((s, p)) } }
        for (s, p) in all.sorted(by: { $0.1.dueDate > $1.1.dueDate }) {
            rows.append([dateString(p.dueDate), dateString(p.date), s.name, number(p.amount), p.currency, p.note])
        }
        return encode(rows)
    }

    private static func encode(_ rows: [[String]]) -> Data {
        let text = rows.map { $0.map(csvField).joined(separator: ",") }.joined(separator: "\r\n")
        var out = Data([0xEF, 0xBB, 0xBF])
        out.append(Data(text.utf8))
        return out
    }

    // MARK: - Respaldos automáticos (visibles en la app Archivos › En mi iPhone › Cuota)

    static var autoBackupDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Respaldos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func autoBackups() -> [URL] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: autoBackupDirectory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Guarda una copia al día como máximo y conserva las 10 más recientes.
    static func autoBackupIfNeeded(_ data: AppData) {
        guard !data.subscriptions.isEmpty || !data.savings.entries.isEmpty || !data.studio.jobs.isEmpty else { return }
        let url = autoBackupDirectory.appendingPathComponent("cuota-\(fileStamp).json")
        try? exportJSON(data).write(to: url, options: [.atomic])
        let all = autoBackups()
        if all.count > 10 {
            for old in all.suffix(from: 10) { try? FileManager.default.removeItem(at: old) }
        }
    }
}

// MARK: - Bloqueo con Face ID

enum Biometrics {
    static var label: String {
        let c = LAContext()
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch c.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "código del iPhone"
        }
    }

    static func authenticate() async -> Bool {
        let c = LAContext()
        var error: NSError?
        // Sin código configurado no se puede bloquear: se deja pasar.
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        do {
            return try await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Desbloquea Cuota para ver tus pagos")
        } catch {
            return false
        }
    }
}
