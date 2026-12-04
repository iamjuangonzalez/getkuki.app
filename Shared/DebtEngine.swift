import Foundation

/// Motor de cálculo de deudas. Funciones puras, sin IA: la IA explica estos números, nunca los inventa.
/// Tasas en % efectivo anual (28 = 28% E.A.), como `Goal.interestRate`. Montos en pesos enteros.
/// Los mismos casos de `DebtEngineTests` deben dar igual en Android.
enum DebtEngine {
    /// Saldo menor a medio centavo cuenta como pagado (evita meses fantasma por redondeo).
    private static let paidOff = 0.005
    /// Tope de simulación: 50 años. Más que eso es una deuda que nunca se paga.
    private static let maxMonths = 600

    /// Tasa mensual equivalente: (1 + E.A.)^(1/12) − 1. 28% E.A. → 2,0785% mensual.
    static func monthlyRate(ea: Double) -> Double { pow(1 + ea / 100, 1.0 / 12) - 1 }

    /// Cuota fija (sistema francés) para pagar `principal` en `months` meses.
    static func payment(principal: Int, ea: Double, months: Int) -> Int {
        guard principal > 0, months > 0 else { return 0 }
        let i = monthlyRate(ea: ea), b = Double(principal)
        let p = i == 0 ? b / Double(months) : b * i / (1 - pow(1 + i, -Double(months)))
        return Int(p.rounded())
    }

    struct Schedule: Equatable {
        let months: Int
        let interest: Int
    }

    /// Cuántos meses y cuántos intereses cuesta pagar `balance` con una cuota fija.
    /// nil si la cuota no alcanza ni para los intereses.
    static func schedule(balance: Int, ea: Double, payment: Int) -> Schedule? {
        simulate(balance: Double(balance), rate: monthlyRate(ea: ea), payment: Double(payment))
    }

    private static func simulate(balance: Double, rate: Double, payment: Double) -> Schedule? {
        var b = balance, months = 0, interest = 0.0
        guard b <= paidOff || payment > b * rate else { return nil }
        while b > paidOff && months < maxMonths {
            let x = b * rate
            interest += x
            b += x - min(payment, b + x)
            months += 1
        }
        return b > paidOff ? nil : Schedule(months: months, interest: Int(interest.rounded()))
    }

    // MARK: - Abono extra: ¿reducir plazo o reducir cuota?

    struct Prepayment: Equatable {
        let current: Schedule
        let currentPayment: Int
        /// Misma cuota, menos meses.
        let reduceTerm: Schedule
        /// Mismos meses, cuota más baja.
        let reduceInstallment: Schedule
        let newPayment: Int

        var termSavings: Int { current.interest - reduceTerm.interest }
        var installmentSavings: Int { current.interest - reduceInstallment.interest }
        var monthsGained: Int { current.months - reduceTerm.months }
    }

    /// Compara las dos opciones del banco al abonar `extra` hoy a un crédito con `monthsLeft` cuotas pendientes.
    static func prepayment(balance: Int, ea: Double, monthsLeft: Int, extra: Int) -> Prepayment? {
        guard balance > 0, monthsLeft > 0 else { return nil }
        return prepayment(balance: balance, rate: monthlyRate(ea: ea),
                          payment: exactPayment(Double(balance), monthlyRate(ea: ea), monthsLeft), monthsLeft: monthsLeft, extra: extra)
    }

    /// Igual, partiendo de la cuota real que cobra el banco (lo que la persona conoce de su crédito).
    static func prepayment(balance: Int, ea: Double, payment: Int, extra: Int) -> Prepayment? {
        guard let months = schedule(balance: balance, ea: ea, payment: payment)?.months else { return nil }
        return prepayment(balance: balance, rate: monthlyRate(ea: ea), payment: Double(payment), monthsLeft: months, extra: extra)
    }

