import SwiftUI
import SwiftData

struct ChatView: View {
    /// Viene del botón + ("Escribirle a Kuki"): abre el teclado al entrar.
    @Binding var startTyping: Bool
    @Environment(\.modelContext) private var context
    @Environment(Auth.self) private var auth
    @State private var showLogin = false
    @State private var chat = KukiChat()
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var showPro = false
    @AppStorage("aiConsent", store: Store.defaults) private var aiConsent = false
    @State private var askConsent = false
    @State private var pending = ""
    @State private var keyboardUp = false

    private let suggestions = ["¿Cuánto gasté esta semana?", "Anota 20 mil de almuerzo",
                               "¿En qué gasto más?", "Dame un consejo para ahorrar"]

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if chat.items.isEmpty { welcome }
                    ForEach(chat.items) { bubble($0) }
                    if chat.busy && chat.items.last?.kind != .kuki { thinking }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(.bottom)
            .followsNewMessages()
            .scrollDismissesKeyboard(.interactively)
            inputBar
        }
        .background(K.bg)
        .onChange(of: startTyping, initial: true) {
            guard startTyping else { return }
            startTyping = false
            if draft.isEmpty { draft = "Anota " }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
        .sheet(isPresented: $showPro) { ProView() }
        .sheet(isPresented: Binding(get: { showLogin && auth.isGuest }, set: { showLogin = $0 })) { LoginView(allowGuest: false) }
        .sheet(isPresented: $askConsent) {
            AIConsentView {
                aiConsent = true
                askConsent = false
                submit(pending)
            }
            .presentationDetents([.medium, .large])
        }
        // Con teclado físico iOS igual "muestra" una barrita pequeña: solo cuenta si ocupa espacio de verdad
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
            keyboardUp = frame.height > 150 && frame.minY < UIScreen.main.bounds.height
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }

    // MARK: Piezas

    private var header: some View {
        HStack(spacing: 12) {
            Text(Pet.current.emoji).font(.system(size: 34))
                .frame(width: 52, height: 52)
                .background(K.mint, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text("Kuki ✨").font(.kuki(24, .black))
                Text(subtitle).font(.kuki(13, .medium)).foregroundStyle(K.muted)
            }
            Spacer()
            if !chat.items.isEmpty {
                Button { withAnimation { chat.clear() } } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(K.card, in: .circle)
                        .overlay(Circle().stroke(K.line, lineWidth: 1.5))
                }
                .accessibilityLabel("Nueva conversación")
            }
        }
        .foregroundStyle(K.ink)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var subtitle: String {
        if Store.isPro { return "Asistente con IA · PRO" }
        guard let r = chat.remaining else { return "Asistente con IA" }
        return r == 1 ? "Te queda 1 mensaje hoy" : "Te quedan \(r) mensajes hoy"
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("¡Hola! Pregúntame por tus gastos o pídeme que anote algo por ti.")
                .font(.kuki(17, .semibold))
                .foregroundStyle(K.ink)
                .padding(16)
                .kukiCard(radius: 22)
            FlowLayout(spacing: 8) {
                ForEach(suggestions, id: \.self) { s in
                    Button { submit(s) } label: {
                        Text(s)
                            .font(.kuki(14))
                            .foregroundStyle(K.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(K.card, in: .capsule)
                            .overlay(Capsule().stroke(K.line, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            if auth.isGuest {
                Button { showLogin = true } label: {
                    Label("Crea tu cuenta para hablar con Kuki ✨", systemImage: "person.crop.circle.badge.plus")
                        .font(.kuki(15))
                        .foregroundStyle(K.inkDeep)
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(K.yellow, in: .rect(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
            Text("Kuki es una IA: envía tu pregunta y un resumen de tu mes a OpenAI para responder. No guardamos tus conversaciones. Te orienta, no es asesoría financiera.")
                .font(.kuki(12, .medium))
                .foregroundStyle(K.muted)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func bubble(_ item: KukiChat.Item) -> some View {
        switch item.kind {
        case .user:
            Text(item.text)
                .font(.kuki(16, .semibold))
                .foregroundStyle(K.onButton)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(K.button, in: .rect(cornerRadius: 20))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
        case .kuki:
            Text(markdown(item.text))
                .font(.kuki(16, .medium))
                .foregroundStyle(K.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .kukiCard(radius: 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 32)
        case .action:
            Text(item.text)
                .font(.kuki(14, .bold))
                .foregroundStyle(K.inkDeep)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(K.mintSoft, in: .capsule)
        case .limit:
            VStack(alignment: .leading, spacing: 12) {
                Text(item.text).font(.kuki(15, .semibold)).foregroundStyle(K.inkDeep)
                Button("Ver Kuki PRO ✨") { showPro = true }
                    .font(.kuki(15))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(K.inkDeep, in: .capsule)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(K.yellow, in: .rect(cornerRadius: 20))
        case .error:
            Text(item.text)
                .font(.kuki(14, .semibold))
                .foregroundStyle(K.inkDeep)
                .padding(14)
                .background(K.coral.opacity(0.35), in: .rect(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var thinking: some View {
        HStack(spacing: 8) {
            ProgressView().tint(K.muted)
            Text("Kuki está pensando…").font(.kuki(14, .medium)).foregroundStyle(K.muted)
        }
        .padding(.vertical, 6)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Escríbele a Kuki…", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .font(.kuki(16, .semibold))
                .foregroundStyle(K.ink)
                .focused($focused)
            Button { submit(draft) } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(K.onButton)
                    .frame(width: 40, height: 40)
                    .background(K.button, in: .circle)
            }
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || chat.busy)
            .opacity(draft.trimmingCharacters(in: .whitespaces).isEmpty || chat.busy ? 0.4 : 1)
            .accessibilityLabel("Enviar")
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .kukiCard(radius: 28)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        // Sin teclado deja espacio para la barra de pestañas; con teclado, la barra queda debajo de él.
        // Depende del teclado en pantalla, no del foco: con teclado físico no aparece.
        .padding(.bottom, keyboardUp ? 10 : 104)
        .animation(.snappy, value: keyboardUp)
    }

    private func submit(_ text: String) {
        guard !chat.busy, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        // Kuki ✨ usa nuestro servidor: sin cuenta, primero crearla
        guard !auth.isGuest else { showLogin = true; return }
        // Antes de que algo salga del iPhone, la persona acepta compartirlo con la IA (guía 5.1.2(i))
        guard aiConsent else { pending = text; askConsent = true; return }
        draft = ""
        Task { await chat.send(text, context: context) }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// Consentimiento para compartir datos con el asistente de IA. Se muestra una sola vez.
struct AIConsentView: View {
    let onAccept: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Kuki ✨ usa inteligencia artificial").font(.kuki(24, .black)).foregroundStyle(K.ink)
            Text("Para responderte, Kuki envía a nuestro servidor (getkuki.app) y a **OpenAI**:")
                .font(.kuki(16, .medium)).foregroundStyle(K.ink)
            VStack(alignment: .leading, spacing: 8) {
                Label("Tu mensaje", systemImage: "text.bubble.fill")
                Label("Un resumen de tu mes: totales, deudas, tu plan y tus últimos movimientos", systemImage: "chart.bar.fill")
                // ponytail: volver a mostrar "Los extractos que subas…" cuando el lector de extractos regrese a la app
            }
            .font(.kuki(15, .semibold)).foregroundStyle(K.ink)
            Text("No guardamos tus conversaciones. Las respuestas las genera una IA y pueden tener errores; no son asesoría financiera profesional.")
                .font(.kuki(14, .medium)).foregroundStyle(K.muted)
            Button("Leer la política de privacidad") { openURL(URL(string: "https://getkuki.app/privacidad/")!) }
                .font(.kuki(14, .bold)).foregroundStyle(K.ink)
            Spacer(minLength: 0)
            Button("Acepto y continuar", action: onAccept).buttonStyle(PrimaryButton())
            Button("Ahora no") { dismiss() }
                .font(.kuki(15, .semibold)).foregroundStyle(K.muted).frame(maxWidth: .infinity)
        }
        .padding(24)
        .background(K.bg)
    }
}

private extension View {
    /// En iOS 18+ el chat baja solo mientras llega la respuesta; en iOS 17 se queda en el último mensaje.
    @ViewBuilder func followsNewMessages() -> some View {
        if #available(iOS 18.0, *) { defaultScrollAnchor(.bottom, for: .sizeChanges) } else { self }
    }
}
