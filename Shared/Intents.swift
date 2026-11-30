import AppIntents
import Foundation
import SwiftUI

extension Category: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Categoría"
    static let caseDisplayRepresentations: [Category: DisplayRepresentation] = [
        .food: "Comida", .transport: "Transporte", .home: "Hogar", .fun: "Ocio",
        .health: "Salud", .subscriptions: "Suscripciones", .other: "Otros", .income: "Ingreso",
    ]
}

// MARK: - Siri: "Oye Siri, anota un gasto en Kuki"

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Anotar gasto en Kuki"
    static let description = IntentDescription("Anota un gasto en Kuki sin abrir la app.")

    @Parameter(title: "Monto", inclusiveRange: (1, 9_999_999_999), requestValueDialog: "¿Cuánto gastaste?")
    var amount: Int
    @Parameter(title: "Categoría") var category: Category?
    @Parameter(title: "Nota") var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Anotar \(\.$amount) en \(\.$category)") { \.$note }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let text = note?.trimmingCharacters(in: .whitespaces) ?? ""
        let cat = category ?? Categorizer.guess(text) ?? .other
        let title = text.isEmpty ? cat.name : text
        try Store.add(title: title, category: cat, amount: -amount, source: "siri")
        return .result(dialog: "Listo, anoté \(amount.money) en \(cat.name)",
                       view: SavedSnippet(title: title, category: cat, amount: -amount))
    }
}

// MARK: - Atajos > Automatización > Transacción (Cartera)

struct ApplePayIntent: AppIntent {
    static let title: LocalizedStringResource = "Kuki: registrar pago de Apple Pay"
    static let description = IntentDescription(
        "Úsalo en una automatización de Atajos con el disparador «Transacción» de Cartera.")

    @Parameter(title: "Monto") var amount: Double
    @Parameter(title: "Comercio") var merchant: String
    @Parameter(title: "Tarjeta") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$amount) en \(\.$merchant)") { \.$card }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let value = Int(amount.rounded())
        guard value > 0 else { return .result(dialog: "Monto inválido, no anoté nada.", view: EmptyView()) }
        let known = Store.paymentMethod(in: card)
        let cat = Categorizer.guess(merchant) ?? .other
        let saved = try Store.add(title: merchant, category: cat, amount: -value, source: "applepay",
                                  paymentMethod: known.isEmpty ? (card ?? "") : known)
        return .result(dialog: saved ? "Kuki anotó \(merchant): \(value.money)" : "Ya estaba anotado 👍",
                       view: SavedSnippet(title: merchant, category: cat, amount: -value, duplicate: !saved))
    }
}

// MARK: - Atajos > Automatización > Mensaje (SMS del banco)

struct BankSMSIntent: AppIntent {
    static let title: LocalizedStringResource = "Kuki: registrar SMS del banco"
    static let description = IntentDescription(
        "Lee un SMS o notificación del banco y anota el movimiento. Ignora publicidad y códigos.")

    @Parameter(title: "Mensaje") var message: String

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let r = SMSParser.parse(message) else {
            return .result(dialog: "No parece un movimiento, lo ignoré.", view: EmptyView())
        }
        let cat: Category = r.isIncome ? .income : (Categorizer.guess(r.title) ?? Categorizer.guess(message) ?? .other)
        let saved = try Store.add(title: r.title, category: cat,
                                  amount: r.isIncome ? r.amount : -r.amount, source: "sms",
                                  paymentMethod: Store.paymentMethod(in: message))
        return .result(dialog: saved ? "Kuki anotó \(r.title): \(r.isIncome ? "+" : "-")\(r.amount.money)" : "Ya estaba anotado 👍",
                       view: SavedSnippet(title: r.title, category: cat, amount: r.isIncome ? r.amount : -r.amount, duplicate: !saved))
    }
}

// MARK: - Abrir "Agregar gasto" (Centro de Control, botón de Acción, widget)

struct OpenAddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Agregar gasto en Kuki"
    static let description = IntentDescription("Abre Kuki directo en la pantalla para anotar.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        Store.defaults.set(true, forKey: "openAdd") // la app lo lee al activarse
        return .result()
    }
}

// MARK: - Botones de gasto rápido del widget

struct QuickAddIntent: AppIntent {
    static let title: LocalizedStringResource = "Gasto rápido"
    static let isDiscoverable = false

    @Parameter(title: "Monto") var amount: Int
    @Parameter(title: "Categoría") var category: Category
    @Parameter(title: "Nombre") var name: String

    init() {}
    init(amount: Int, category: Category, name: String) {
        self.amount = amount
        self.category = category
        self.name = name
    }

    func perform() async throws -> some IntentResult {
        try Store.add(title: name, category: category, amount: -amount, source: "widget")
        return .result()
    }
}

/// ponytail: montos fijos; hacerlos configurables en Ajustes cuando se pidan
enum QuickAdd {
    static let items: [(emoji: String, name: String, amount: Int, category: Category)] = [
        ("☕", "Café", 6_000, .food),
        ("🚕", "Transporte", 12_000, .transport),
        ("🍔", "Almuerzo", 20_000, .food),
    ]
}

// MARK: - Tarjeta que muestran Siri y Atajos al anotar

struct SavedSnippet: View {
    let title: String
    let category: Category
    let amount: Int
    var duplicate = false

    var body: some View {
        let left = Store.summary().left
        HStack(spacing: 14) {
            Text(Pet.current.emoji)
                .font(.system(size: 30))
                .frame(width: 52, height: 52)
                .background(K.mint, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: category.icon).font(.system(size: 12, weight: .bold))
                    Text(duplicate ? "Ya estaba anotado" : title).font(.kuki(16)).lineLimit(1)
                }
                Text(amount > 0 ? "+" + amount.money : amount.money).font(.kuki(22, .black))
                Text(left >= 0 ? "Te quedan \(left.money) este mes" : "Te pasaste por \(abs(left).money)")
                    .font(.kuki(13, .semibold))
                    .opacity(0.75)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(K.ink)
        .padding(16)
    }
}
