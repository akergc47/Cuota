import UIKit

/// Fotos de referencia de los encargos. Se guardan en el iPhone, reducidas.
enum StudioPhotos {
    static var directory: URL {
        let dir = SharedStore.localDirectory.appendingPathComponent("Estudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func url(_ name: String) -> URL { directory.appendingPathComponent(name) }

    /// Devuelve el nombre del archivo guardado.
    static func save(_ raw: Data) -> String? {
        guard let image = UIImage(data: raw) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, 1600 / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = small.jpegData(compressionQuality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: url(name), options: [.atomic])
            return name
        } catch {
            return nil
        }
    }

    static func load(_ name: String) -> UIImage? { UIImage(contentsOfFile: url(name).path) }

    static func delete(_ names: [String]) {
        for name in names { try? FileManager.default.removeItem(at: url(name)) }
    }
}
