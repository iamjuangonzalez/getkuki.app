import XCTest
@testable import Kuki

final class InsightsTests: XCTestCase {
    func testProjectionAndBreakdown() {
        let cal = Calendar(identifier: .gregorian)
        let day10 = cal.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!
        // 300.000 variables al día 10 de un mes de 30 días → 30.000/día × 20 días que faltan + 300.000 = 900.000
        let variable = [Movement(title: "Mercado", category: .food, amount: -300_000, date: day10)]
        XCTAssertEqual(Insights.projectedSpend(variable, now: day10, cal: cal), 900_000)
        // El arriendo (fijo) se cuenta una vez, no se multiplica por día
        let withRent = variable + [Movement(title: "Arriendo", category: .home, amount: -1_000_000, date: day10)]
        XCTAssertEqual(Insights.projectedSpend(withRent, now: day10, cal: cal), 1_900_000)

        let ms = [
            Movement(title: "Mercado", category: .food, amount: -100_000, date: day10),
            Movement(title: "Rappi", category: .food, amount: -50_000, date: day10),
            Movement(title: "Uber", category: .transport, amount: -30_000, date: day10),
            Movement(title: "Salario", category: .income, amount: 2_000_000, date: day10),
        ]
        let slices = Insights.byCategory(ms)
        XCTAssertEqual(slices.map(\.name), ["Comida", "Transporte"])   // ingresos no cuentan, mayor primero
        XCTAssertEqual(slices.first?.amount, 150_000)
        XCTAssertEqual(Insights.spent(ms), 180_000)
        XCTAssertEqual(Insights.income(ms), 2_000_000)

        let months = Insights.lastMonths(ms, count: 3, now: day10, cal: cal)
        XCTAssertEqual(months.count, 3)
        XCTAssertEqual(months.last?.spent, 180_000)                       // el mes actual va al final
        XCTAssertEqual(months.first?.spent, 0)
    }

    func testComparesSameDaysOfLastMonth() {
        let cal = Calendar(identifier: .gregorian)
        let d = { (m: Int, day: Int) in cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: 12))! }
        let ms = [
            Movement(title: "Mercado", category: .food, amount: -100_000, date: d(12, 3)),
            Movement(title: "Mercado", category: .food, amount: -200_000, date: d(11, 2)),
            Movement(title: "Mercado", category: .food, amount: -900_000, date: d(11, 20)), // después del día 3: no cuenta
        ]
        let c = Insights.changes(ms, now: d(12, 3), cal: cal).first
        XCTAssertEqual(c?.before, 200_000)
        XCTAssertEqual(c?.percent, -50)
    }
}
