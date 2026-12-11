import XCTest
import SwiftData
@testable import Kuki

final class CloudBackupTests: XCTestCase {
    private func context() throws -> ModelContext {
        let schema = Schema([Movement.self, Goal.self, FixedExpense.self])
        return ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    private func sample(_ ctx: ModelContext) {
        let debt = Goal(kind: .debt, name: "Visa", emoji: "💳", target: 3_000_000, monthlyPayment: 150_000, interestRate: 32)
        debt.paymentDay = 15
        debt.debtType = "card"
        let lunch = Movement(title: "Almuerzo", category: .food, amount: -18_000, source: "siri", paymentMethod: "Visa ••0292")
        lunch.chargedDebtID = debt.uid
        lunch.owed = 9_000; lunch.owedPaid = 4_000
        let payment = Movement(title: "Abono Visa", category: .goals, amount: -200_000)
        payment.goalID = debt.uid
        payment.isTransfer = true
        let netflix = FixedExpense(kind: .subscription, name: "Netflix", amount: 26_900, day: 5, icon: "tv", hex: 0xE50914)
        netflix.cycle = .yearly
        ctx.insert(debt); ctx.insert(lunch); ctx.insert(payment); ctx.insert(netflix)
        try? ctx.save()
    }

    func testRoundTrip() throws {
        let a = try context(), b = try context()
        let prefsA = UserDefaults(suiteName: "test-backup-a")!, prefsB = UserDefaults(suiteName: "test-backup-b")!
        prefsA.removePersistentDomain(forName: "test-backup-a"); prefsB.removePersistentDomain(forName: "test-backup-b")
        prefsA.set("2026-12-01", forKey: Store.noSpendKey)
        sample(a)

        let json = try CloudBackup.encoder.encode(CloudBackup.snapshot(a, defaults: prefsA))
        let restored = try CloudBackup.decoder.decode(CloudBackup.Snapshot.self, from: json)
        XCTAssertEqual(CloudBackup.merge(restored, into: b, defaults: prefsB), 4)

        // Se compara con lo que viajó en JSON: las fechas pierden nanosegundos al pasar a segundos Unix
        let original = restored, copy = CloudBackup.snapshot(b, defaults: prefsB)
        XCTAssertEqual(Set(copy.movements.map(\.uid)), Set(original.movements.map(\.uid)))
        for m in original.movements { XCTAssertEqual(copy.movements.first { $0.uid == m.uid }, m) }
        XCTAssertEqual(copy.goals, original.goals)
        XCTAssertEqual(copy.fixed, original.fixed)
        XCTAssertEqual(prefsB.string(forKey: Store.noSpendKey), "2026-12-01")
    }

    /// Recuperar dos veces (o iCloud trayendo lo mismo) no duplica; lo local no se pisa.
    func testMergeAndDedupe() throws {
        let a = try context(), b = try context()
        sample(a)
        let s = CloudBackup.snapshot(a)
        CloudBackup.merge(s, into: b)
        XCTAssertEqual(CloudBackup.merge(s, into: b), 0)

        // Simula iCloud trayendo copias del mismo dato
        s.movements.forEach { b.insert($0.make()) }
        try b.save()
        XCTAssertEqual(try b.fetchCount(FetchDescriptor<Movement>()), 4)
        CloudBackup.removeDuplicates(b)
        XCTAssertEqual(try b.fetchCount(FetchDescriptor<Movement>()), 2)
        XCTAssertEqual(try b.fetchCount(FetchDescriptor<Goal>()), 1)
    }

    @MainActor
    func testRestoreLines() {
        XCTAssertEqual(RestoreView.lines(.init(movements: [], goals: [], fixed: [])), [])
        XCTAssertEqual(RestoreView.lines(.init(movements: [], goals: [], fixed: [], prefs: Data())), ["Tus ajustes"])
    }
}
