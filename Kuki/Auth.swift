import SwiftUI
import AuthenticationServices
import CryptoKit
import SwiftData
import WidgetKit

/// Sesión de Kuki. El login lo hace Apple o Google; getkuki.app/api/auth lo verifica y devuelve nuestra sesión.
@MainActor @Observable
final class Auth {
    struct User: Codable {
        let id: String
        let email: String?
        let name: String?
        var provider: String { String(id.prefix { $0 != ":" }) }
        var firstName: String? { name?.split(separator: " ").first.map(String.init) }
    }

    private(set) var user: User?
    var signedIn: Bool { user != nil }
    /// Entró sin cuenta: todo funciona en el iPhone y el iCloud, pero sin Kuki ✨, extractos, PRO ni copia en la nube.
    var isGuest: Bool { user?.provider == "guest" || user?.provider == "dev" }

    /// Token para llamar a la API (el chat lo lee desde aquí).
    nonisolated static var sessionToken: String? { Keychain.get("session") }

    init() {
        if let data = Keychain.get("user")?.data(using: .utf8) {
            user = try? JSONDecoder().decode(User.self, from: data)
        }
    }

    func signIn(provider: String, idToken: String, name: String? = nil, code: String? = nil) async throws {
        var req = URLRequest(url: URL(string: "https://getkuki.app/api/auth")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.appVersion, forHTTPHeaderField: "X-App-Version")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["provider": provider, "idToken": idToken, "name": name ?? "", "authorizationCode": code ?? ""])

        let (data, response) = try await URLSession.shared.data(for: req)
        struct Reply: Decodable { let token: String?; let user: User?; let error: String? }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let token = reply.token, let user = reply.user else {
            throw AuthError.server(reply.error ?? "unknown")
        }
        save(token: token, user: user)
        Store.defaults.set(0, forKey: "lastPing")   // cuenta nueva en este iPhone: traer su plan ya
        Task { await Self.ping() }
    }

    /// Entrar sin cuenta. Más adelante puede crearla desde Ajustes y sus datos se suben a la copia.
    func continueAsGuest() { save(token: nil, user: User(id: "guest:local", email: nil, name: nil)) }

    static let suspendedNotice = "accountSuspended"

    /// El servidor dice que la cuenta está suspendida (desde el administrador): se cierra la sesión y el login lo explica.
    /// Los datos se quedan en el iPhone.
    nonisolated static func accountSuspended() {
        Store.defaults.set(true, forKey: suspendedNotice)
        Task { @MainActor in NotificationCenter.default.post(name: .kukiSuspended, object: nil) }
    }

    func signOut() {
        Store.defaults.removeObject(forKey: CloudBackup.hashKey)   // otra cuenta en este iPhone debe recibir su copia
        Keychain.set(nil, for: "session")
        Keychain.set(nil, for: "user")
        Store.defaults.removeObject(forKey: Pro.overrideKey)   // el plan puesto a mano era de esa cuenta
        Task { await Pro.refresh() }
        user = nil
    }

    nonisolated static var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    /// Borra la cuenta en el servidor (y revoca Apple) si quedó pendiente de un intento anterior.
    nonisolated static func retryPendingDelete() async {
        guard let token = Keychain.get("pendingDelete") else { return }
        var req = URLRequest(url: URL(string: "https://getkuki.app/api/account")!)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (_, r) = try? await URLSession.shared.data(for: req), let status = (r as? HTTPURLResponse)?.statusCode else { return }
        // 200 = borrada; 401 = sesión vencida (ya no se puede reintentar con ella)
        if status == 200 || status == 401 { Keychain.set(nil, for: "pendingDelete") }
    }

    /// Le cuenta al servidor que la app se abrió (última visita, plan y versión) y trae el plan puesto desde el admin.
    /// Cada vez que se abre, máximo una por minuto, para que un cambio en el admin llegue al volver a la app.
    // ponytail: una escritura en D1 por apertura; si escala, separar la lectura del plan de la última visita
    nonisolated static func ping() async {
        let last = Store.defaults.double(forKey: "lastPing")
        guard let token = sessionToken, Date.now.timeIntervalSince1970 - last > 60 else { return }
        var req = URLRequest(url: URL(string: "https://getkuki.app/api/ping")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        if let jws = await Pro.signedTransaction() { req.setValue(jws, forHTTPHeaderField: "X-Kuki-Pro") }
        if let push = Store.defaults.string(forKey: "pushToken") {
            req.setValue(push, forHTTPHeaderField: "X-Push-Token")
            #if DEBUG
            req.setValue("sandbox", forHTTPHeaderField: "X-Push-Env")      // Xcode y simulador
            #else
            req.setValue("production", forHTTPHeaderField: "X-Push-Env")   // TestFlight y App Store
            #endif
        }
        guard let (data, r) = try? await URLSession.shared.data(for: req), let status = (r as? HTTPURLResponse)?.statusCode else { return }
        if status == 403 { accountSuspended(); return }
        guard status == 200 else { return }
        Store.defaults.set(Date.now.timeIntervalSince1970, forKey: "lastPing")
        // Plan puesto a mano desde el administrador ('pro', 'free' o nada = lo que diga App Store)
        struct Reply: Decodable { let override: String? }
        let override = (try? JSONDecoder().decode(Reply.self, from: data))?.override
        if override != Store.defaults.string(forKey: Pro.overrideKey) {
            Store.defaults.set(override, forKey: Pro.overrideKey)
            await Pro.refresh()
        }
    }

    /// Borra la cuenta: sesión, movimientos y preferencias, en este iPhone, en tu iCloud y en nuestro servidor.
    // ponytail: no revoca el token de Apple (requiere llave privada del servidor); agregar al publicar si Apple lo pide
    func deleteAccount(context: ModelContext) {
        Self.deleteModels(context)
        if let token = Self.sessionToken {
            // Se guarda como pendiente hasta que el servidor confirme; si falla, se reintenta al abrir la app
            Keychain.set(token, for: "pendingDelete")
            Task.detached { await Self.retryPendingDelete() }
        }
        CloudPrefs.keys.forEach { NSUbiquitousKeyValueStore.default.removeObject(forKey: $0) }
        Store.defaults.removePersistentDomain(forName: Store.group)
        Store.defaults.set(false, forKey: "onboarded")
        WidgetCenter.shared.reloadAllTimelines()
        signOut()
    }

    /// Borra movimientos, metas, fijos, cuentas y categorías en este iPhone, tu iCloud y la copia en la nube,
    /// pero la sesión sigue abierta. Moneda y mascota se quedan (son ajustes, no datos).
    func eraseData(context: ModelContext) {
        Self.deleteModels(context)
        for k in CloudPrefs.keys where k != "currency" && k != "pet" {
            NSUbiquitousKeyValueStore.default.removeObject(forKey: k)
            Store.defaults.removeObject(forKey: k)
        }
        Store.methods = []   // vacía (no borrada) para que no vuelva la lista vieja de nombres
        // La copia se pisa con una vacía; hasta que suba, no se restaura la vieja al abrir
        Store.defaults.removeObject(forKey: CloudBackup.hashKey)
        Store.defaults.set(true, forKey: CloudBackup.erasedKey)
        Store.didChange()
        Task { await CloudBackup.upload() }
    }

    /// Uno por uno (no en lote) para que el borrado también se sincronice con iCloud.
    private static func deleteModels(_ context: ModelContext) {
        for m in (try? context.fetch(FetchDescriptor<Movement>())) ?? [] { context.delete(m) }
        for g in (try? context.fetch(FetchDescriptor<Goal>())) ?? [] { context.delete(g) }
        for f in (try? context.fetch(FetchDescriptor<FixedExpense>())) ?? [] { context.delete(f) }
        try? context.save()
    }

    private func save(token: String?, user: User) {
        Keychain.set(token, for: "session")
        Keychain.set(String(data: (try? JSONEncoder().encode(user)) ?? Data(), encoding: .utf8), for: "user")
        self.user = user
    }
}

