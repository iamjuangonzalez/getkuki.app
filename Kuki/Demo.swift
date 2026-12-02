#if DEBUG
import SwiftUI
import SwiftData

/// Modo demo para capturas de la App Store. Solo existe en builds de desarrollo.
/// Uso: xcrun simctl launch <sim> co.kuki.app -demo 1 -tab 0 [-add 1] [-all 1]
/// Pestañas: 0 Inicio · 1 Kuki · 2 Metas · 3 Más
enum Demo {
    static let on = UserDefaults.standard.bool(forKey: "demo")
    static var tab: Int { UserDefaults.standard.integer(forKey: "tab") }
    static var openAdd: Bool { UserDefaults.standard.bool(forKey: "add") }
    static var openAll: Bool { UserDefaults.standard.bool(forKey: "all") }
    static var openStats: Bool { UserDefaults.standard.bool(forKey: "stats") }
    static var openFixed: Bool { UserDefaults.standard.bool(forKey: "fixed") }

    /// Base de datos en memoria con un mes creíble; no toca los datos reales.
    static let container: ModelContainer = {
        let c = try! ModelContainer(for: Movement.self, Goal.self, FixedExpense.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = ModelContext(c)
        let cal = Calendar.current
        func ago(_ days: Int, _ hour: Int) -> Date {
            cal.date(bySettingHour: hour, minute: 12, second: 0, of: cal.date(byAdding: .day, value: -days, to: .now)!)!
        }
        // Todo en el mes actual (horas de hoy) para que "Te quedan" se vea realista sin importar la fecha
        let today = { (h: Int, m: Int) in cal.date(bySettingHour: h, minute: m, second: 0, of: .now)! }
        let items: [(String, Category, Int, Date, String, String)] = [
            ("Café", .food, -6_500, today(9, 40), "applepay", "Nequi"),
            ("Uber", .transport, -14_200, today(9, 5), "sms", "Visa"),
            ("Almuerzo", .food, -22_000, today(8, 50), "manual", "Efectivo"),
            ("Netflix", .subscriptions, -26_900, today(8, 30), "sms", "Visa"),
            ("Rappi", .food, -38_400, today(8, 10), "applepay", "Nequi"),
            ("Gasolina", .transport, -90_000, today(7, 50), "sms", "Visa"),
            ("Cine", .fun, -32_000, today(7, 30), "siri", ""),
            ("Mercado", .food, -184_300, today(7, 10), "applepay", "Visa"),
            ("Droguería", .health, -41_700, today(6, 50), "manual", "Efectivo"),
            ("Arriendo", .home, -1_200_000, today(6, 30), "manual", "Visa"),
            ("Salario", .income, 4_200_000, today(6, 0), "sms", "Visa"),
        ]
        for i in items {
            ctx.insert(Movement(title: i.0, category: i.1, amount: i.2, date: i.3, source: i.4, paymentMethod: i.5))
        }
        // Meses anteriores para la tendencia de 6 meses y la comparación
        let past: [(Int, Int, Int)] = [(1, 3_950_000, 3_420_000), (2, 3_800_000, 3_610_000), (3, 4_100_000, 3_150_000),
                                       (4, 3_900_000, 3_700_000), (5, 3_700_000, 3_380_000)]
        for (back, inc, out) in past {
            let d = cal.date(byAdding: .month, value: -back, to: .now)!
            ctx.insert(Movement(title: "Salario", category: .income, amount: inc, date: d, source: "sms"))
            ctx.insert(Movement(title: "Arriendo", category: .home, amount: -1_200_000, date: d))
            ctx.insert(Movement(title: "Mercado", category: .food, amount: -(out - 1_200_000) / 2, date: d))
            ctx.insert(Movement(title: "Transporte", category: .transport, amount: -(out - 1_200_000) / 4, date: d))
            ctx.insert(Movement(title: "Salidas", category: .fun, amount: -(out - 1_200_000) / 4, date: d))
        }
        // Racha de 12 días y nivel 3 (unos 25 registros en días anteriores)
        for d in 1..<26 { ctx.insert(Movement(title: "Tinto", category: .food, amount: -3_000, date: ago(d, 10), source: "widget")) }
        // Gastos fijos de ejemplo, con cobros repartidos en los próximos días
        let day = { (offset: Int) in cal.component(.day, from: cal.date(byAdding: .day, value: offset, to: .now)!) }
        for (t, amount, offset, method) in [("Arriendo", 1_200_000, 3, "Visa"), ("Netflix", 26_900, 1, "Visa"),
                                            ("Spotify", 16_900, 9, "Nequi"), ("Claude Pro", 85_000, 0, "Visa"),
                                            ("Internet", 95_000, 12, ""), ("Luz", 140_000, 18, "")] {
            let tpl = FixedTemplate.all.first { $0.name == t }!
            let f = FixedExpense(kind: tpl.kind, name: t, amount: amount, day: day(offset), icon: tpl.icon, hex: tpl.hex, cancelURL: tpl.cancelURL)
            f.paymentMethod = method
            ctx.insert(f)
        }
        // Metas de ejemplo
        let card = Goal(kind: .debt, name: "Tarjeta Visa", emoji: "💳", target: 1_800_000, monthlyPayment: 250_000, interestRate: 28)
        let trip = Goal(kind: .saving, name: "Viaje a Cartagena", emoji: "✈️", target: 2_400_000, initial: 600_000,
                        deadline: cal.date(byAdding: .month, value: 4, to: .now))
        let fund = Goal(kind: .saving, name: "Fondo de emergencia", emoji: "🛟", target: 5_000_000, initial: 1_350_000)
        card.icon = "creditcard.fill"; trip.icon = "airplane"; trip.hex = 0x9CC3FF; fund.icon = "lifepreserver.fill"
        [card, trip, fund].forEach { ctx.insert($0) }
        for (g, amount, days) in [(card, 400_000, 40), (card, 250_000, 10), (trip, 300_000, 20)] {
            let m = Movement(title: "Abono · \(g.name)", category: .goals, amount: -amount, date: ago(days, 12), source: "goal")
            m.goalID = g.uid
            ctx.insert(m)
        }
        try? ctx.save()
        return c
    }()

    static func prepare() {
        let d = Store.defaults
        d.set(true, forKey: "onboarded")
        d.set(2_500_000, forKey: "budget")
        d.set("COP", forKey: "currency")
        d.set("🐷", forKey: "pet")
        d.set("light", forKey: "appearance")
        d.set(["Efectivo", "Nequi", "Visa"], forKey: "paymentMethods")
    }

    static let chat: [KukiChat.Item] = [
        .init(kind: .user, text: "¿Cuánto llevo en comida este mes?"),
        .init(kind: .kuki, text: "Este mes llevas **$251.200** en comida 🍽️. El mercado fue lo más grande ($184.300). Si bajas un par de domicilios, te ahorras unos $70.000 al mes."),
        .init(kind: .user, text: "Anota 18 mil de almuerzo"),
        .init(kind: .action, text: "✓ Anoté Almuerzo · -$18.000"),
        .init(kind: .kuki, text: "¡Listo! Te quedan **$826.000** este mes, unos $26.600 al día. Vas muy bien 🐷"),
    ]
}
#endif
