import Foundation

/// Lectura y escritura del archivo de datos. Todo vive en el teléfono.
/// Si el App Group está disponible, el archivo se comparte con el widget.
enum SharedStore {
    static let appGroupID = "group.com.cuota.app"
    static let fileName = "cuota-data.json"

    static var groupDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static var localDirectory: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("Cuota", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var dataURL: URL {
        (groupDirectory ?? localDirectory).appendingPathComponent(fileName)
    }

    static var isSharedWithWidget: Bool { groupDirectory != nil }

    static func encoder(pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    static func load() -> AppData {
        let url = dataURL
        guard let raw = try? Data(contentsOf: url) else { return AppData() }
        do {
            return try decoder().decode(AppData.self, from: raw)
        } catch {
            // Nunca perder datos: si algo no se pudo leer, se guarda una copia aparte.
            let stamp = Int(Date().timeIntervalSince1970)
            let rescue = url.deletingLastPathComponent().appendingPathComponent("cuota-data-ilegible-\(stamp).json")
            try? raw.write(to: rescue)
            return AppData()
        }
    }

    @discardableResult
    static func save(_ data: AppData) -> Bool {
        do {
            let raw = try encoder().encode(data)
            try raw.write(to: dataURL, options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    /// Si la app se instaló primero sin App Group y luego se firmó con él, mueve los datos.
    static func migrateIfNeeded() {
        guard let group = groupDirectory else { return }
        let fm = FileManager.default
        let target = group.appendingPathComponent(fileName)
        let old = localDirectory.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: target.path), fm.fileExists(atPath: old.path) {
            try? fm.copyItem(at: old, to: target)
        }
    }
}
