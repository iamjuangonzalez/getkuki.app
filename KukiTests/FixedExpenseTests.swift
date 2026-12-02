import XCTest
@testable import Kuki

final class FixedExpenseTests: XCTestCase {
    func testNextDue() {
        let cal = Calendar(identifier: .gregorian)
        func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day, hour: 15))! }
        func day(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day))! }

        // Hoy cuenta como próximo cobro; si ya pasó, el del mes siguiente
        XCTAssertEqual(FixedExpense.nextDue(cycle: .monthly, day: 10, month: 1, after: d(2026, 3, 10), cal: cal), day(2026, 3, 10))
        XCTAssertEqual(FixedExpense.nextDue(cycle: .monthly, day: 5, month: 1, after: d(2026, 3, 10), cal: cal), day(2026, 4, 5))
        // Diciembre pasa a enero del año siguiente
        XCTAssertEqual(FixedExpense.nextDue(cycle: .monthly, day: 1, month: 1, after: d(2026, 12, 20), cal: cal), day(2027, 1, 1))
        // Día 31 en febrero → último día del mes
        XCTAssertEqual(FixedExpense.nextDue(cycle: .monthly, day: 31, month: 1, after: d(2026, 2, 3), cal: cal), day(2026, 2, 28))
        // Anual
        XCTAssertEqual(FixedExpense.nextDue(cycle: .yearly, day: 15, month: 6, after: d(2026, 3, 1), cal: cal), day(2026, 6, 15))
        XCTAssertEqual(FixedExpense.nextDue(cycle: .yearly, day: 15, month: 2, after: d(2026, 3, 1), cal: cal), day(2027, 2, 15))
    }
}

final class FixedExpensePendingTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)
    func d(_ m: Int, _ day: Int, _ h: Int = 15) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h))! }

    func testLastDueAndPending() {
        let f = FixedExpense(kind: .subscription, name: "Netflix", amount: 26_900, day: 10, icon: "tv.fill", hex: 0)
        XCTAssertEqual(f.lastDue(onOrBefore: d(3, 12), cal: cal), cal.startOfDay(for: d(3, 10)))
        XCTAssertEqual(f.lastDue(onOrBefore: d(3, 10), cal: cal), cal.startOfDay(for: d(3, 10)))
        XCTAssertEqual(f.lastDue(onOrBefore: d(3, 9), cal: cal), cal.startOfDay(for: d(2, 10)))
        // Día 31 en marzo 30 → último cobro fue el 28 de febrero
        let rent = FixedExpense(kind: .home, name: "Arriendo", amount: 1, day: 31, icon: "", hex: 0)
        XCTAssertEqual(rent.lastDue(onOrBefore: d(3, 30), cal: cal), cal.startOfDay(for: d(2, 28)))

        // Pendiente 2 días después; no tras 6 días; no si ya llegó por SMS; no si ya se resolvió
        XCTAssertNotNil(f.pendingDue([], now: d(3, 12), cal: cal))
        XCTAssertNil(f.pendingDue([], now: d(3, 16), cal: cal))
        let sms = Movement(title: "NETFLIX.COM", category: .subscriptions, amount: -26_900, date: d(3, 9))
        XCTAssertNil(f.pendingDue([sms], now: d(3, 12), cal: cal))
        f.lastPaidDue = cal.startOfDay(for: d(3, 10))
        XCTAssertNil(f.pendingDue([], now: d(3, 12), cal: cal))
    }

    func testStillToPay() {
        let rent = FixedExpense(kind: .home, name: "Arriendo", amount: 1_000_000, day: 25, icon: "", hex: 0)
        let net = FixedExpense(kind: .subscription, name: "Netflix", amount: 30_000, day: 5, icon: "", hex: 0)
        // Día 12: el arriendo viene (25), Netflix ya pasó hace 7 días → no cuenta
        XCTAssertEqual(FixedExpense.stillToPay([rent, net], [], now: d(3, 12), cal: cal), 1_000_000)
        // Día 7: Netflix pendiente de hace 2 días también cuenta
        XCTAssertEqual(FixedExpense.stillToPay([rent, net], [], now: d(3, 7), cal: cal), 1_030_000)
        // El arriendo ya se pagó 3 días antes del cobro → no se cuenta doble
        let paid = Movement(title: "Arriendo", category: .home, amount: -1_000_000, date: d(3, 22))
        XCTAssertEqual(FixedExpense.stillToPay([rent, net], [paid], now: d(3, 23), cal: cal), 0)
    }
}
