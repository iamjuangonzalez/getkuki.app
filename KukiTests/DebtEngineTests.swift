import XCTest
@testable import Kuki

/// Valores esperados calculados aparte (Python, misma convención: tasa mensual = (1+E.A.)^(1/12) − 1).
/// Si Android implementa el motor, estos mismos casos deben dar igual.
final class DebtEngineTests: XCTestCase {
    func testRateAndPayment() {
        XCTAssertEqual(DebtEngine.monthlyRate(ea: 28), 0.0207847, accuracy: 1e-7)
        XCTAssertEqual(DebtEngine.monthlyRate(ea: 0), 0)
        XCTAssertEqual(DebtEngine.payment(principal: 10_000_000, ea: 28, months: 36), 397_290)
        XCTAssertEqual(DebtEngine.payment(principal: 1_200_000, ea: 0, months: 12), 100_000)
        XCTAssertEqual(DebtEngine.payment(principal: 0, ea: 28, months: 12), 0)
    }

    func testSchedule() {
        XCTAssertEqual(DebtEngine.schedule(balance: 10_000_000, ea: 28, payment: 397_290),
                       .init(months: 36, interest: 4_302_432))
        // La cuota no cubre los intereses (≈207.847 al mes): nunca se paga
        XCTAssertNil(DebtEngine.schedule(balance: 10_000_000, ea: 28, payment: 200_000))
    }

    func testPrepaymentReduceTermVsInstallment() throws {
        let p = try XCTUnwrap(DebtEngine.prepayment(balance: 10_000_000, ea: 28, monthsLeft: 36, extra: 2_000_000))
        XCTAssertEqual(p.current, .init(months: 36, interest: 4_302_434))
        XCTAssertEqual(p.currentPayment, 397_290)
        // Reducir plazo: misma cuota, 9 meses menos
        XCTAssertEqual(p.reduceTerm, .init(months: 27, interest: 2_472_090))
        XCTAssertEqual(p.monthsGained, 9)
        // Reducir cuota: 36 meses con cuota más baja
        XCTAssertEqual(p.newPayment, 317_832)
        XCTAssertEqual(p.reduceInstallment, .init(months: 36, interest: 3_441_948))
        // Reducir plazo ahorra más intereses
        XCTAssertGreaterThan(p.termSavings, p.installmentSavings)
        XCTAssertNil(DebtEngine.prepayment(balance: 1_000, ea: 28, monthsLeft: 12, extra: 5_000))

        // Partiendo de la cuota real del banco: reducir plazo conserva esa misma cuota
        let real = try XCTUnwrap(DebtEngine.prepayment(balance: 8_000_000, ea: 18, payment: 320_000, extra: 320_000))
        XCTAssertEqual(real.currentPayment, 320_000)
        XCTAssertEqual(real.current.months, 31)
        XCTAssertEqual(real.reduceInstallment.months, 31)
        XCTAssertLessThan(real.newPayment, 320_000)
        XCTAssertNil(DebtEngine.prepayment(balance: 8_000_000, ea: 18, payment: 100_000, extra: 320_000)) // cuota no cubre intereses
    }

    func testAvalancheVsSnowball() throws {
        let debts = [
            DebtEngine.Debt(id: "tarjeta", balance: 3_000_000, ea: 32, minimumPayment: 150_000),
            DebtEngine.Debt(id: "celular", balance: 500_000, ea: 12, minimumPayment: 50_000),
            DebtEngine.Debt(id: "consumo", balance: 8_000_000, ea: 18, minimumPayment: 300_000),
        ]
        let avalanche = try XCTUnwrap(DebtEngine.plan(debts, extra: 200_000, strategy: .avalanche))
        XCTAssertEqual(avalanche.order, ["tarjeta", "consumo", "celular"])
        XCTAssertEqual(avalanche.payoffMonth, ["tarjeta": 10, "celular": 11, "consumo": 20])
        XCTAssertEqual(avalanche.totalInterest, 1_823_493)
        XCTAssertEqual(avalanche.months, 20)

        let snowball = try XCTUnwrap(DebtEngine.plan(debts, extra: 200_000, strategy: .snowball))
        XCTAssertEqual(snowball.order, ["celular", "tarjeta", "consumo"])
        XCTAssertEqual(snowball.payoffMonth, ["celular": 3, "tarjeta": 10, "consumo": 20])
        XCTAssertEqual(snowball.totalInterest, 1_862_076)
        // Avalancha paga menos intereses; bola de nieve termina la primera deuda antes
        XCTAssertLessThan(avalanche.totalInterest, snowball.totalInterest)
    }

