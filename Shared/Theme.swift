import SwiftUI

// MARK: - Colores

extension Color {
    init(hex: UInt) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    /// Color que cambia solo entre modo claro y oscuro.
    init(light: UInt, dark: UInt) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

enum K {
    static let bg = Color(light: 0xFBF4EA, dark: 0x0F1D1A)       // crema cálido / verde noche
    static let card = Color(light: 0xFFFFFF, dark: 0x182B26)
    static let ink = Color(light: 0x123F36, dark: 0xE6F2EC)      // texto principal
    static let muted = Color(light: 0x6E6A60, dark: 0x9AB0A8)
    static let line = Color(light: 0xEDE3D6, dark: 0x29403A)
    static let button = Color(light: 0x123F36, dark: 0x3FD48A)   // botón principal / pestaña activa
    static let onButton = Color(light: 0xFFFFFF, dark: 0x0B2A24)
    static let buttonShadow = Color(light: 0x0B2A24, dark: 0x23935C)
    static let income = Color(light: 0x1E9E5F, dark: 0x4BE09A)
    // Fijos: siempre van sobre fondos claros (menta, amarillo, pasteles)
    static let inkDeep = Color(hex: 0x0B2A24)
    static let mint = Color(hex: 0x3FD48A)
    static let mintSoft = Color(hex: 0x8BE5B6)
    static let yellow = Color(hex: 0xFFD43B)                     // resaltado de palabra clave
    static let coral = Color(hex: 0xFF7A59)
}

// MARK: - Tipografía

extension Font {
    // ponytail: fuente del sistema redondeada; cambiar por una fuente propia aquí cuando haya marca definida
    static func kuki(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Colombia primero; luego Latinoamérica, y al final dólar y euro. El orden es el del selector.
enum Currency: String, CaseIterable, Identifiable {
    case COP, MXN, PEN, CLP, ARS, VES, BOB, PYG, UYU, BRL, DOP, CRC, GTQ, HNL, NIO, USD, EUR
    var id: String { rawValue }

    private var info: (name: String, locale: String, flag: String, country: String) {
        switch self {
        case .COP: ("Peso colombiano", "es_CO", "🇨🇴", "Colombia")
        case .MXN: ("Peso mexicano", "es_MX", "🇲🇽", "México")
        case .PEN: ("Sol peruano", "es_PE", "🇵🇪", "Perú")
        case .CLP: ("Peso chileno", "es_CL", "🇨🇱", "Chile")
        case .ARS: ("Peso argentino", "es_AR", "🇦🇷", "Argentina")
        case .VES: ("Bolívar venezolano", "es_VE", "🇻🇪", "Venezuela")
        case .BOB: ("Boliviano", "es_BO", "🇧🇴", "Bolivia")
        case .PYG: ("Guaraní paraguayo", "es_PY", "🇵🇾", "Paraguay")
        case .UYU: ("Peso uruguayo", "es_UY", "🇺🇾", "Uruguay")
        case .BRL: ("Real brasileño", "pt_BR", "🇧🇷", "Brasil")
        case .DOP: ("Peso dominicano", "es_DO", "🇩🇴", "República Dominicana")
        case .CRC: ("Colón costarricense", "es_CR", "🇨🇷", "Costa Rica")
        case .GTQ: ("Quetzal guatemalteco", "es_GT", "🇬🇹", "Guatemala")
        case .HNL: ("Lempira hondureño", "es_HN", "🇭🇳", "Honduras")
        case .NIO: ("Córdoba nicaragüense", "es_NI", "🇳🇮", "Nicaragua")
        case .USD: ("Dólar estadounidense", "en_US", "🇺🇸", "Estados Unidos, Ecuador, Panamá, El Salvador")
        case .EUR: ("Euro", "es_ES", "🇪🇺", "España y la zona euro")
        }
    }
    var name: String { info.name }
    var locale: Locale { Locale(identifier: info.locale) }
    var flag: String { info.flag }
    var country: String { info.country }
    var symbol: String { locale.currencySymbol ?? "$" }

    static var current: Currency { Currency(rawValue: Store.defaults.string(forKey: "currency") ?? "") ?? .COP }
}

extension Int {
    /// 842000 -> "$ 842.000" en la moneda elegida en Ajustes.
    // ponytail: montos enteros, sin centavos; pasar a Decimal si se usan USD/EUR en serio
    var money: String {
        let c = Currency.current
        return formatted(.currency(code: c.rawValue).locale(c.locale).precision(.fractionLength(0)))
    }
}

// MARK: - Componentes

/// Tarjeta blanca con borde y "sombra" sólida abajo (efecto 3D).
struct KukiCard: ViewModifier {
    var fill: Color = K.card
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        content
            .background(fill, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(K.line, lineWidth: 1.5))
            .background(RoundedRectangle(cornerRadius: radius).fill(K.line).offset(y: 5))
    }
}

extension View {
    func kukiCard(fill: Color = K.card, radius: CGFloat = 26) -> some View {
        modifier(KukiCard(fill: fill, radius: radius))
    }
}

/// Palabra resaltada en amarillo, como "place." en la referencia.
struct Highlight: View {
    let text: String
    var color = K.yellow
    var tight = false
    var body: some View {
        Text(text)
            .padding(.horizontal, tight ? 7 : 10)
            .padding(.vertical, tight ? 1 : 2)
            .background(color, in: .rect(cornerRadius: 12))
    }
}

/// Tecla del teclado numérico: blanca, se hunde al tocarla.
struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(K.card, in: .rect(cornerRadius: 18))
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
            .foregroundStyle(K.onButton)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(K.button, in: .capsule)
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(Capsule().fill(K.buttonShadow).offset(y: 4))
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

/// Compañeros que se desbloquean subiendo de nivel. El nombre "Kuki" se queda; cambia el animal.
// ponytail: emojis; reemplazar por ilustraciones propias (Image) cuando existan, misma lista
enum Pet: String, CaseIterable, Identifiable {
    case pig = "🐷", cat = "🐱", dog = "🐶", rabbit = "🐰", bear = "🐻", panda = "🐼", fox = "🦊", frog = "🐸", unicorn = "🦄"
    var id: String { rawValue }
    var emoji: String { rawValue }
    var name: String {
        switch self {
        case .pig: "Marranito"
        case .cat: "Gatico"
        case .dog: "Perrito"
        case .rabbit: "Conejo"
        case .bear: "Osito"
        case .panda: "Panda"
        case .fox: "Zorro"
        case .frog: "Rana"
        case .unicorn: "Unicornio"
        }
    }
    /// Nivel que hay que alcanzar para usarlo.
    var level: Int {
        switch self {
        case .pig, .cat, .dog: 1
        case .rabbit, .bear: 2
        case .panda, .fox: 3
        case .frog: 4
        case .unicorn: 5
        }
    }
    static var current: Pet { Pet(rawValue: Store.defaults.string(forKey: "pet") ?? "") ?? .pig }
}

struct Mascot: View {
    var size: CGFloat = 110
    @AppStorage("pet", store: Store.defaults) private var pet = Pet.pig.rawValue
    var body: some View {
        Text(pet)
            .font(.system(size: size * 0.62))
            .frame(width: size, height: size)
            .background(Circle().fill(.white.opacity(0.35)))
    }
}

extension Binding where Value: AdditiveArithmetic {
    /// Para campos numéricos: con 0 el campo queda vacío (se ve el placeholder) y al escribir no queda un 0 adelante.
    var orEmpty: Binding<Value?> {
        Binding<Value?>(get: { wrappedValue == .zero ? nil : wrappedValue }, set: { wrappedValue = $0 ?? .zero })
    }
}

/// Campo de monto con los separadores de la moneda mientras se escribe (29.939). Con 0 queda vacío.
struct MoneyField: View {
    @Binding var value: Int
    @State private var text = ""

    private static func parse(_ t: String) -> Int { Int(String(t.filter { $0.isASCII && $0.isNumber }.prefix(12))) ?? 0 }
    private static func show(_ v: Int) -> String { v == 0 ? "" : v.formatted(.number.locale(Currency.current.locale)) }

    var body: some View {
        TextField("0", text: $text)
            .onAppear { text = Self.show(value) }
            .onChange(of: text) { _, t in
                let v = Self.parse(t)
                if Self.show(v) != t { text = Self.show(v) }
                if v != value { value = v }
            }
            // Cambios desde afuera (los chips de monto)
            .onChange(of: value) { _, v in if Self.parse(text) != v { text = Self.show(v) } }
    }
}
