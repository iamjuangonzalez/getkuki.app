import SwiftUI

/// Primera vez: 4 pantallas que muestran lo que hace Kuki, sin pedir datos.
/// Los permisos de avisos se piden al entrar a la app (RootView).
struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0
    private let count = 4

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < count - 1 {
                    Button("Saltar") { onFinish() }.font(.kuki(15, .semibold)).foregroundStyle(K.muted)
                }
            }
            .frame(height: 30)
            .padding(.horizontal, 24)

            TabView(selection: $page) {
                welcome.tag(0)
                Showcase(title: "Anota", highlight: "en segundos",
                         text: "Apple Pay, los SMS de tu banco, tu voz o una foto del recibo. Kuki anota por ti.") { CaptureDemo() }.tag(1)
                Showcase(title: "Sal de deudas", highlight: "con un plan",
                         text: "Te digo a qué deuda abonar primero, cuándo quedas libre y cuánto te ahorras.") { DebtDemo() }.tag(2)
                Showcase(title: "Pregúntale", highlight: "a Kuki ✨",
                         text: "Tu asistente con IA conoce tus números y te responde en tus palabras.") { ChatDemo() }.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(i == page ? K.button : K.line).frame(width: i == page ? 26 : 8, height: 8)
                }
            }
            .animation(.spring(duration: 0.3), value: page)
            .padding(.bottom, 22)
            .accessibilityHidden(true)

            Button(page == count - 1 ? "Empezar" : "Siguiente") {
                if page == count - 1 { onFinish() } else { withAnimation { page += 1 } }
            }
            .buttonStyle(PrimaryButton())
            .padding(.horizontal, 24)
        }
        .padding(.vertical, 20)
        .background(K.bg)
        .sensoryFeedback(.selection, trigger: page)
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer()
            Mascot(size: 170).padding(.bottom, 36)
            Text("¡Hola, soy").font(.kuki(32, .heavy)).foregroundStyle(K.ink)
            Highlight(text: "Kuki!").font(.kuki(42, .black)).foregroundStyle(K.inkDeep)
            Text("Tu analista de bolsillo: anoto tus gastos, te ayudo a salir de deudas y te digo cómo vas.")
                .font(.kuki(17, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
                .padding(.top, 16).padding(.horizontal, 12)
            Label("Tus datos se quedan en tu iPhone y tu iCloud", systemImage: "iphone")
                .font(.kuki(13, .semibold)).foregroundStyle(K.ink)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(K.card, in: .capsule).overlay(Capsule().stroke(K.line, lineWidth: 1.5))
                .padding(.top, 22)
            Spacer()
        }
        .padding(.horizontal, 24)
    }
}

/// Una pantalla del recorrido: mini pantalla animada arriba, título y texto abajo.
private struct Showcase<Demo: View>: View {
    let title: String
    let highlight: String
    let text: String
    @ViewBuilder let demo: () -> Demo

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            demo()
                .frame(maxWidth: 340, minHeight: 300, maxHeight: 300, alignment: .top)
                .clipped()
                .padding(18)
                .background(K.mint.opacity(0.22), in: .rect(cornerRadius: 32))
                .padding(.bottom, 32)
            Text(title).font(.kuki(30, .heavy)).foregroundStyle(K.ink)
            Highlight(text: highlight).font(.kuki(36, .black)).foregroundStyle(K.inkDeep)
            Text(text).font(.kuki(16, .medium)).foregroundStyle(K.muted).multilineTextAlignment(.center)
                .padding(.top, 14).padding(.horizontal, 8)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 24)
    }
}

/// Repite una secuencia de pasos (0…steps) mientras la pantalla está visible.
private struct Sequence: ViewModifier {
    @Binding var step: Int
    let steps: Int
    var pause: Double = 0.9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.task {
            if reduceMotion { step = steps; return }
            while !Task.isCancelled {
                step = 0
                for i in 1...steps {
                    try? await Task.sleep(for: .seconds(pause))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { step = i }
                }
                try? await Task.sleep(for: .seconds(2.6))
            }
        }
    }
}

// MARK: - Mini pantallas

private struct DemoRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String
    let amount: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 38, height: 38).background(color, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.kuki(15, .bold)).foregroundStyle(K.ink)
                Text(detail).font(.kuki(12, .medium)).foregroundStyle(K.muted)
            }
            Spacer(minLength: 4)
            Text(amount).font(.kuki(15, .heavy)).foregroundStyle(K.ink)
        }
        .padding(12)
        .kukiCard(radius: 18)
    }
}

