import SwiftUI

/// Tour guiado del primer gasto (y del primer fijo): oscurece la pantalla, deja iluminado el control real
/// y Kuki explica qué tocar. Avanza cuando la persona toca de verdad. Se ve una sola vez.
@Observable final class Tour {
    static let shared = Tour()
    static let doneKey = "tourDone"

    enum Step { case plus, amount, category, save, done, fixed }
    var step: Step?

    /// Arranca si nunca lo vio y aún no ha anotado gastos.
    func startIfNew(hasExpenses: Bool) {
        guard step == nil, !Store.defaults.bool(forKey: Self.doneKey) else { return }
        if hasExpenses { return finish() } // ya sabe usar la app
        step = .plus
    }

    func finish() {
        withAnimation(.snappy) { step = nil }
        Store.defaults.set(true, forKey: Self.doneKey)
    }

    static func text(_ s: Step) -> String {
        switch s {
        case .plus: "¡Hola! Anotemos tu primer gasto. Toca el **+**"
        case .amount: "Escribe cuánto gastaste. Por ejemplo, **15000** por un almuerzo"
        case .category: "Kuki elige la categoría por ti. Toca aquí si quieres cambiarla o poner con qué pagaste"
        case .save: "¡Listo! Toca **Guardar**"
        case .done: "¡Primer gasto anotado! 🎉 Ahora agrega lo que pagas cada mes y te aviso antes de cada cobro"
        case .fixed: "Toca lo que pagas cada mes, como **Arriendo** o **Netflix**"
        }
    }
}

private struct TourKey: PreferenceKey {
    static let defaultValue: [Tour.Step: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Tour.Step: Anchor<CGRect>], nextValue: () -> [Tour.Step: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marca el control que se ilumina en ese paso.
    func tourTarget(_ step: Tour.Step) -> some View {
        anchorPreference(key: TourKey.self, value: .bounds) { [step: $0] }
    }

    /// Dibuja el tour de los pasos que viven en esta pantalla (cada hoja tiene los suyos).
    /// `canNext`: muestra «Siguiente» en pasos que no avanzan solos.
    func tourOverlay(_ steps: Set<Tour.Step>, canNext: Bool = false) -> some View {
        modifier(TourOverlay(steps: steps, canNext: canNext))
    }
}

private struct TourOverlay: ViewModifier {
    let steps: Set<Tour.Step>
    let canNext: Bool

    func body(content: Content) -> some View {
        let step = Tour.shared.step.flatMap { steps.contains($0) ? $0 : nil } // leído aquí para que SwiftUI lo observe
        content
            .overlayPreferenceValue(TourKey.self) { anchors in
                if let step {
                    GeometryReader { proxy in
                        TourLayer(step: step, hole: anchors[step].map { proxy[$0] }, size: proxy.size, canNext: canNext)
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .animation(.snappy, value: step)
    }
}

private struct TourLayer: View {
    let step: Tour.Step
    let hole: CGRect?
    let size: CGSize
    let canNext: Bool
    @State private var pulse = false

    var body: some View {
        let r = hole?.insetBy(dx: -8, dy: -8)
        let radius = r.map { abs($0.width - $0.height) < 12 ? $0.height / 2 : 22 } ?? 0 // botón redondo: hueco redondo
        ZStack(alignment: .topLeading) {
            // Fondo oscuro con hueco: los toques dentro del hueco llegan al control de abajo
            let shape = HoleShape(hole: r, radius: radius)
            shape.fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .contentShape(shape, eoFill: true)
                .onTapGesture {} // los toques fuera del hueco no hacen nada
            if let r {
                RoundedRectangle(cornerRadius: radius)
                    .stroke(K.mint, lineWidth: 3)
                    .frame(width: r.width, height: r.height)
                    .scaleEffect(pulse ? 1.08 : 1).opacity(pulse ? 0 : 1)
                    .offset(x: r.minX, y: r.minY)
                    .allowsHitTesting(false)
                    .onAppear { withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) { pulse = true } }
            }
            bubble
                .frame(width: size.width)
                .offset(y: bubbleY)
        }
    }

    /// Arriba del hueco si está en la mitad de abajo; si no, debajo. Sin hueco, al centro.
    private var bubbleY: CGFloat {
        guard let h = hole else { return size.height * 0.32 }
        return h.midY > size.height / 2 ? max(60, h.minY - 16 - 190) : h.maxY + 16
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Mascot(size: 44)
                Text(.init(Tour.text(step))).font(.kuki(16, .bold)).foregroundStyle(K.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(step == .done ? "Ahora no" : "Saltar") { Tour.shared.finish() }.font(.kuki(14, .bold)).foregroundStyle(K.muted)
                Spacer()
                if step == .done {
                    Button("Agregar un fijo") { Tour.shared.step = .fixed }.buttonStyle(TourButton())
                } else if canNext {
                    Button("Siguiente") { Tour.shared.step = step == .amount ? .category : .save }.buttonStyle(TourButton())
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 360, minHeight: 0)
        .kukiCard(radius: 24)
        .padding(.horizontal, 20)
        .frame(height: 190, alignment: hole.map { $0.midY > size.height / 2 } ?? false ? .bottom : .top)
    }
}

private struct TourButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.kuki(15, .bold)).foregroundStyle(K.onButton)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(K.button, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct HoleShape: Shape {
    let hole: CGRect?
    let radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        if let hole { p.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius)) }
        return p
    }
}