    func testExtraShortensPlan() throws {
        let debts = [
            DebtEngine.Debt(id: "tarjeta", balance: 3_000_000, ea: 28, minimumPayment: 150_000),
            DebtEngine.Debt(id: "consumo", balance: 8_000_000, ea: 18, minimumPayment: 300_000),
            DebtEngine.Debt(id: "digital", balance: 600_000, ea: 35, minimumPayment: 60_000),
        ]
        let none = try XCTUnwrap(DebtEngine.plan(debts, extra: 0, strategy: .avalanche))
        let some = try XCTUnwrap(DebtEngine.plan(debts, extra: 200_000, strategy: .avalanche))
        XCTAssertEqual(none.months, 29); XCTAssertEqual(none.totalInterest, 2_861_963)
        XCTAssertEqual(some.months, 19); XCTAssertEqual(some.totalInterest, 1_825_517)
        XCTAssertEqual(some.payoffMonth, ["digital": 3, "tarjeta": 10, "consumo": 19])
    }

    func testImpossiblePlanAndEmpty() {
        // Mínimo menor que los intereses del mes: no hay plan
        let stuck = [DebtEngine.Debt(id: "a", balance: 10_000_000, ea: 30, minimumPayment: 100_000)]
        XCTAssertNil(DebtEngine.plan(stuck, extra: 0, strategy: .avalanche))
        XCTAssertEqual(DebtEngine.plan([], extra: 0, strategy: .snowball)?.months, 0)
    }
}

final class DebtPaymentTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)
    func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: day, hour: 12))! }

    func testPendingPayment() {
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 1_000_000, monthlyPayment: 150_000, interestRate: 28)
        // Sin día de pago no se proyecta nada
        XCTAssertEqual(card.pendingPayment([], now: d(3, 5), cal: cal), 0)

        card.paymentDay = 15
        XCTAssertEqual(card.nextPayment(after: d(3, 5), cal: cal), cal.startOfDay(for: d(3, 15)))
        XCTAssertEqual(card.pendingPayment([], now: d(3, 5), cal: cal), 150_000)    // falta pagar este mes
        XCTAssertEqual(card.pendingPayment([], now: d(3, 20), cal: cal), 0)         // la próxima es en abril

        // Ya abonó en los días antes del pago: no cuenta otra vez
        let abono = Movement(title: "Abono · Tarjeta", category: .goals, amount: -150_000, date: d(3, 10))
        abono.goalID = card.uid
        XCTAssertTrue(card.isPaid(due: d(3, 15), [abono], cal: cal))
        XCTAssertEqual(card.pendingPayment([abono], now: d(3, 12), cal: cal), 0)

        // Si falta menos que la cuota, proyecta solo lo que falta
        let almost = Goal(kind: .debt, name: "Casi", emoji: "", target: 100_000, monthlyPayment: 150_000)
        almost.paymentDay = 15
        XCTAssertEqual(almost.pendingPayment([], now: d(3, 5), cal: cal), 100_000)
        XCTAssertEqual(Goal.stillToPay([card, almost], [], now: d(3, 5), cal: cal), 250_000)
    }

    func testUnpaidRecentDue() {
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 1_000_000, monthlyPayment: 150_000)
        card.paymentDay = 15
        XCTAssertNil(card.unpaidRecentDue([], now: d(3, 14), cal: cal))                       // aún no llega
        XCTAssertEqual(card.unpaidRecentDue([], now: d(3, 15), cal: cal), cal.startOfDay(for: d(3, 15)))
        XCTAssertEqual(card.unpaidRecentDue([], now: d(3, 19), cal: cal), cal.startOfDay(for: d(3, 15)))
        XCTAssertNil(card.unpaidRecentDue([], now: d(3, 22), cal: cal))                       // pasaron más de 5 días
        card.lastSkippedDue = d(3, 15)
        XCTAssertNil(card.unpaidRecentDue([], now: d(3, 16), cal: cal))                       // dijo "aún no"
        // Pagó tarde (4 días después): ya no pregunta
        card.lastSkippedDue = nil
        let late = Movement(title: "Abono · Tarjeta", category: .goals, amount: -150_000, date: d(3, 19))
        late.goalID = card.uid
        XCTAssertNil(card.unpaidRecentDue([late], now: d(3, 19), cal: cal))
    }
}

