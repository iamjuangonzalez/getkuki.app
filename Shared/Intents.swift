import AppIntents
import Foundation

extension Category: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Categoría"
    static let caseDisplayRepresentations: [Category: DisplayRepresentation] = [
        .food: "Comida", .transport: "Transporte", .home: "Hogar", .fun: "Ocio",
        .health: "Salud", .subscriptions: "Suscripciones", .other: "Otros", .income: "Ingreso",
    ]
}

// MARK: - Siri: "Oye Siri, anota un gasto en Kuki"

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Anotar gasto"
    static let description = IntentDescription("Anota un gasto en Kuki sin abrir la app.")

    @Parameter(title: "Monto", inclusiveRange: (1, 9_999_999_999), requestValueDialog: "¿Cuánto gastaste?")
    var amount: Int
    @Parameter(title: "Categoría") var category: Category?
    @Parameter(title: "Nota") var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Anotar \(\.$amount) en \(\.$category)") { \.$note }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = note?.trimmingCharacters(in: .whitespaces) ?? ""
        let cat = category ?? Categorizer.guess(text) ?? .other
        try Store.add(title: text.isEmpty ? cat.name : text, category: cat, amount: -amount, source: "siri")
        return .result(dialog: "Listo, anoté \(amount.money) en \(cat.name) 🐷")
    }
}

// MARK: - Atajos > Automatización > Transacción (Cartera)

struct ApplePayIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar pago de Apple Pay"
    static let description = IntentDescription(
        "Úsalo en una automatización de Atajos con el disparador «Transacción» de Cartera.")

    @Parameter(title: "Monto") var amount: Double
    @Parameter(title: "Comercio") var merchant: String
    @Parameter(title: "Tarjeta") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$amount) en \(\.$merchant)") { \.$card }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let value = Int(amount.rounded())
        guard value > 0 else { return .result(dialog: "Monto inválido, no anoté nada.") }
        let known = Store.paymentMethod(in: card)
        let saved = try Store.add(title: merchant, category: Categorizer.guess(merchant) ?? .other,
                                  amount: -value, source: "applepay",
                                  paymentMethod: known.isEmpty ? (card ?? "") : known)
        return .result(dialog: saved ? "🐷 \(merchant): \(value.money)" : "Ya estaba anotado 👍")
    }
}

// MARK: - Atajos > Automatización > Mensaje (SMS del banco)

struct BankSMSIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar SMS del banco"
    static let description = IntentDescription(
        "Lee un SMS o notificación del banco y anota el movimiento. Ignora publicidad y códigos.")

    @Parameter(title: "Mensaje") var message: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let r = SMSParser.parse(message) else {
            return .result(dialog: "No parece un movimiento, lo ignoré.")
        }
        let cat: Category = r.isIncome ? .income : (Categorizer.guess(r.title) ?? Categorizer.guess(message) ?? .other)
        let saved = try Store.add(title: r.title, category: cat,
                                  amount: r.isIncome ? r.amount : -r.amount, source: "sms",
                                  paymentMethod: Store.paymentMethod(in: message))
        return .result(dialog: saved ? "🐷 \(r.title): \(r.isIncome ? "+" : "-")\(r.amount.money)" : "Ya estaba anotado 👍")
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
