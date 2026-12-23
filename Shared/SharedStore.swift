import Foundation

/// Lectura y escritura del archivo de datos. Todo vive en el teléfono.
/// Si el App Group está disponible, el archivo se comparte con el widget.
enum SharedStore {
    static let baseAppGroupID = "group.com.cuota.app"

    /// SideStore y AltStore cambian el nombre del App Group al firmar (le agregan el ID del equipo),
    /// así que se toma el que realmente quedó en el perfil de la app o del widget.
    static let appGroupID: String = {
        var found: [String] = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
        found += provisionedAppGroups()
        // Orden fijo para que la app y el widget elijan el mismo.
        let ours = found.filter { $0.hasPrefix(baseAppGroupID) }.sorted()
        let others = found.filter { !$0.hasPrefix(baseAppGroupID) }.sorted()
        for id in ours + [baseAppGroupID] + others
        where FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) != nil {
            return id
        }
        return baseAppGroupID
    }()

    private static func provisionedAppGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let start = raw.range(of: Data("<?xml".utf8)),
              let end = raw.range(of: Data("</plist>".utf8), in: start.lowerBound..<raw.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: raw.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups
    }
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

    /// Imagen 3D de un gasto que la app deja lista para el widget.
    static func iconURL(_ id: UUID) -> URL {
        (groupDirectory ?? localDirectory).appendingPathComponent("icono-\(id.uuidString).png")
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

    /// Fecha de la última escritura del archivo (para saber si un widget lo cambió).
    static func modificationDate() -> Date? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: dataURL.path)
        return attrs?[.modificationDate] as? Date
    }

    /// Preferencias pequeñas compartidas con el widget (página actual, acciones pendientes).
    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static let pendingActionKey = "cuota.pendingAction"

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


/// Punto único para cambiar los datos desde widgets, Siri o Atajos.
/// Dentro de la app se aplica al estado en memoria; en el widget se lee y escribe el archivo.
enum DataBridge {
    static var liveMutator: ((@escaping (inout AppData) -> Void) async -> Void)? = nil
    /// Avisa a la app (si está abierta) que hay una acción pendiente, como "agregar gasto".
    static var pendingActionHandler: (() async -> Void)? = nil

    static func mutate(_ change: @escaping (inout AppData) -> Void) async {
        if let live = liveMutator {
            await live(change)
        } else {
            var d = SharedStore.load()
            change(&d)
            SharedStore.save(d)
        }
    }
}
