import Foundation
import AuthenticationServices
import CryptoKit
import Security
import UIKit

/// Inicio de sesión con Google (OAuth para apps instaladas, con PKCE).
/// El identificador del cliente iOS se incrusta al compilar (secreto de GitHub CUOTA_GOOGLE_IOS_CLIENT_ID).
/// El token para renovar el acceso se guarda en el Llavero del iPhone.
@MainActor
final class GoogleAuth: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuth()

    enum Failure: LocalizedError {
        case notConfigured, cancelled, denied(String), network(String)
        var errorDescription: String? {
            switch self {
            case .notConfigured: return "Esta copia de Cuota no trae la clave de Google. Hay que compilarla con la clave del proyecto."
            case .cancelled: return "Se canceló el inicio de sesión."
            case .denied(let m): return m
            case .network(let m): return m
            }
        }
    }

    static let scopes = [
        "https://www.googleapis.com/auth/calendar.app.created",
        "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
        "openid", "email"
    ]

    @Published private(set) var email: String? = UserDefaults.standard.string(forKey: "cuota.google.email")
    var isConnected: Bool { refreshToken != nil }

    private var accessToken: String? = nil
    private var expires = Date.distantPast
    private var session: ASWebAuthenticationSession? = nil

    static var clientID: String? {
        let v = (Bundle.main.infoDictionary?["CuotaGoogleClientID"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return v.hasSuffix(".apps.googleusercontent.com") ? v : nil
    }
    static var isConfigured: Bool { clientID != nil }

    /// com.googleusercontent.apps.XXXX: el esquema que Google acepta para apps de iPhone.
    private static var redirectScheme: String? {
        guard let id = clientID else { return nil }
        return id.split(separator: ".").reversed().joined(separator: ".")
    }
    private static var redirectURI: String? { redirectScheme.map { "\($0):/oauth2redirect" } }

    // MARK: Llavero

    private static let service = "cuota.google"
    private static let account = "refresh"

    private var refreshToken: String? {
        get { Self.readSecret() }
        set { Self.writeSecret(newValue) }
    }

    private static func readSecret() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data {
            return String(data: d, encoding: .utf8)
        }
        return nil
    }

    private static func writeSecret(_ value: String?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        guard let value, let d = value.data(using: .utf8) else { return }
        var add = q
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    // MARK: Conectar

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }

    private static func randomURLSafe(_ bytes: Int) -> String {
        var b = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes, &b)
        return base64url(Data(b))
    }

    private static func base64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func connect() async throws {
        guard let clientID = Self.clientID, let scheme = Self.redirectScheme, let redirect = Self.redirectURI else {
            throw Failure.notConfigured
        }
        let verifier = Self.randomURLSafe(48)
        let challenge = Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        let state = Self.randomURLSafe(16)
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: Self.scopes.joined(separator: " ")),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "prompt", value: "consent"),
            .init(name: "access_type", value: "offline")
        ]
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: scheme) { url, error in
                if let url { cont.resume(returning: url); return }
                if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin {
                    cont.resume(throwing: Failure.cancelled)
                } else {
                    cont.resume(throwing: Failure.network(error?.localizedDescription ?? "No se pudo abrir Google."))
                }
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            session = s
            if !s.start() { cont.resume(throwing: Failure.network("No se pudo abrir la ventana de Google.")) }
        }
        session = nil
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let err = items.first(where: { $0.name == "error" })?.value {
            throw Failure.denied(err == "access_denied" ? "No diste permiso a Cuota en Google." : "Google respondió: \(err)")
        }
        guard items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value else {
            throw Failure.denied("Google no devolvió el permiso. Inténtalo otra vez.")
        }
        let json = try await tokenRequest([
            "code": code, "client_id": clientID, "redirect_uri": redirect,
            "grant_type": "authorization_code", "code_verifier": verifier
        ])
        guard let refresh = json["refresh_token"] as? String else {
            throw Failure.denied("Google no dio acceso permanente. Quita a Cuota en tu cuenta de Google y vuelve a conectar.")
        }
        let granted = (json["scope"] as? String ?? "").split(separator: " ").map(String.init)
        if !granted.contains(Self.scopes[0]) {
            throw Failure.denied("Falta el permiso para crear el calendario. Vuelve a conectar y marca todas las casillas.")
        }
        refreshToken = refresh
        accept(json)
        if let idToken = json["id_token"] as? String { email = Self.emailFrom(idToken) }
        UserDefaults.standard.set(email, forKey: "cuota.google.email")
    }

    private func accept(_ json: [String: Any]) {
        accessToken = json["access_token"] as? String
        let secs = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3_000)
        expires = Date().addingTimeInterval(secs - 120)
    }

    private static func emailFrom(_ jwt: String) -> String? {
        let parts = jwt.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var b = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return obj["email"] as? String
    }

    private func tokenRequest(_ form: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch {
            throw Failure.network("Sin conexión con Google.")
        }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if (resp as? HTTPURLResponse)?.statusCode != 200 {
            let err = json["error"] as? String ?? "error"
            if err == "invalid_grant" {
                refreshToken = nil
                accessToken = nil
                throw Failure.denied("El permiso de Google venció o se quitó. Vuelve a conectar tu cuenta.")
            }
            throw Failure.denied("Google no aceptó el inicio de sesión (\(err)).")
        }
        return json
    }

    /// Token válido para llamar a Google Calendar; lo renueva si hace falta.
    func token(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let t = accessToken, Date() < expires { return t }
        guard let clientID = Self.clientID else { throw Failure.notConfigured }
        guard let refresh = refreshToken else { throw Failure.denied("Conecta tu cuenta de Google primero.") }
        let json = try await tokenRequest(["client_id": clientID, "refresh_token": refresh, "grant_type": "refresh_token"])
        accept(json)
        guard let t = accessToken else { throw Failure.denied("Google no dio acceso.") }
        return t
    }

    func disconnect() async {
        if let t = refreshToken {
            var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = "token=\(t.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? t)".data(using: .utf8)
            _ = try? await URLSession.shared.data(for: req)
        }
        refreshToken = nil
        accessToken = nil
        email = nil
        UserDefaults.standard.removeObject(forKey: "cuota.google.email")
        objectWillChange.send()
    }
}
