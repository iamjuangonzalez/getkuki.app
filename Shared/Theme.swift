import SwiftUI

// MARK: - Colores

extension Color {
    init(hex: UInt) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum K {
    static let bg = Color(hex: 0xFBF4EA)        // crema cálido
    static let ink = Color(hex: 0x123F36)       // verde oscuro principal
    static let inkDeep = Color(hex: 0x0B2A24)   // sombra de botones / texto fuerte
    static let mint = Color(hex: 0x3FD48A)
    static let mintSoft = Color(hex: 0x8BE5B6)
    static let yellow = Color(hex: 0xFFD43B)    // resaltado de palabra clave
    static let coral = Color(hex: 0xFF7A59)
    static let income = Color(hex: 0x1E9E5F)
    static let line = Color(hex: 0xEDE3D6)
    static let muted = Color(hex: 0x6E6A60)
}

// MARK: - Tipografía

extension Font {
    // ponytail: fuente del sistema redondeada; cambiar por una fuente propia aquí cuando haya marca definida
    static func kuki(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Int {
    /// 842000 -> "$ 842.000"
    var cop: String {
        formatted(.currency(code: "COP").locale(Locale(identifier: "es_CO")).precision(.fractionLength(0)))
    }
}

// MARK: - Componentes

/// Tarjeta blanca con borde y "sombra" sólida abajo (efecto 3D).
struct KukiCard: ViewModifier {
    var fill: Color = .white
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .background(fill, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(K.line, lineWidth: 1.5))
            .background(RoundedRectangle(cornerRadius: radius).fill(K.line).offset(y: 5))
    }
}

extension View {
    func kukiCard(fill: Color = .white, radius: CGFloat = 26) -> some View {
        modifier(KukiCard(fill: fill, radius: radius))
    }
}

/// Palabra resaltada en amarillo, como "place." en la referencia.
struct Highlight: View {
    let text: String
    var color = K.yellow
    var body: some View {
        Text(text)
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(color, in: .rect(cornerRadius: 12))
    }
}

/// Tecla del teclado numérico: blanca, se hunde al tocarla.
struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(K.line, lineWidth: 1.5))
            .offset(y: configuration.isPressed ? 3 : 0)
            .background(RoundedRectangle(cornerRadius: 18).fill(K.line).offset(y: 3))
            .animation(.spring(duration: 0.15), value: configuration.isPressed)
    }
}

/// Botón principal: verde oscuro que "se hunde" al tocarlo.
struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.kuki(20))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(K.ink, in: .capsule)
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(Capsule().fill(K.inkDeep).offset(y: 4))
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct KukiProgress: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(K.mint.opacity(0.18))
                Capsule().fill(K.mint).frame(width: g.size.width * value)
            }
        }
        .frame(height: 12)
    }
}

/// ponytail: emoji provisional; reemplazar por la ilustración de Kuki (Image("kuki")) cuando exista.
struct Mascot: View {
    var size: CGFloat = 110
    var body: some View {
        Text("🐷")
            .font(.system(size: size * 0.62))
            .frame(width: size, height: size)
            .background(Circle().fill(.white.opacity(0.35)))
    }
}
