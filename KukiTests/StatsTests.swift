import XCTest
@testable import Kuki

final class StatsTests: XCTestCase {
    func testCash() {
        let d = UserDefaults(suiteName: "cashTest")!
        d.removePersistentDomain(forName: "cashTest")
        XCTAssertNil(Stats.cash([], defaults: d))                            // no dio saldo: no se muestra
        d.set(500_000, forKey: "startBalance")
        d.set(Date.now.addingTimeInterval(-60).timeIntervalSince1970, forKey: "startBalanceAt")
        let old = Movement(title: "Antes", category: .food, amount: -9_000, date: .now.addingTimeInterval(-3600))
        let lunch = Movement(title: "Almuerzo", category: .food, amount: -20_000)
        let pay = Movement(title: "Sueldo", category: .other, amount: 1_000_000)
        let card = Movement(title: "TV", category: .home, amount: -800_000); card.chargedDebtID = "visa"
        XCTAssertEqual(Stats.cash([old, lunch, pay, card], main: nil, defaults: d), 1_480_000) // ni lo de antes ni la tarjeta
        // Con cuenta principal: solo bajan sus gastos (y los sin medio); el ingreso entra igual
        lunch.paymentMethod = "Nequi"
        let rent = Movement(title: "Arriendo", category: .home, amount: -300_000); rent.paymentMethod = "Bancolombia"
        XCTAssertEqual(Stats.cash([lunch, pay, card, rent], main: "Bancolombia", defaults: d), 1_200_000)
    }

    func testStreak() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: today)!.addingTimeInterval(3600) }

        XCTAssertEqual(Stats.streak([], today: today), 0)
        XCTAssertEqual(Stats.streak([daysAgo(0), daysAgo(1), daysAgo(1), daysAgo(2), daysAgo(4)], today: today), 3)
        XCTAssertEqual(Stats.streak([daysAgo(1), daysAgo(2)], today: today), 2) // hoy sin registrar: la racha sigue
        XCTAssertEqual(Stats.streak([daysAgo(2)], today: today), 0)
    }

    func testNoSpendDayKeepsStreak() {
        let saved = Store.defaults.string(forKey: Store.noSpendKey)
        defer { Store.defaults.set(saved, forKey: Store.noSpendKey) }
        Store.defaults.removeObject(forKey: Store.noSpendKey)
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: .now)!
        let before = Movement(title: "Café", category: .food, amount: -5_000, date: cal.date(byAdding: .day, value: -2, to: .now)!)

        XCTAssertEqual(Stats.streak(Store.streakDates([before])), 0)      // ayer sin nada: se rompió
        Store.setNoSpend(true, day: yesterday)
        XCTAssertTrue(Store.isNoSpend(yesterday))
        XCTAssertEqual(Stats.streak(Store.streakDates([before])), 2)      // ayer sin gastos: sigue
        Store.setNoSpend(true, day: yesterday)                             // marcar dos veces no duplica
        XCTAssertEqual(Store.noSpendDays().count, 1)
        Store.setNoSpend(false, day: yesterday)
        XCTAssertFalse(Store.isNoSpend(yesterday))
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

    /// Cena de 120.000 entre 3: el mes cuenta solo tu parte, y lo que te devuelven no es ingreso.
    func testSplitCountsOnlyYourShare() {
        let dinner = Movement(title: "Cena", category: .food, amount: -120_000)
        dinner.owed = 80_000
        let back = Movement(title: "Te pagaron · Cena", category: .income, amount: 40_000)
        back.isTransfer = true
        let m = Stats.month([Movement(title: "Salario", category: .income, amount: 1_000_000), dinner, back])
        XCTAssertEqual(m.spent, 40_000)
        XCTAssertEqual(m.income, 1_000_000)
        XCTAssertEqual(Split.owed(120_000, people: 3), 80_000)
        XCTAssertEqual(Split.owed(100_000, people: 3), 66_667) // tu parte se redondea hacia abajo
    }

    func testCategoryLimitUsage() {
        let lunch = Movement(title: "Almuerzo", category: .food, amount: -30_000)
        let dinner = Movement(title: "Cena", category: .food, amount: -120_000)
        dinner.owed = 60_000 // solo cuenta tu parte
        let uber = Movement(title: "Uber", category: .transport, amount: -50_000)
        let u = CategoryLimit.usage([lunch, dinner, uber], limits: ["food": 100_000, "transport": 40_000, "fun": 50_000])
        XCTAssertEqual(u.map(\.key), ["transport", "food", "fun"]) // la más pasada primero
        XCTAssertEqual(u.first { $0.key == "food" }?.spent, 90_000)
        XCTAssertEqual(u.first { $0.key == "fun" }?.spent, 0)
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
