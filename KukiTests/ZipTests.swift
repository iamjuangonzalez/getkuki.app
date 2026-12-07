import XCTest
@testable import Kuki

/// El .xlsx de Exportar es un zip hecho a mano: si el CRC o la estructura fallan, Excel no lo abre.
final class ZipTests: XCTestCase {
    func testCRC32() {
        XCTAssertEqual(Zip.crc32(Data("123456789".utf8)), 0xCBF4_3926)   // valor de referencia del estándar
        XCTAssertEqual(Zip.crc32(Data()), 0)
    }

    func testStoredLayout() {
        let z = Zip.stored([("a.txt", Data("hola".utf8))])
        XCTAssertEqual(Array(z.prefix(4)), [0x50, 0x4B, 0x03, 0x04])          // cabecera local
        XCTAssertEqual(Array(z.suffix(22).prefix(4)), [0x50, 0x4B, 0x05, 0x06]) // fin del directorio
        XCTAssertEqual(z.count, 30 + 5 + 4 + 46 + 5 + 22)
    }
}
