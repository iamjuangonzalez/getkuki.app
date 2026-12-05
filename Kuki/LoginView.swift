import SwiftUI
import AuthenticationServices

struct LoginView: View {
    /// false cuando se abre desde Ajustes para crear la cuenta (ya entró sin cuenta).
    var allowGuest = true
    @Environment(Auth.self) private var auth
    @AppStorage(Auth.suspendedNotice, store: Store.defaults) private var suspended = false
    @Environment(\.webAuthenticationSession) private var webAuth
    @Environment(\.colorScheme) private var scheme
    @State private var busy = false
    @State private var error: String?
    @State private var shown = 0
    @AppStorage("nickname", store: Store.defaults) private var nickname = ""
    private var name: String { nickname.trimmingCharacters(in: .whitespaces) }

    private static let perks: [(icon: String, text: String)] = [
        ("sparkles", "Kuki ✨ responde tus preguntas"),
        ("icloud.and.arrow.up.fill", "Recupera todo si cambias de celular"),
        ("lock.fill", "Tus datos no se venden ni se comparten"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Mascot(size: 140).background(Circle().fill(K.mint).frame(width: 175, height: 175))
                .padding(.bottom, 32)
            if !name.isEmpty {
                Text("¡Ya casi, \(name)!").font(.kuki(17, .bold)).foregroundStyle(K.muted).padding(.bottom, 6)
            }
            Text("Crea tu cuenta").font(.kuki(30, .heavy)).foregroundStyle(K.ink)
            Highlight(text: "gratis").font(.kuki(38, .black)).foregroundStyle(K.inkDeep)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.perks.indices, id: \.self) { i in
                    HStack(spacing: 14) {
                        Image(systemName: Self.perks[i].icon).font(.system(size: 16, weight: .bold)).foregroundStyle(K.inkDeep)
                            .frame(width: 40, height: 40).background(K.mint, in: .circle)
                        Text(Self.perks[i].text).font(.kuki(16, .semibold)).foregroundStyle(K.ink)
                    }
                    .opacity(i < shown ? 1 : 0)
                    .offset(x: i < shown ? 0 : -24)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 26)
            .task {
                for i in 1...Self.perks.count {
                    try? await Task.sleep(for: .seconds(0.25))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { shown = i }
                }
            }
            Spacer()

            VStack(spacing: 12) {
                SignInWithAppleButton(.continue) { $0.requestedScopes = [.fullName, .email] } onCompletion: { apple($0) }
                    .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                    .frame(height: 58)
                    .clipShape(.capsule)

                Button { Task { await google() } } label: {
                    HStack(spacing: 10) {
                        Text("G").font(.system(size: 21, weight: .heavy, design: .rounded)).foregroundStyle(.blue)
                        Text("Continuar con Google").font(.kuki(18))
                    }
                    .foregroundStyle(K.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .kukiCard(radius: 29)
                }
                .buttonStyle(.plain)

                if allowGuest {
                    Button("Continuar sin cuenta") { suspended = false; auth.continueAsGuest() }
                        .font(.kuki(15, .semibold))
                        .foregroundStyle(K.muted)
                        .padding(.top, 4)
                }
            }
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
            .overlay { if busy { ProgressView().tint(K.ink) } }

            if suspended && error == nil {
                Text(AuthError.server("banned").errorDescription ?? "")
                    .font(.kuki(14, .semibold))
                    .foregroundStyle(K.inkDeep)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(K.coral.opacity(0.35), in: .rect(cornerRadius: 16))
                    .padding(.top, 12)
            }
            if let error {
                Text(error)
                    .font(.kuki(14, .semibold))
                    .foregroundStyle(K.inkDeep)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(K.coral.opacity(0.35), in: .rect(cornerRadius: 16))
                    .padding(.top, 12)
            }

            Text("Al continuar aceptas los [términos de uso](https://getkuki.app/terminos/) y la [política de privacidad](https://getkuki.app/privacidad/).")
                .font(.kuki(12, .medium))
                .foregroundStyle(K.muted)
                .tint(K.ink)
                .padding(.top, 18)
        }
        .padding(24)
        .background(K.bg)
    }

    private func apple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                error = AuthError.noToken.errorDescription
                return
            }
            // Apple solo manda el nombre la primera vez
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
            // El código de un solo uso deja al servidor revocar el acceso si la persona elimina su cuenta
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            Task { await finish(provider: "apple", token: token, name: name, code: code) }
        case .failure(let err as ASAuthorizationError) where err.code == .canceled:
            break
        case .failure(let err as ASAuthorizationError) where err.code == .unknown:
            // Pasa cuando la app no tiene el permiso de Apple: exige la cuenta de Apple Developer (US$99)
            error = "Iniciar sesión con Apple necesita la cuenta de Apple Developer. Por ahora usa Google."
        case .failure:
            error = "No pudimos entrar con Apple. Intenta de nuevo."
        }
    }

    private func google() async {
        error = nil
        busy = true
        defer { busy = false }
        do {
            let token = try await GoogleOAuth.idToken(using: webAuth)
            try await auth.signIn(provider: "google", idToken: token)
            suspended = false
        } catch AuthError.cancelled {
            // La persona cerró la ventana de Google: no es un error
        } catch let err as AuthError {
            error = err.errorDescription
        } catch {
            self.error = "Revisa tu conexión e intenta de nuevo."
        }
    }

    private func finish(provider: String, token: String, name: String?, code: String? = nil) async {
        error = nil
        busy = true
        defer { busy = false }
        do {
            try await auth.signIn(provider: provider, idToken: token, name: name, code: code)
            suspended = false
        } catch {
            self.error = (error as? AuthError)?.errorDescription ?? "Revisa tu conexión e intenta de nuevo."
        }
    }
}
