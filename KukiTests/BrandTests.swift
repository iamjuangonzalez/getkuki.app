import XCTest
@testable import Kuki

final class BrandTests: XCTestCase {
    func testBrandFromTitle() {
        XCTAssertEqual(FixedTemplate.brand(for: "NETFLIX.COM")?.name, "Netflix")
        XCTAssertEqual(FixedTemplate.brand(for: "Spotify P2F3")?.name, "Spotify")
        XCTAssertEqual(FixedTemplate.brand(for: "OPENAI *CHATGPT SUBSCR")?.name, "ChatGPT")
        XCTAssertEqual(FixedTemplate.brand(for: "Claude.ai subscription")?.name, "Claude Pro")
        XCTAssertNil(FixedTemplate.brand(for: "Almuerzo"))
        XCTAssertNil(FixedTemplate.brand(for: "Arriendo"))   // sin logo: se queda con su ícono
        XCTAssertNil(FixedTemplate.brand(for: "Uber"))       // "Uber One" no se confunde con un viaje
    }

    func testDisplayIcon() {
        let sub = Movement(title: "NETFLIX.COM", category: .subscriptions, amount: -26_900)
        XCTAssertEqual(sub.displayIcon, "brand-netflix")
        let own = Movement(title: "Gimnasio", category: .home, amount: -89_000)
        own.iconOverride = "dumbbell.fill"
        XCTAssertEqual(own.displayIcon, "dumbbell.fill")
        let plain = Movement(title: "Mercado", category: .food, amount: -50_000)
        XCTAssertEqual(plain.displayIcon, Category.food.icon)
    }
}
