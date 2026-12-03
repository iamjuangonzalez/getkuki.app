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
}