private struct CaptureDemo: View {
    @State private var step = 0

    var body: some View {
        VStack(spacing: 10) {
            bubble(icon: "message.fill", text: "Bancolombia: Compraste $45.000 en RAPPI con tu tarjeta…")
            if step >= 1 {
                DemoRow(icon: "fork.knife", color: Category.food.color, title: "Rappi", detail: "Comida · SMS", amount: "-$45.000")
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if step >= 2 {
                bubble(icon: "mic.fill", text: "«18 mil de almuerzo»")
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            if step >= 3 {
                DemoRow(icon: "fork.knife", color: Category.food.color, title: "Almuerzo", detail: "Comida · Voz", amount: "-$18.000")
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .modifier(Sequence(step: $step, steps: 3))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ejemplo: un SMS del banco y un dictado se convierten en gastos anotados")
    }

    private func bubble(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(K.inkDeep)
                .frame(width: 26, height: 26).background(K.yellow, in: .circle)
            Text(text).font(.kuki(13, .semibold)).foregroundStyle(K.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(K.card.opacity(0.7), in: .rect(cornerRadius: 16))
    }
}

private struct DebtDemo: View {
    @State private var step = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quedas libre de deudas en").font(.kuki(13, .bold)).foregroundStyle(K.inkDeep.opacity(0.75))
                Highlight(text: step >= 3 ? "febrero 2028" : "julio 2028", color: K.yellow, tight: true)
                    .font(.kuki(24, .black)).foregroundStyle(K.inkDeep)
                    .contentTransition(.numericText())
                if step >= 3 {
                    Text("Con 170 mil extra: 5 meses antes 🎉").font(.kuki(13, .heavy)).foregroundStyle(K.inkDeep)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(K.mint, in: .rect(cornerRadius: 20))

            debt(n: 1, icon: "creditcard.fill", color: Color(hex: 0xFFB8A3), name: "Tarjeta Visa", rate: "28% EA",
                 progress: step >= 1 ? (step >= 3 ? 1 : 0.7) : 0.36)
            debt(n: 2, icon: "building.columns.fill", color: K.yellow, name: "Crédito libre inversión", rate: "18% EA",
                 progress: step >= 2 ? (step >= 3 ? 0.55 : 0.3) : 0.1)
        }
        .modifier(Sequence(step: $step, steps: 3, pause: 1.1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ejemplo: plan de pago que muestra cuándo quedas libre de deudas")
    }

    private func debt(n: Int, icon: String, color: Color, name: String, rate: String, progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(n)").font(.kuki(13, .black)).foregroundStyle(K.inkDeep)
                    .frame(width: 24, height: 24).background(n == 1 ? K.yellow : K.line, in: .circle)
                Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(K.inkDeep)
                    .frame(width: 30, height: 30).background(color, in: .rect(cornerRadius: 10))
                Text(name).font(.kuki(14, .bold)).foregroundStyle(K.ink).lineLimit(1)
                Spacer(minLength: 4)
                Text(rate).font(.kuki(12, .bold)).foregroundStyle(K.muted)
            }
            KukiProgress(value: progress)
        }
        .padding(12)
        .kukiCard(radius: 18)
    }
}

private struct ChatDemo: View {
    @State private var step = 0

    var body: some View {
        VStack(spacing: 10) {
            if step >= 1 { user("¿A qué deuda le abono primero?") }
            if step >= 2 {
                kuki("A la **Tarjeta Visa**: cobra 28% E.A., la más cara. Si le abonas 200 mil extra al mes, sales 5 meses antes 🎉")
            }
            if step >= 3 { user("Anota 25 mil de Uber") }
            if step >= 4 {
                Label("Anoté Uber · -$25.000", systemImage: "checkmark")
                    .font(.kuki(13, .heavy)).foregroundStyle(K.inkDeep)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(K.mintSoft, in: .capsule)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
            }
        }
        .modifier(Sequence(step: $step, steps: 4, pause: 1.0))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ejemplo: conversación con Kuki sobre a qué deuda abonar")
    }

    private func user(_ text: String) -> some View {
        Text(text).font(.kuki(14, .semibold)).foregroundStyle(K.onButton)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(K.button, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    private func kuki(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(Pet.current.emoji).font(.system(size: 22))
            Text((try? AttributedString(markdown: text)) ?? AttributedString(text))
                .font(.kuki(14, .semibold)).foregroundStyle(K.ink)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(K.card, in: .rect(cornerRadius: 18))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.move(edge: .leading).combined(with: .opacity))
    }
}
