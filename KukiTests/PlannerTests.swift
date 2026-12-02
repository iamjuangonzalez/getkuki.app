import XCTest
@testable import Kuki

final class PlannerTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)
    func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day))! }

    func testDebtWithHighestInterestFirst_thenDatedSaving() {
        let now = d(2026, 12, 1)
        let goals = [
            Planner.GoalState(id: "loan", name: "Préstamo", emoji: "🏦", kind: .debt, remaining: 2_000_000, monthlyPayment: 0, interestRate: 12, deadline: nil),
            Planner.GoalState(id: "card", name: "Tarjeta", emoji: "💳", kind: .debt, remaining: 150_000, monthlyPayment: 0, interestRate: 28, deadline: nil),
            Planner.GoalState(id: "trip", name: "Viaje", emoji: "✈️", kind: .saving, remaining: 1_200_000, monthlyPayment: 0, interestRate: 0, deadline: d(2027, 3, 15)),
        ]
        // Sobran 500.000 → se sugiere mover 400.000 (80%)
        let plan = Planner.plan(goals: goals, surplus: 500_000, now: now, cal: cal)
        XCTAssertEqual(plan.available, 400_000)
        XCTAssertEqual(plan.suggestions.map(\.goalID), ["card", "loan"])  // la tarjeta (28%) antes que el préstamo
        XCTAssertEqual(plan.suggestions.first?.amount, 150_000)           // la tarjeta se termina de pagar
        XCTAssertEqual(plan.suggestions[1].amount, 250_000)               // lo que queda va al préstamo
    }

    func testDatedSavingGetsWhatItNeedsPerMonth() {
        let now = d(2026, 12, 1)
        let trip = Planner.GoalState(id: "trip", name: "Viaje", emoji: "✈️", kind: .saving, remaining: 1_200_000, monthlyPayment: 0, interestRate: 0, deadline: d(2027, 3, 15))
        XCTAssertEqual(Planner.monthsLeft(to: d(2027, 3, 15), now: now, cal: cal), 4)       // dic, ene, feb, mar
        XCTAssertEqual(Planner.neededPerMonth(trip, now: now, cal: cal), 300_000)
        let plan = Planner.plan(goals: [trip], surplus: 1_000_000, now: now, cal: cal)
        XCTAssertEqual(plan.suggestions.first?.amount, 300_000)
    }

    func testNoSurplusNoSuggestions() {
        let plan = Planner.plan(goals: [], surplus: -50_000)
        XCTAssertTrue(plan.suggestions.isEmpty)
        XCTAssertEqual(plan.available, 0)
    }
}
