import XCTest
@testable import Kuki

/// Datos inventados: los extractos reales viven en docs/extractos/ y nunca entran al repo.
final class StatementTextTests: XCTestCase {
    func testDedupe() {
        XCTAssertEqual(StatementText.dedupe("Tarjeta: *1234 Tarjeta: *1234 Tarjeta: *1234"), "Tarjeta: *1234")
        XCTAssertEqual(StatementText.dedupe("$ 50.000,00 $ 50.000,00"), "$ 50.000,00")
        XCTAssertEqual(StatementText.dedupe("COMPRA EN TIENDA"), "COMPRA EN TIENDA")
    }

    func testRedact() {
        let text = """
        MARIA FERNANDA LOPEZ RUIZ
        CL 10 SUR # 20 - 30 APTO 401
        MEDELLIN ANTIOQUIA
        NÚMERO 1234567890
        Correo: maria.lopez@correo.com Cel 300 123 4567
        2/07 TRANSF A MARIA FERNANDA LO | -50,000.00 1,000,000.00
        2/07 COMPRA EN TIENDA MARIA | -20,000.00 980,000.00
        Cupo total: $ 2.000.000,00
        """
        let r = StatementText.redact(text, name: "María Fernanda López")
        XCTAssertFalse(r.localizedCaseInsensitiveContains("fernanda"))
        XCTAssertFalse(r.contains("1234567890"))
        XCTAssertFalse(r.contains("maria.lopez"))
        XCTAssertFalse(r.contains("300 123 4567"))
        XCTAssertTrue(r.contains("[DIRECCIÓN]"))
        XCTAssertTrue(r.contains("TRANSF A [NOMBRE]"))
        XCTAssertTrue(r.contains("COMPRA EN TIENDA MARIA"))        // una sola palabra del nombre no basta
        XCTAssertTrue(r.contains("Cupo total: $ 2.000.000,00"))   // los montos quedan intactos
        XCTAssertTrue(r.contains("-50,000.00 1,000,000.00"))
        // El segundo apellido no está en la cuenta: igual se borra si la línea es solo el nombre
        XCTAssertFalse(r.contains("RUIZ"))
    }
}
