import XCTest
@testable import Kuki

final class DiagnosisTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)
    func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: day, hour: 12))! }
    func salary(_ m: Int, _ v: Int = 4_000_000) -> Movement { Movement(title: "Salario", category: .income, amount: v, date: d(m, 1)) }
    func spend(_ m: Int, _ day: Int, _ v: Int) -> Movement { Movement(title: "Gasto", category: .food, amount: -v, date: d(m, day)) }

    func testMonthlyIncome() {
        // Promedio de los 3 meses completos anteriores con ingresos
        let ms = [salary(1, 3_000_000), salary(2, 4_000_000), salary(3, 5_000_000), salary(4, 9_000_000)]
        XCTAssertEqual(Diagnosis.monthlyIncome(ms, now: d(4, 10), cal: cal), 4_000_000)
        // Sin historia: lo de este mes
        XCTAssertEqual(Diagnosis.monthlyIncome([salary(4)], now: d(4, 10), cal: cal), 4_000_000)
        XCTAssertEqual(Diagnosis.monthlyIncome([], now: d(4, 10), cal: cal), 0)
    }

    func testHealthyMonth() {
        // 4M al mes; el mes pasado sobró 1M; este mes va al día 10 con 1M gastado
        let ms = [salary(3), spend(3, 15, 3_000_000), salary(4), spend(4, 5, 1_000_000)]
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 2_000_000, monthlyPayment: 400_000, interestRate: 12)
        let r = Diagnosis.evaluate(movements: ms, goals: [card], fixed: [], now: d(4, 10), cal: cal)
        let level = Dictionary(uniqueKeysWithValues: r.indicators.map { ($0.id, $0.level) })
        XCTAssertEqual(r.monthlyIncome, 4_000_000)
        XCTAssertEqual(level["debt"], .green)      // 10%
        XCTAssertEqual(level["liquidity"], .green) // le quedan 3M y gasta ~33 mil al día
        XCTAssertEqual(level["close"], .green)     // sobró 25%
        XCTAssertEqual(level["cost"], .green)      // 12%
        XCTAssertEqual(r.score, 100)
        XCTAssertEqual(r.scoreLabel, "Sana")
        XCTAssertTrue(r.flags.isEmpty)
    }

    func testRiskyMonth() {
        // 2M al mes, cuotas de 1M (50%), una tarjeta al 30%, el mes pasado faltaron 200 mil
        let ms = [salary(3, 2_000_000), spend(3, 15, 2_200_000), salary(4, 2_000_000), spend(4, 5, 1_800_000)]
        let card = Goal(kind: .debt, name: "Tarjeta", emoji: "", target: 3_000_000, monthlyPayment: 600_000, interestRate: 30)
        let loan = Goal(kind: .debt, name: "Crédito", emoji: "", target: 5_000_000, monthlyPayment: 400_000, interestRate: 18)
        // Cuotas 1M + arriendo 300 mil = 65% de lo que entra
        let rent = FixedExpense(kind: .home, name: "Arriendo", amount: 300_000, day: 5, icon: "house.fill", hex: 0)
        let r = Diagnosis.evaluate(movements: ms, goals: [card, loan], fixed: [rent], now: d(4, 10), cal: cal)
        let level = Dictionary(uniqueKeysWithValues: r.indicators.map { ($0.id, $0.level) })
        XCTAssertEqual(level["debt"], .red)
        XCTAssertEqual(level["liquidity"], .red)
        XCTAssertEqual(level["close"], .red)
        XCTAssertEqual(level["cost"], .yellow)     // (30·3M + 18·5M) / 8M = 22,5%
        XCTAssertEqual(r.score, 13)                // 1 de 8 puntos
        XCTAssertEqual(r.scoreLabel, "En riesgo")
        let flags = Set(r.flags.map(\.id))
        XCTAssertTrue(flags.contains("debt-high"))
        XCTAssertTrue(flags.contains("close-red"))
        XCTAssertTrue(flags.contains("rate-\(card.uid)"))
        XCTAssertTrue(flags.contains("committed"))
    }

    func testNoData() {
        let r = Diagnosis.evaluate(movements: [], goals: [], fixed: [], now: d(4, 10), cal: cal)
        XCTAssertEqual(r.indicators.first { $0.id == "debt" }?.level, .green) // sin deudas
        XCTAssertNil(r.indicators.first { $0.id == "liquidity" }?.level)
        XCTAssertNil(r.score)                     // con un solo indicador no hay puntaje
        XCTAssertEqual(r.scoreLabel, "Faltan datos")
    }
}
