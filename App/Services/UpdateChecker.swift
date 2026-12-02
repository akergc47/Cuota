import Foundation
import UIKit

struct UpdateInfo: Equatable {
    let build: Int
    let version: String
    let notes: String
    let pageURL: URL
    let ipaURL: URL?
    let sourceURL: URL
}

/// Revisa en GitHub Releases si hay una compilación más nueva que la instalada.
/// El workflow guarda el repositorio dentro de la app (clave CuotaGitHubRepo).
enum UpdateChecker {
    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [Asset]
    }

    static var repo: String? {
        guard let r = Bundle.main.object(forInfoDictionaryKey: "CuotaGitHubRepo") as? String,
              r.contains("/"), !r.contains("$") else { return nil }
        return r
    }

    static var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// Fuente para AltStore / SideStore: con ella esas apps actualizan Cuota con un toque.
    static var sourceURL: URL? {
        guard let repo else { return nil }
        return URL(string: "https://github.com/\(repo)/releases/latest/download/altstore-source.json")
    }

    static func latest() async throws -> UpdateInfo? {
        guard let repo, let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 404 { throw URLError(.fileDoesNotExist) }
        guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        let rel = try JSONDecoder().decode(Release.self, from: data)
        let digits = rel.tag_name.split(whereSeparator: { !$0.isNumber }).last.map { String($0) } ?? "0"
        let build = Int(digits) ?? 0
        guard build > currentBuild, let page = URL(string: rel.html_url), let source = sourceURL else { return nil }
        let ipa = rel.assets.first { $0.name.hasSuffix(".ipa") }.flatMap { URL(string: $0.browser_download_url) }
        return UpdateInfo(build: build,
                          version: rel.name ?? rel.tag_name,
                          notes: rel.body ?? "",
                          pageURL: page,
                          ipaURL: ipa,
                          sourceURL: source)
    }

    /// Enlaces para agregar la fuente en AltStore o SideStore.
    static func altStoreURL(_ source: URL) -> URL? {
        URL(string: "altstore://source?url=\(source.absoluteString)")
    }

    static func sideStoreURL(_ source: URL) -> URL? {
        URL(string: "sidestore://source?url=\(source.absoluteString)")
    }
}

/// Cierra el teclado al tocar cualquier parte fuera de un campo de texto.
final class KeyboardDismisser: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismisser()
    private let name = "cuota.dismissKeyboard"

    func install() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                let already = window.gestureRecognizers?.contains { $0.name == name } ?? false
                if already { continue }
                let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
                tap.name = name
                tap.cancelsTouchesInView = false
                tap.delegate = self
                window.addGestureRecognizer(tap)
            }
        }
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        gesture.view?.endEditing(true)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let v = view {
            if v is UITextField || v is UITextView { return false }
            view = v.superview
        }
        return true
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
