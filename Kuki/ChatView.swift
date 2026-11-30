import SwiftUI
import SwiftData

struct ChatView: View {
    @Environment(\.modelContext) private var context
    @State private var chat = KukiChat()
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var showPro = false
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
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            inputBar
        }
        .background(K.bg)
        .sheet(isPresented: $showPro) { ProView() }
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
        if Store.isPro { return "Tu asistente de plata · PRO" }
        guard let r = chat.remaining else { return "Tu asistente de plata" }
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
            Text("Kuki envía tu pregunta y un resumen de tu mes para responder. No guardamos tus conversaciones.")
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
        draft = ""
        Task { await chat.send(text, context: context) }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