    private static func prepayment(balance: Int, rate i: Double, payment pay: Double, monthsLeft: Int, extra: Int) -> Prepayment? {
        guard balance > 0, monthsLeft > 0, extra > 0, extra < balance else { return nil }
        let rest = Double(balance - extra)
        let newPay = exactPayment(rest, i, monthsLeft)
        guard let current = simulate(balance: Double(balance), rate: i, payment: pay),
              let term = simulate(balance: rest, rate: i, payment: pay),
              let installment = simulate(balance: rest, rate: i, payment: newPay) else { return nil }
        return Prepayment(current: current, currentPayment: Int(pay.rounded()), reduceTerm: term,
                          reduceInstallment: installment, newPayment: Int(newPay.rounded()))
    }

    private static func exactPayment(_ b: Double, _ i: Double, _ n: Int) -> Double {
        i == 0 ? b / Double(n) : b * i / (1 - pow(1 + i, -Double(n)))
    }

    // MARK: - Plan con varias deudas

    struct Debt: Equatable {
        let id: String
        let balance: Int
        let ea: Double
        let minimumPayment: Int
    }

    enum Strategy {
        /// Primero la tasa más alta: paga menos intereses.
        case avalanche
        /// Primero el saldo más pequeño: libera cuotas antes y motiva.
        case snowball
    }

    struct Plan: Equatable {
        /// Mes (desde hoy, empezando en 1) en que queda en cero cada deuda.
        let payoffMonth: [String: Int]
        let totalInterest: Int
        let months: Int
        /// Orden en que el plan ataca las deudas.
        let order: [String]
    }

    /// Cada mes: intereses, mínimo a todas y todo lo que sobra (`extra` + cuotas de deudas ya pagadas)
    /// a la primera de la lista. nil si los mínimos no alcanzan para que alguna deuda baje.
    static func plan(_ debts: [Debt], extra: Int, strategy: Strategy) -> Plan? {
        // iCloud no impide ids repetidos: una deuda duplicada se cuenta una vez (si no, el plan nunca cierra)
        var seen = Set<String>()
        let open = debts.filter { $0.balance > 0 && seen.insert($0.id).inserted }
        guard !open.isEmpty else { return Plan(payoffMonth: [:], totalInterest: 0, months: 0, order: []) }
        let order = open.sorted { a, b in
            switch strategy {
            case .avalanche: a.ea != b.ea ? a.ea > b.ea : a.balance < b.balance
            case .snowball: a.balance != b.balance ? a.balance < b.balance : a.ea > b.ea
            }
        }.map(\.id)

        var balance = Dictionary(uniqueKeysWithValues: open.map { ($0.id, Double($0.balance)) })
        let rate = Dictionary(uniqueKeysWithValues: open.map { ($0.id, monthlyRate(ea: $0.ea)) })
        let minimum = Dictionary(uniqueKeysWithValues: open.map { ($0.id, Double($0.minimumPayment)) })
        let budgetPerMonth = minimum.values.reduce(0, +) + Double(max(extra, 0))
        var paid: [String: Int] = [:], interest = 0.0, month = 0

        while balance.values.contains(where: { $0 > paidOff }) && month < maxMonths {
            month += 1
            for id in order where balance[id]! > paidOff {
                let x = balance[id]! * rate[id]!
                interest += x
                balance[id]! += x
            }
            var budget = budgetPerMonth
            for id in order where balance[id]! > paidOff {
                let p = min(minimum[id]!, balance[id]!)
                balance[id]! -= p
                budget -= p
            }
            for id in order where balance[id]! > paidOff && budget > 0 {
                let p = min(budget, balance[id]!)
                balance[id]! -= p
                budget -= p
            }
            for id in order where balance[id]! <= paidOff && paid[id] == nil { paid[id] = month }
        }
        guard paid.count == order.count else { return nil }
        return Plan(payoffMonth: paid, totalInterest: Int(interest.rounded()), months: month, order: order)
    }
}