extension Notification.Name {
    static let kukiSuspended = Notification.Name("kukiSuspended")
}

enum AuthError: LocalizedError {
    case server(String)
    case cancelled
    case googleNotConfigured
    case noToken

    var errorDescription: String? {
        switch self {
        case .server("google_not_configured"), .googleNotConfigured:
            "El inicio con Google aún no está configurado. Revisa los pasos de configuración."
        case .server("email_not_verified"): "Tu correo de Google no está verificado."
        case .server("rate_limited"): "Demasiados intentos. Espera un minuto 🐷"
        case .server("banned"): "Tu cuenta está suspendida. Escríbenos a soporte@getkuki.app."
        case .server: "No pudimos verificar tu cuenta. Intenta de nuevo."
        case .cancelled: nil
        case .noToken: "No recibimos respuesta del proveedor. Intenta de nuevo."
        }
    }
}

// MARK: - Google (OAuth con PKCE, sin SDK)

enum GoogleOAuth {
    static let clientID = Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? ""
    static var isConfigured: Bool { clientID.hasSuffix(".apps.googleusercontent.com") }
    /// Esquema que Google usa para volver a la app: el client ID al revés.
    static var scheme: String { "com.googleusercontent.apps." + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "") }

    static func idToken(using session: WebAuthenticationSession) async throws -> String {
        guard isConfigured else { throw AuthError.googleNotConfigured }
        let verifier = randomString()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let redirect = "\(scheme):/oauth2redirect"

        var auth = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        auth.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "prompt", value: "select_account"),
        ]

        let callback: URL
        do {
            callback = try await session.authenticate(using: auth.url!, callbackURLScheme: scheme)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw AuthError.cancelled
        }
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else { throw AuthError.noToken }

        // Cambiar el código por el id_token (los clientes iOS no tienen secreto: PKCE lo reemplaza)
        var form = URLComponents()
        form.queryItems = [
            .init(name: "code", value: code),
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "grant_type", value: "authorization_code"),
            .init(name: "code_verifier", value: verifier),
        ]
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idToken = json["id_token"] as? String else { throw AuthError.noToken }
        return idToken
    }

    private static func randomString() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URL
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Keychain

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "co.kuki.app",
         kSecAttrAccount as String: key]
    }

    static func set(_ value: String?, for key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard let value else { return }
        var add = query(key)
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
