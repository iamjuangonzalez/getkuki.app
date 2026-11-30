import SwiftUI

/// Primera vez: Kuki se presenta, pide el presupuesto y el permiso de notificaciones.
struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @AppStorage("budget", store: Store.defaults) private var budget = 2_000_000
    @FocusState private var editingBudget: Bool
    private let count = 4

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < count - 1 {
                    Button("Saltar") { withAnimation { page = count - 1 } }
                        .font(.kuki(15, .semibold))
                        .foregroundStyle(K.muted)
                }
            }
            .frame(height: 30)
            .padding(.horizontal, 24)

            TabView(selection: $page) {
                step(emoji: "🐷", title: "¡Hola, soy", highlight: "Kuki!",
                     text: "Juntos vamos a cuidar tu plata, sin hojas de cálculo ni regaños.").tag(0)
                step(emoji: "⚡️", title: "Anoto", highlight: "por ti.",
                     text: "Apple Pay, los SMS de tu banco, Siri y los widgets anotan tus gastos solos.").tag(1)
                budgetStep.tag(2)
                step(emoji: "🔔", title: "Te aviso", highlight: "a tiempo.",
                     text: "Un recordatorio si se te olvida anotar y una alerta antes de pasarte del presupuesto.").tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.snappy, value: page)

            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? K.button : K.line)
                        .frame(width: i == page ? 26 : 8, height: 8)
                }
            }
            .animation(.spring(duration: 0.3), value: page)
            .padding(.bottom, 24)

            Button(page == count - 1 ? "Activar avisos y empezar" : "Siguiente") { next() }
                .buttonStyle(PrimaryButton())
                .padding(.horizontal, 24)
            if page == count - 1 {
                Button("Ahora no") { onFinish() }
                    .font(.kuki(15, .semibold))
                    .foregroundStyle(K.muted)
                    .padding(.top, 14)
            }
        }
        .padding(.vertical, 24)
        .background(K.bg)
        .sensoryFeedback(.selection, trigger: page)
    }

    private func step(emoji: String, title: String, highlight: String, text: String) -> some View {
        VStack(spacing: 0) {
            Spacer()
            Text(emoji)
                .font(.system(size: 96))
                .frame(width: 200, height: 200)
                .background(Circle().fill(K.mint))
                .padding(.bottom, 40)
            Text(title).font(.kuki(32, .heavy)).foregroundStyle(K.ink)
            Highlight(text: highlight).font(.kuki(40, .black)).foregroundStyle(K.inkDeep)
            Text(text)
                .font(.kuki(17, .medium))
                .foregroundStyle(K.muted)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
                .padding(.horizontal, 12)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private var budgetStep: some View {
        VStack(spacing: 0) {
            Spacer()
            Text("🎯")
                .font(.system(size: 96))
                .frame(width: 200, height: 200)
                .background(Circle().fill(K.yellow))
                .padding(.bottom, 40)
            Text("¿Cuánto quieres").font(.kuki(32, .heavy)).foregroundStyle(K.ink)
            Highlight(text: "gastar al mes?").font(.kuki(36, .black)).foregroundStyle(K.inkDeep)

            HStack(spacing: 6) {
                Text(Currency.current.symbol).font(.kuki(30, .black))
                TextField("Monto", value: $budget, format: .number.locale(Currency.current.locale))
                    .keyboardType(.numberPad)
                    .focused($editingBudget)
                    .font(.kuki(30, .black))
                    .fixedSize()
                if editingBudget {
                    Button { editingBudget = false } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(K.onButton)
                            .frame(width: 36, height: 36)
                            .background(K.button, in: .circle)
                    }
                    .accessibilityLabel("Listo")
                }
            }
            .foregroundStyle(K.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .kukiCard(radius: 24)
            .padding(.top, 22)
            .animation(.snappy, value: editingBudget)

            Text("¿Tus ingresos varían? Déjalo en 0 y Kuki usará lo que ganes cada mes.")
                .multilineTextAlignment(.center)
                .font(.kuki(14, .medium))
                .foregroundStyle(K.muted)
                .padding(.top, 12)
            Spacer()
        }
        .padding(.horizontal, 24)
        .contentShape(.rect)
        .onTapGesture { editingBudget = false }
    }

    private func next() {
        editingBudget = false
        guard page == count - 1 else { withAnimation { page += 1 }; return }
        Task {
            await Reminder.requestPermission()
            Store.didChange()
            onFinish()
        }
    }
}
