import XCTest
@testable import Kuki

final class QuickParseTests: XCTestCase {
    func testSpoken() {
        var p = QuickParse.spoken("Anota 18 mil de almuerzo")
        XCTAssertEqual(p.amount, 18_000); XCTAssertEqual(p.title, "Almuerzo"); XCTAssertEqual(p.category, .food)

        p = QuickParse.spoken("gasté 25.000 en uber")
        XCTAssertEqual(p.amount, 25_000); XCTAssertEqual(p.title, "Uber"); XCTAssertEqual(p.category, .transport)

        XCTAssertEqual(QuickParse.spoken("18 mil 500 de mercado").amount, 18_500)
        XCTAssertEqual(QuickParse.spoken("30 lucas de cine").amount, 30_000)
        XCTAssertEqual(QuickParse.spoken("1,5 millones de arriendo").amount, 1_500_000)
        XCTAssertEqual(QuickParse.spoken("$45.900 droguería").category, .health)

        p = QuickParse.spoken("me pagaron 2 millones")
        XCTAssertEqual(p.amount, 2_000_000); XCTAssertTrue(p.isIncome); XCTAssertNil(p.category)

        // Sin número: queda el texto para que la persona ponga el monto
        p = QuickParse.spoken("almuerzo con amigos")
        XCTAssertEqual(p.amount, 0); XCTAssertEqual(p.title, "Almuerzo con amigos")
    }

    func testReceipt() {
        let lines = ["RESTAURANTE EL CORRAL", "NIT 900.123.456-7", "Fecha 01/12/2026 12:30",
                     "Hamburguesa 32.900", "Gaseosa 6.500", "SUBTOTAL 39.400", "IVA 8% 3.152", "TOTAL $ 42.552", "Efectivo 50.000"]
        let p = QuickParse.receipt(lines)
        XCTAssertEqual(p.amount, 42_552)
        XCTAssertEqual(p.title, "Restaurante El Corral")
        XCTAssertEqual(p.category, .food)

        // Total en la línea siguiente y con centavos
        XCTAssertEqual(QuickParse.receipt(["Tienda D1", "TOTAL A PAGAR", "18,900.00"]).amount, 18_900)
        // Sin la palabra total: el valor más alto que no sea NIT ni teléfono
        XCTAssertEqual(QuickParse.receipt(["Panadería", "Tel 3001234567", "Pan 4.500", "Café 3.000"]).amount, 4_500)
    }
}
