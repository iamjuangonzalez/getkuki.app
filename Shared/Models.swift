import SwiftUI
import SwiftData

enum Category: String, Codable, CaseIterable, Sendable {
    case food, transport, home, fun, health, subscriptions, other, income

    static let expenses: [Category] = [.food, .transport, .home, .fun, .health, .subscriptions, .other]

    var name: String {
        switch self {
        case .food: "Comida"
        case .transport: "Transporte"
        case .home: "Hogar"
        case .fun: "Ocio"
        case .health: "Salud"
        case .subscriptions: "Suscripciones"
        case .other: "Otros"
        case .income: "Ingreso"
        }
    }
    var icon: String {
        switch self {
        case .food: "fork.knife"
        case .transport: "car.fill"
        case .home: "house.fill"
        case .fun: "gamecontroller.fill"
        case .health: "cross.case.fill"
        case .subscriptions: "play.rectangle.fill"
        case .other: "square.grid.2x2.fill"
        case .income: "arrow.down.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .food: K.yellow
        case .transport: Color(hex: 0x9CC3FF)
        case .home: Color(hex: 0xC9B6FF)
        case .fun: Color(hex: 0xFFC2DD)
        case .health: Color(hex: 0xB5EAD7)
        case .subscriptions: Color(hex: 0xFFB8A3)
        case .other: Color(hex: 0xE8DFD2)
        case .income: K.mintSoft
        }
    }
}

// Todos los campos tienen valor por defecto y no hay @Attribute(.unique): así lo exige CloudKit
// para sincronizar con iCloud más adelante sin migrar datos.
@Model
final class Movement {
    var title: String = ""
    var category: Category = Category.other
    var amount: Int = 0 // negativo = gasto, positivo = ingreso
    var date: Date = Date.now
    var source: String = "manual" // manual | siri | applepay | sms | widget
    var paymentMethod: String = "" // "Nequi", "Efectivo"... vacío si no se sabe

    init(title: String, category: Category, amount: Int, date: Date = .now,
         source: String = "manual", paymentMethod: String = "") {
        self.title = title
        self.category = category
        self.amount = amount
        self.date = date
        self.source = source
        self.paymentMethod = paymentMethod
    }

    var sourceLabel: String? {
        switch source {
        case "siri": "Siri"
        case "applepay": "Apple Pay"
        case "sms": "SMS"
        case "widget": "Widget"
        case "kuki": "Kuki ✨"
        default: nil
        }
    }
}

/// Adivina la categoría por palabras clave del comercio o la nota.
enum Categorizer {
    // ponytail: búsqueda por subcadena con palabras largas; pasar a IA en el iPhone (Fase 3) cuando falle seguido
    static let rules: [(Category, [String])] = [
        (.food, ["rappi", "restaurante", "almuerzo", "desayuno", "cena", "café", "cafe", "tinto", "domicilio",
                 "ifood", "mcdonald", "burger", "pizza", "panader", "juan valdez", "oxxo", "exito", "éxito",
                 "carulla", "jumbo", "olimpica", "mercado", "comida", "frisby", "crepes"]),
        (.transport, ["uber", "didi", "cabify", "taxi", "indriver", "gasolina", "terpel", "primax", "peaje",
                      "transmilenio", "parqueadero", "parking"]),
        (.subscriptions, ["netflix", "spotify", "disney", "hbo", "prime video", "apple.com", "icloud",
                          "youtube", "chatgpt", "openai"]),
        (.health, ["farmacia", "droguer", "cruz verde", "medic", "clinica", "clínica", "odonto", "gimnasio", "smartfit"]),
        (.home, ["arriendo", "epm", "codensa", "enel", "vanti", "claro", "movistar", "tigo", "internet",
                 "acueducto", "administracion", "administración"]),
        (.fun, ["cine", "cinemark", "steam", "playstation", "xbox", "concierto", "tuboleta", "discoteca"]),
    ]

    static func guess(_ text: String?) -> Category? {
        guard let t = text?.lowercased(), !t.isEmpty else { return nil }
        return rules.first { _, words in words.contains { t.contains($0) } }?.0
    }
}

/// Cálculos de la gamificación. Funciones puras para poder probarlas (ver KukiTests).
enum Stats {
    static let levels = ["Ahorrador novato", "Domador de gastos", "Guardián del bolsillo",
                         "Maestro de la plata", "Leyenda Kuki"]
    static let perLevel = 10 // registros para subir de nivel

    /// Días seguidos con al menos un registro. Si hoy aún no registras, la racha de ayer sigue viva.
    static func streak(_ dates: [Date], today: Date = .now, cal: Calendar = .current) -> Int {
        let days = Set(dates.map { cal.startOfDay(for: $0) })
        var day = cal.startOfDay(for: today)
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while days.contains(day) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    static func level(records: Int) -> (number: Int, name: String, next: String?, progress: Double, missing: Int) {
        let i = min(records / perLevel, levels.count - 1)
        guard i < levels.count - 1 else { return (i + 1, levels[i], nil, 1, 0) }
        let done = records % perLevel
        return (i + 1, levels[i], levels[i + 1], Double(done) / Double(perLevel), perLevel - done)
    }

    /// Días que quedan en el mes, contando hoy.
    static func daysLeftInMonth(today: Date = .now, cal: Calendar = .current) -> Int {
        cal.range(of: .day, in: .month, for: today)!.count - cal.component(.day, from: today) + 1
    }
}
