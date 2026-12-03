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

    func testMonthUsesIncomeWhenNoBudget() {
        let ms = [Movement(title: "Salario", category: .income, amount: 4_000_000),
                  Movement(title: "Almuerzo", category: .food, amount: -50_000)]
        XCTAssertEqual(Stats.month(ms).left, 3_950_000)   // lo que entró - lo gastado
        XCTAssertEqual(Stats.month([]).left, 0)
    }
}

final class PaymentMethodTests: XCTestCase {
    func testLegacyAndMatch() {
        XCTAssertEqual(PaymentMethod(legacyName: "Efectivo").kind, .cash)
        XCTAssertEqual(PaymentMethod(legacyName: "Nequi").kind, .wallet)
        XCTAssertEqual(PaymentMethod(legacyName: "Visa").kind, .credit)
        XCTAssertEqual(PaymentMethod(legacyName: "Bancolombia").kind, .debit)

        let visa = PaymentMethod(name: "Visa Bancolombia", kind: .credit, last4: "0292")
        let master = PaymentMethod(name: "Mastercard", kind: .credit, last4: "7189")
        let nequi = PaymentMethod(name: "Nequi", kind: .wallet)
        let all = [visa, master, nequi]
        XCTAssertEqual(visa.label, "Visa Bancolombia ••0292")
        XCTAssertEqual(PaymentMethod.match("Bancolombia: Compraste $45.000,00 en RAPPI con tu T.Cred *0292", in: all), visa)
        XCTAssertEqual(PaymentMethod.match("Compra aprobada tarjeta terminada en 7189 por $10.292", in: all), master)
        XCTAssertEqual(PaymentMethod.match("Nequi: Pagaste $12.000 en D1", in: all), nequi)
        XCTAssertNil(PaymentMethod.match("Compraste $10292 en Exito", in: all))   // "0292" dentro de un monto no cuenta
    }
}