final class CreditCardTests: XCTestCase {
    func testChargesAndTransfers() {
        let card = Goal(kind: .debt, name: "Visa", emoji: "", target: 1_000_000, monthlyPayment: 100_000)
        card.debtType = "card"
        let purchase = Movement(title: "Mercado", category: .food, amount: -200_000)
        purchase.chargedDebtID = card.uid
        let payment = Movement(title: "Abono · Visa", category: .goals, amount: -300_000)
        payment.goalID = card.uid
        payment.isTransfer = true
        let salary = Movement(title: "Salario", category: .income, amount: 3_000_000)
        let all = [purchase, payment, salary]

        // La compra sube la deuda y el pago la baja: 1.000.000 + 200.000 − 300.000
        XCTAssertEqual(card.target - card.progress(all), 900_000)
        XCTAssertEqual(card.paid(all), 300_000)
        // De las compras con la tarjeta, ningún abono cubre nada aún; tras el pago de 300.000 no queda nada por cubrir
        XCTAssertEqual(card.unpaidCharges([purchase]), 200_000)
        XCTAssertEqual(card.unpaidCharges(all), 0)
        // "Te quedan": la compra cuenta como gasto, el pago a la tarjeta no (no se resta dos veces)
        XCTAssertEqual(Stats.month(all).spent, 200_000)
        XCTAssertEqual(Stats.month(all).left, 2_800_000)
        XCTAssertEqual(Insights.spent(all), 200_000)
    }

    func testInstallmentsAddToMonthlyPayment() {
        let cal = Calendar(identifier: .gregorian)
        let d = { (m: Int, day: Int) in cal.date(from: DateComponents(year: 2026, month: m, day: day))! }
        let card = Goal(kind: .debt, name: "NU", emoji: "", target: 500_000, monthlyPayment: 100_000)
        card.debtType = "card"
        card.paymentDay = 5
        // Compra de 300.000 a 3 cuotas sin intereses (tasa 0) en marzo: se cobra abril, mayo y junio
        let tv = Movement(title: "TV", category: .home, amount: -300_000, date: d(3, 20))
        tv.chargedDebtID = card.uid
        tv.installments = 3
        // Compra de 50.000 a 1 cuota en abril: toda en mayo
        let food = Movement(title: "Mercado", category: .food, amount: -50_000, date: d(4, 10))
        food.chargedDebtID = card.uid
        let all = [tv, food]

        XCTAssertEqual(card.payment(all, due: d(3, 5), cal: cal), 100_000)            // marzo: solo la cuota escrita
        XCTAssertEqual(card.payment(all, due: d(4, 5), cal: cal), 200_000)            // + 1/3 del TV
        XCTAssertEqual(card.payment(all, due: d(5, 5), cal: cal), 250_000)            // + TV + mercado
        XCTAssertEqual(card.payment(all, due: d(7, 5), cal: cal), 100_000)            // el TV ya se pagó
        food.installments = 0                                                          // llegó por SMS, sin confirmar: cuenta como 1
        XCTAssertEqual(card.payment(all, due: d(5, 5), cal: cal), 250_000)
        // Con tasa, la cuota de la compra incluye intereses (más de 100.000 al mes)
        card.interestRate = 28
        XCTAssertGreaterThan(card.payment([tv], due: d(4, 5), cal: cal), 200_000)
    }

    func testSetBalanceMatchesBank() {
        let card = Goal(kind: .debt, name: "NU", emoji: "", target: 500_000, monthlyPayment: 100_000)
        let buy = Movement(title: "TV", category: .home, amount: -80_000)
        buy.chargedDebtID = card.uid
        let pay = Movement(title: "Abono", category: .goals, amount: -30_000)
        pay.goalID = card.uid
        card.setBalance(1_200_000, [buy, pay])
        XCTAssertEqual(card.target - card.progress([buy, pay]), 1_200_000)
    }

    func testCutoffDecidesFirstInstallment() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Bogota")!
        func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: 12))! }
        let card = Goal(kind: .debt, name: "Visa", emoji: "💳", target: 0)
        card.cutoffDay = 15; card.paymentDay = 5   // corte el 15, paga el 5 del mes siguiente
        let early = Movement(title: "TV", category: .home, amount: -300_000, date: d(3, 10)); early.chargedDebtID = card.uid; early.installments = 3
        let late = Movement(title: "Bici", category: .fun, amount: -100_000, date: d(3, 20)); late.chargedDebtID = card.uid; late.installments = 1
        XCTAssertEqual(card.payment([early, late], due: d(4, 5), cal: cal), 100_000)            // abril: 1ª cuota de la TV (sin tasa)
        XCTAssertEqual(card.payment([early, late], due: d(5, 5), cal: cal), 200_000)            // mayo: 2ª de la TV + la bici (pasó el corte)
        XCTAssertEqual(card.dueDate(forPurchase: d(3, 20), cal: cal), cal.date(from: DateComponents(year: 2026, month: 5, day: 5))!)
        card.paymentDay = 30                        // paga el 30 del mismo mes del corte
        XCTAssertEqual(card.payment([early], due: d(3, 30), cal: cal), 100_000)
    }
}
