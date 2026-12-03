import XCTest
@testable import Kuki

final class AnalystSummaryTests: XCTestCase {
    func testSummaryHasPlanSimulationsAndDiagnosis() {
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 3_000_000, monthlyPayment: 150_000, interestRate: 32)
        let loan = Goal(kind: .debt, name: "Crédito", emoji: "", target: 8_000_000, monthlyPayment: 300_000, interestRate: 18)
        let salary = Movement(title: "Salario", category: .income, amount: 4_000_000)
        let s = KukiTools.analystSummary(movements: [salary], goals: [card, loan], fixed: [])
        XCTAssertTrue(s.contains("Plan de deudas"))
        XCTAssertTrue(s.contains("Tarjeta →"))                     // avalancha: la de 32% va primero
        XCTAssertTrue(s.contains("Con $\u{00A0}500.000 extra") || s.contains("Con $ 500.000 extra"))
        XCTAssertTrue(s.contains("reducir plazo ahorra"))
        XCTAssertTrue(s.contains("Diagnóstico: puntaje Kuki"))
        XCTAssertTrue(s.contains("Alerta: Tarjeta cobra 32% E.A."))

        // El abono único coincide con el motor
        let r = DebtEngine.prepayment(balance: 3_000_000, ea: 32, payment: 150_000, extra: 500_000)!
        XCTAssertTrue(s.contains(r.termSavings.money))
    }

    func testNoDebts() {
        let s = KukiTools.analystSummary(movements: [], goals: [], fixed: [])
        XCTAssertFalse(s.contains("Plan de deudas"))
        XCTAssertTrue(s.contains("sin datos suficientes"))
    }

    func testSimulateDebtTool() {
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 3_000_000, monthlyPayment: 150_000, interestRate: 32)
        let loan = Goal(kind: .debt, name: "Crédito", emoji: "", target: 8_000_000, monthlyPayment: 300_000, interestRate: 18)
        let monthly = KukiTools.simulateDebt(["extra_monthly": 340_000], movements: [], goals: [card, loan])
        XCTAssertTrue(monthly.hasPrefix("ok:"))
        let base = DebtEngine.plan([card.engineDebt([]), loan.engineDebt([])], extra: 0, strategy: .avalanche)!
        let p = DebtEngine.plan([card.engineDebt([]), loan.engineDebt([])], extra: 340_000, strategy: .avalanche)!
        XCTAssertTrue(monthly.contains((base.totalInterest - p.totalInterest).money))

        let once = KukiTools.simulateDebt(["one_time": 400_000, "debt_name": "crédito"], movements: [], goals: [card, loan])
        XCTAssertTrue(once.contains("a Crédito"))
        let r = DebtEngine.prepayment(balance: 8_000_000, ea: 18, payment: 300_000, extra: 400_000)!
        XCTAssertTrue(once.contains(r.termSavings.money))

        XCTAssertTrue(KukiTools.simulateDebt(["one_time": 9_000_000, "debt_name": "tarjeta"], movements: [], goals: [card, loan]).contains("alcanza para pagar"))
        XCTAssertTrue(KukiTools.simulateDebt([:], movements: [], goals: []).hasPrefix("error"))
    }
}
