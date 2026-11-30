import XCTest
@testable import Kuki

final class SMSParserTests: XCTestCase {
    func testPurchase() {
        let r = SMSParser.parse("Bancolombia: Compraste $45.000,00 en RAPPI*COLOMBIA con tu T.Deb *1234, el 29/11/2026 a las 20:15.")
        XCTAssertEqual(r, .init(amount: 45_000, isIncome: false, title: "Rappi"))
        XCTAssertEqual(Categorizer.guess(r?.title), .food)
    }

    func testFormats() {
        XCTAssertEqual(SMSParser.parse("Pagaste $1.250.000 a ARRIENDOS SAS")?.amount, 1_250_000)
        XCTAssertEqual(SMSParser.parse("Compra por $45,000.00 en UBER TRIP")?.amount, 45_000)
        XCTAssertEqual(SMSParser.parse("Nequi: Enviaste $20.000 a JUAN PEREZ")?.title, "Transferencia enviada")
    }

    func testIncome() {
        let r = SMSParser.parse("Nequi: Recibiste $150.000 de MARIA LOPEZ")
        XCTAssertEqual(r?.isIncome, true)
        XCTAssertEqual(r?.amount, 150_000)
    }

    func testIgnoresNoise() {
        XCTAssertNil(SMSParser.parse("Tu código de verificación es 482913"))
        XCTAssertNil(SMSParser.parse("Aprovecha y gana hasta $500.000 en tu app https://banco.co"))
        XCTAssertNil(SMSParser.parse("Hola, ¿cómo vas?"))
    }
}
