import Foundation

/// Diagnóstico "tipo analista de banco" con los datos que ya tiene Kuki. Funciones puras, sin IA.
/// Los umbrales son una primera versión (ver docs/plan-analista.md) y hay que calibrarlos.
enum Diagnosis {
    enum Level: Int, Comparable {
        case red, yellow, green
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    struct Indicator: Identifiable, Equatable {
        let id: String
        let title: String
        let value: String
        /// nil = falta información para calcularlo.
        let level: Level?
        let meaning: String
        let action: String
    }

    struct Flag: Identifiable, Equatable {
        let id: String
        let title: String
        let detail: String
    }

    struct Result: Equatable {
        let monthlyIncome: Int
        let indicators: [Indicator]
        let flags: [Flag]
        /// 0–100, o nil si hay menos de 2 indicadores calculables.
        let score: Int?
        var scoreLabel: String {
            switch score ?? -1 {
            case 80...: "Sana"
            case 60..<80: "Estable"
            case 40..<60: "En alerta"
            case 0..<40: "En riesgo"
            default: "Faltan datos"
            }
        }
    }

    /// Lo que entra al mes: promedio de los últimos 3 meses completos con ingresos.
    /// Si no hay historia, lo que ha entrado este mes.
    static func monthlyIncome(_ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Int {
        let start = cal.dateInterval(of: .month, for: now)!.start
        let past: [Int] = (1...3).compactMap { back in
            let m = cal.date(byAdding: .month, value: -back, to: start)!
            let income = movements.filter { $0.amount > 0 && cal.isDate($0.date, equalTo: m, toGranularity: .month) }.reduce(0) { $0 + $1.amount }
            return income > 0 ? income : nil
        }
        if !past.isEmpty { return past.reduce(0, +) / past.count }
        return movements.filter { $0.amount > 0 && cal.isDate($0.date, equalTo: now, toGranularity: .month) }.reduce(0) { $0 + $1.amount }
    }

    static func evaluate(movements: [Movement], goals: [Goal], fixed: [FixedExpense],
                         now: Date = .now, cal: Calendar = .current) -> Result {
        let income = monthlyIncome(movements, now: now, cal: cal)
        let debts = goals.filter { $0.kind == .debt && $0.target > $0.progress(movements) }
        let installments = debts.reduce(0) { $0 + min($1.payment(movements), $1.target - $1.progress(movements)) }
        let fixedMonth = fixed.reduce(0) { $0 + $1.perMonth }
        var indicators: [Indicator] = []
        var flags: [Flag] = []

        // 1. Endeudamiento: cuotas ÷ lo que entra
        if debts.isEmpty {
            indicators.append(.init(id: "debt", title: "Endeudamiento", value: "Sin deudas", level: .green,
                                    meaning: "No tienes cuotas de deudas registradas.", action: "Si tienes tarjetas o créditos, agrégalos en Metas para verlos aquí."))
        } else if income > 0 {
            let ratio = Double(installments) / Double(income)
            let level: Level = ratio < 0.30 ? .green : ratio <= 0.40 ? .yellow : .red
            indicators.append(.init(id: "debt", title: "Endeudamiento", value: percent(ratio), level: level,
                                    meaning: "Tus cuotas (\(installments.money)) se llevan el \(percent(ratio)) de lo que te entra al mes.",
                                    action: level == .green ? "Vas bien. Los bancos suelen aceptar hasta un 30–40%."
                                        : "Abona primero a la deuda más cara; cada una que termines libera su cuota."))
            if ratio > 0.40 {
                flags.append(.init(id: "debt-high", title: "Tus cuotas pasan del 40% de tus ingresos",
                                   detail: "Es la señal que más miran los bancos. Evita deudas nuevas hasta bajar de ese nivel."))
            }
        } else {
            indicators.append(.init(id: "debt", title: "Endeudamiento", value: "—", level: nil,
                                    meaning: "Para calcularlo, anota lo que te entra.", action: "Registra tus ingresos de este mes."))
        }

        // 2. ¿Te alcanza hasta fin de mes? Lo que queda vs. el gasto diario de los últimos 30 días
        let month = Stats.month(movements, now: now)
        let from = cal.date(byAdding: .day, value: -30, to: now)!
        let daily = Double(movements.filter { $0.amount < 0 && $0.date >= from && $0.date <= now }.reduce(0) { $0 - $1.amount }) / 30
        let daysLeft = Stats.daysLeftInMonth(today: now, cal: cal)
        if month.income > 0, daily > 0 {
            let covered = max(0, Int(Double(month.left) / daily))
            let level: Level = covered >= daysLeft ? .green : Double(covered) >= Double(daysLeft) * 0.7 ? .yellow : .red
            indicators.append(.init(id: "liquidity", title: "¿Te alcanza este mes?",
                                    value: covered >= daysLeft ? "Sí" : "\(covered) de \(daysLeft) días", level: level,
                                    meaning: "Con lo que te queda y tu ritmo de gasto (\(Int(daily.rounded()).money) al día), te alcanza para \(covered) días; faltan \(daysLeft) para fin de mes.",
                                    action: level == .green ? "Lo que sobre al final del mes puede ir a una deuda o a tu ahorro."
                                        : "Baja el gasto diario a unos \((max(0, month.left) / max(daysLeft, 1)).money) para llegar a fin de mes."))
        } else {
            indicators.append(.init(id: "liquidity", title: "¿Te alcanza este mes?", value: "—", level: nil,
                                    meaning: "Hace falta ver lo que entra y lo que gastas este mes.", action: "Anota tus ingresos y gastos de este mes."))
        }

        // 3. Cómo cerraste el mes pasado (en vez del saldo antes del pago, que necesita el extracto)
        let last = cal.date(byAdding: .month, value: -1, to: now)!
        let prev = Stats.month(movements, now: last)
        if prev.income > 0 {
            let ratio = Double(prev.left) / Double(prev.income)
            let level: Level = ratio > 0.10 ? .green : ratio >= 0 ? .yellow : .red
            indicators.append(.init(id: "close", title: "El mes pasado", value: prev.left >= 0 ? "Sobró \(prev.left.money)" : "Faltó \(abs(prev.left).money)",
                                    level: level,
                                    meaning: prev.left >= 0 ? "Te sobró el \(percent(ratio)) de lo que entró." : "Gastaste más de lo que te entró.",
                                    action: level == .green ? "Buen margen. Apártalo apenas te paguen para que no se gaste."
                                        : "Revisa en «Tu mes» las categorías que más subieron."))
            if prev.left < 0 {
                flags.append(.init(id: "close-red", title: "Cerraste el mes pasado en rojo",
                                   detail: "Gastaste \(abs(prev.left).money) más de lo que entró. Si se repite, se cubre con deuda."))
            }
        } else {
            indicators.append(.init(id: "close", title: "El mes pasado", value: "—", level: nil,
                                    meaning: "Todavía no hay un mes completo con ingresos.", action: "En unas semanas Kuki te muestra cómo cerraste."))
        }

        // 4. Costo de la deuda: tasa E.A. promedio ponderada por saldo
        let rated = debts.filter { $0.interestRate > 0 }
        if !rated.isEmpty {
            let balance = rated.reduce(0) { $0 + ($1.target - $1.progress(movements)) }
            let weighted = rated.reduce(0.0) { $0 + $1.interestRate * Double($1.target - $1.progress(movements)) } / Double(max(balance, 1))
            let level: Level = weighted < 15 ? .green : weighted <= 25 ? .yellow : .red
            indicators.append(.init(id: "cost", title: "Costo de tus deudas", value: "\(rate(weighted)) E.A.", level: level,
                                    meaning: "En promedio tus deudas te cobran \(rate(weighted)) efectivo anual.",
                                    action: level == .green ? "Son deudas baratas: no hace falta acelerarlas antes que tu ahorro de emergencia."
                                        : "Ataca primero la de mayor tasa (plan avalancha) o busca una compra de cartera más barata."))
            for d in rated where d.interestRate > 25 {
                flags.append(.init(id: "rate-\(d.uid)", title: "\(d.name) cobra \(rate(d.interestRate)) E.A.",
                                   detail: "Es una tasa alta. Abónale todo lo extra antes que a las demás deudas."))
            }
        } else if !debts.isEmpty {
            indicators.append(.init(id: "cost", title: "Costo de tus deudas", value: "—", level: nil,
                                    meaning: "Ninguna deuda tiene la tasa registrada.", action: "Agrega la tasa E.A.: aparece en el extracto o en la app del banco."))
        }

        // Banderas que no son indicador
        if income > 0, Double(installments + fixedMonth) / Double(income) > 0.6 {
            let r = Double(installments + fixedMonth) / Double(income)
            flags.append(.init(id: "committed", title: "El \(percent(r)) de lo que entra ya está comprometido",
                               detail: "Entre cuotas y gastos fijos (\((installments + fixedMonth).money)) queda poco margen para imprevistos."))
        }
        let missing = debts.filter { $0.payment(movements) <= 0 }
        if !missing.isEmpty {
            flags.append(.init(id: "missing", title: "\(missing.count == 1 ? "Una deuda no tiene" : "\(missing.count) deudas no tienen") cuota",
                               detail: "Sin la cuota, Kuki no puede incluirlas en el endeudamiento ni en el plan de pago."))
        }

        // Con un solo indicador el puntaje engaña (sin datos y sin deudas daría 100): se piden al menos 2
        let levels = indicators.compactMap(\.level)
        let score = levels.count < 2 ? nil : Int((Double(levels.reduce(0) { $0 + ($1 == .green ? 2 : $1 == .yellow ? 1 : 0) }) / Double(levels.count * 2) * 100).rounded())
        return Result(monthlyIncome: income, indicators: indicators, flags: flags, score: score)
    }

    private static func percent(_ r: Double) -> String { "\(Int((r * 100).rounded()))%" }
    private static func rate(_ r: Double) -> String {
        "\(r.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_CO"))))%"
    }
}
