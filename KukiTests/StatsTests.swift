import XCTest
@testable import Kuki

final class StatsTests: XCTestCase {
    func testStreak() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: today)!.addingTimeInterval(3600) }

        XCTAssertEqual(Stats.streak([], today: today), 0)
        XCTAssertEqual(Stats.streak([daysAgo(0), daysAgo(1), daysAgo(1), daysAgo(2), daysAgo(4)], today: today), 3)
        XCTAssertEqual(Stats.streak([daysAgo(1), daysAgo(2)], today: today), 2) // hoy sin registrar: la racha sigue
        XCTAssertEqual(Stats.streak([daysAgo(2)], today: today), 0)
    }

    func testLevel() {
        XCTAssertEqual(Stats.level(records: 0).number, 1)
        XCTAssertEqual(Stats.level(records: 13).number, 2)
        XCTAssertEqual(Stats.level(records: 13).missing, 7)
        XCTAssertNil(Stats.level(records: 999).next)
    }
}
