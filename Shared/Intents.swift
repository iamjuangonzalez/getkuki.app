import AppIntents
import SwiftData
import Foundation
import SwiftUI

extension Category: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Categoría"
    static let caseDisplayRepresentations: [Category: DisplayRepresentation] = [
        .food: "Comida", .transport: "Transporte", .home: "Hogar", .fun: "Ocio",
        .health: "Salud", .subscriptions: "Suscripciones", .other: "Otros", .income: "Ingreso", .goals: "Metas y deudas",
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

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetIntent {
        let text = note?.trimmingCharacters(in: .whitespaces) ?? ""
        let cat = category ?? Categorizer.guess(text) ?? .other
        let uid = try Store.add(title: text.isEmpty ? cat.name : text, category: cat, amount: -amount, source: "siri")
        return .result(dialog: "Listo, anoté \(amount.money) en \(cat.name)", snippetIntent: SavedCard(uid: uid ?? ""))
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

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetIntent {
        let value = Int(amount.rounded())
        guard value > 0 else { return .result(dialog: "Monto inválido, no anoté nada.", snippetIntent: EmptySnippetIntent()) }
        let known = Store.paymentMethod(in: card)
        let cat = Categorizer.guess(merchant) ?? .other
        guard let uid = try Store.add(title: merchant, category: cat, amount: -value, source: "applepay",
                                      paymentMethod: known.isEmpty ? (card ?? "") : known) else {
            return .result(dialog: "Ya estaba anotado 👍", snippetIntent: EmptySnippetIntent())
        }
        return .result(dialog: "Kuki anotó \(merchant): \(value.money)", snippetIntent: SavedCard(uid: uid))
    }
}

// MARK: - Atajos > Automatización > Mensaje (SMS del banco)

struct BankSMSIntent: AppIntent {
    static let title: LocalizedStringResource = "Kuki: registrar SMS del banco"
    static let description = IntentDescription(
        "Lee un SMS o notificación del banco y anota el movimiento. Ignora publicidad y códigos.")

    @Parameter(title: "Mensaje") var message: String

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetIntent {
        guard let r = SMSParser.parse(message) else {
            return .result(dialog: "No parece un movimiento, lo ignoré.", snippetIntent: EmptySnippetIntent())
        }
        let cat: Category = r.isIncome ? .income : (Categorizer.guess(r.title) ?? Categorizer.guess(message) ?? .other)
        guard let uid = try Store.add(title: r.title, category: cat,
                                      amount: r.isIncome ? r.amount : -r.amount, source: "sms",
                                      paymentMethod: Store.paymentMethod(in: message)) else {
            return .result(dialog: "Ya estaba anotado 👍", snippetIntent: EmptySnippetIntent())
        }
        return .result(dialog: "Kuki anotó \(r.title): \(r.isIncome ? "+" : "-")\(r.amount.money)", snippetIntent: SavedCard(uid: uid))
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

// MARK: - Tarjeta interactiva que muestran Siri y Atajos al anotar (iOS 26)

/// La tarjeta se vuelve a pedir cada vez que se toca un botón, así refleja el cambio.
struct SavedCard: SnippetIntent {
    static let title: LocalizedStringResource = "Movimiento anotado"
    static let isDiscoverable = false

    @Parameter(title: "Movimiento") var uid: String

    init() {}
    init(uid: String) { self.uid = uid }

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let ctx = ModelContext(Store.container)
        guard let m = Store.movement(uid, in: ctx) else { return .result(view: DeletedCard()) }
        return .result(view: SavedCardView(uid: uid, title: m.title, categoryName: m.categoryName,
                                           category: m.category, amount: m.amount, left: Store.summary().left))
    }
}

struct SavedCardView: View {
    let uid: String
    let title: String
    let categoryName: String
    let category: Category
    let amount: Int
    let left: Int
    private let quick: [Category] = [.food, .transport, .home, .fun, .other]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(Pet.current.emoji)
                    .font(.system(size: 28))
                    .frame(width: 48, height: 48)
                    .background(K.mint, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(title) · \(categoryName)").font(.kuki(15)).lineLimit(1)
                    Text(amount > 0 ? "+" + amount.money : amount.money).font(.kuki(22, .black))
                    Text(left >= 0 ? "Te quedan \(left.money) este mes" : "Te pasaste por \(abs(left).money)")
                        .font(.kuki(12, .semibold)).opacity(0.75)
                }
                Spacer(minLength: 0)
                Button(intent: UndoMovementIntent(uid: uid)) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(K.inkDeep)
                        .frame(width: 40, height: 40)
                        .background(K.yellow, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Deshacer")
            }
            if amount < 0 {
                HStack(spacing: 6) {
                    ForEach(quick, id: \.self) { c in
                        Button(intent: ChangeCategoryIntent(uid: uid, category: c)) {
                            Image(systemName: c.icon)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(K.inkDeep)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(c.color.opacity(c == category ? 1 : 0.45), in: .capsule)
                                .overlay(Capsule().stroke(K.inkDeep, lineWidth: c == category ? 2 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cambiar a \(c.name)")
                    }
                }
            }
        }
        .foregroundStyle(K.ink)
        .padding(16)
    }
}

struct DeletedCard: View {
    var body: some View {
        HStack(spacing: 12) {
            Text(Pet.current.emoji).font(.system(size: 26))
            Text("Listo, lo borré").font(.kuki(16))
            Spacer()
        }
        .foregroundStyle(K.ink)
        .padding(16)
    }
}

struct UndoMovementIntent: AppIntent {
    static let title: LocalizedStringResource = "Deshacer movimiento"
    static let isDiscoverable = false
    @Parameter(title: "Movimiento") var uid: String
    init() {}
    init(uid: String) { self.uid = uid }

    func perform() async throws -> some IntentResult {
        let ctx = ModelContext(Store.container)
        if let m = Store.movement(uid, in: ctx) {
            ctx.delete(m)
            try ctx.save()
            Store.didChange()
        }
        return .result()
    }
}

struct ChangeCategoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Cambiar categoría"
    static let isDiscoverable = false
    @Parameter(title: "Movimiento") var uid: String
    @Parameter(title: "Categoría") var category: Category
    init() {}
    init(uid: String, category: Category) {
        self.uid = uid
        self.category = category
    }

    func perform() async throws -> some IntentResult {
        let ctx = ModelContext(Store.container)
        if let m = Store.movement(uid, in: ctx) {
            if m.title == m.categoryName { m.title = category.name } // título automático: que siga a la categoría
            m.category = category
            m.customCategory = ""
            try ctx.save()
            Store.didChange()
        }
        return .result()
    }
}
