import SwiftUI
import SwiftData

enum Category: String, Codable, CaseIterable {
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

@Model
final class Movement {
    var title: String
    var category: Category
    var amount: Int // negativo = gasto, positivo = ingreso
    var date: Date

    init(title: String, category: Category, amount: Int, date: Date = .now) {
        self.title = title
        self.category = category
        self.amount = amount
        self.date = date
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
