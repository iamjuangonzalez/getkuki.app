import XCTest
@testable import Kuki

/// Entradas raras que antes cerraban la app.
final class CrashGuardTests: XCTestCase {
    func testHugeAmounts() {
        XCTAssertNil(Int(money: .infinity))
        XCTAssertNil(Int(money: .nan))
        XCTAssertNil(Int(money: 1e20))
        XCTAssertEqual(Int(money: 18_500.4), 18_500)
        XCTAssertEqual(QuickParse.spoken("99999999999999999999 millones de algo").amount, 0)
        XCTAssertEqual(QuickParse.spoken("999999999999999999999999 de algo").amount, 0)
    }

    func testDuplicateDebtIds() {
        let d = DebtEngine.Debt(id: "tarjeta", balance: 3_000_000, ea: 32, minimumPayment: 150_000)
        XCTAssertEqual(DebtEngine.plan([d, d], extra: 0, strategy: .avalanche)?.order, ["tarjeta"])
    }
}
