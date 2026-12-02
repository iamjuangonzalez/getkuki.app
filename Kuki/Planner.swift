import Foundation

/// Sugerencias de a dónde mover la plata que va a sobrar en el mes. Todo se calcula en el iPhone, sin IA.
enum Planner {
    struct GoalState: Equatable {
        let id: String
        let name: String
        let emoji: String
        let kind: Goal.Kind
        let remaining: Int        // lo que falta (ahorro) o el saldo (deuda)
        let monthlyPayment: Int
        let interestRate: Double
        let deadline: Date?
    }

    struct Suggestion: Equatable, Identifiable {
        let goalID: String
        let amount: Int
        let text: String
        var id: String { goalID }
    }

    struct Plan: Equatable {
        let surplus: Int          // lo que se proyecta que sobre (negativo si falta)
        let available: Int        // lo que se sugiere mover (deja un colchón del 20%)
        let suggestions: [Suggestion]
        let headline: String
    }

    /// Meses que faltan hasta la fecha (mínimo 1).
    static func monthsLeft(to date: Date, now: Date, cal: Calendar = .current) -> Int {
        max(1, (cal.dateComponents([.month], from: cal.startOfDay(for: now), to: date).month ?? 0) + 1)
    }

    /// Cuánto hay que apartar al mes para llegar a tiempo a una meta con fecha.
    static func neededPerMonth(_ g: GoalState, now: Date, cal: Calendar = .current) -> Int? {
        guard g.kind == .saving, let d = g.deadline, g.remaining > 0 else { return nil }
        return Int((Double(g.remaining) / Double(monthsLeft(to: d, now: now, cal: cal))).rounded(.up))
    }

    static func plan(goals: [GoalState], surplus: Int, now: Date = .now, cal: Calendar = .current) -> Plan {
        let open = goals.filter { $0.remaining > 0 }
        guard surplus > 0 else {
            let hasDebt = open.contains { $0.kind == .debt }
            return Plan(surplus: surplus, available: 0, suggestions: [],
                        headline: hasDebt ? "Este mes vas justo. Cubre las cuotas mínimas y evita gastos extra." : "Este mes vas justo. Cuando te sobre, te digo a dónde moverlo.")
        }
        // Colchón: solo se sugiere mover el 80% de lo que se proyecta que sobre
        var available = round(Int(Double(surplus) * 0.8))
        let total = available
        var out: [Suggestion] = []

        // 1. Deudas: primero la de mayor interés (es la que más plata cuesta); sin tasa, la más pequeña
        let debts = open.filter { $0.kind == .debt }
            .sorted { ($0.interestRate, -$0.remaining) > ($1.interestRate, -$1.remaining) }
        for (i, d) in debts.enumerated() where available > 0 {
            let amount = min(d.remaining, available)
            let why = i == 0 && d.interestRate > 0
                ? "es la de mayor interés (\(format(d.interestRate))% EA)"
                : amount >= d.remaining ? "¡con esto la terminas de pagar! 🎉" : "así sales antes de ella"
            out.append(Suggestion(goalID: d.id, amount: amount, text: "Abona \(amount.money) a \(d.emoji) \(d.name): \(why)."))
            available -= amount
        }

        // 2. Ahorros con fecha: lo necesario para llegar a tiempo
        let dated = open.filter { $0.kind == .saving && $0.deadline != nil }.sorted { $0.deadline! < $1.deadline! }
        for g in dated where available > 0 {
            let need = neededPerMonth(g, now: now, cal: cal) ?? g.remaining
            let amount = min(need, g.remaining, available)
            let date = g.deadline!.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_CO")))
            out.append(Suggestion(goalID: g.id, amount: amount, text: "Aparta \(amount.money) para \(g.emoji) \(g.name): así llegas a tiempo para el \(date)."))
            available -= amount
        }

        // 3. Otros ahorros
        for g in open where g.kind == .saving && g.deadline == nil && available > 0 {
            let amount = min(g.remaining, available)
            out.append(Suggestion(goalID: g.id, amount: amount, text: "Aparta \(amount.money) para \(g.emoji) \(g.name)."))
            available -= amount
        }

        let headline = open.isEmpty
            ? "Este mes te van a sobrar unos \(surplus.money) 🎉 Crea una meta y te digo cómo usarlos."
            : "Este mes te van a sobrar unos \(surplus.money) 🎉 Te sugiero mover \((total - available).money) y dejar el resto de colchón."
        return Plan(surplus: surplus, available: total - available, suggestions: Array(out.prefix(3)), headline: headline)
    }

    /// Redondea hacia abajo a miles (o a decenas de miles si es grande) para que se vea natural.
    static func round(_ n: Int) -> Int {
        let step = n >= 100_000 ? 10_000 : 1_000
        return max(0, n / step * step)
    }

    private static func format(_ rate: Double) -> String {
        rate == rate.rounded() ? String(Int(rate)) : String(format: "%.1f", rate).replacingOccurrences(of: ".", with: ",")
    }
}
