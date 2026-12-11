import AppIntents
import SwiftData
import Foundation
import SwiftUI
import ActivityKit

extension Category: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Categoría"
    static let caseDisplayRepresentations: [Category: DisplayRepresentation] = [
        .food: "Comida", .transport: "Transporte", .home: "Hogar", .fun: "Ocio",
        .health: "Salud", .subscriptions: "Suscripciones", .other: "Otros", .income: "Ingreso", .goals: "Metas y deudas",
    ]
}

// MARK: - Siri: "Oye Siri, anota un gasto en Kuki"

struct AddExpenseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Kuki - Registrar gasto"
    static let description = IntentDescription("Anota un gasto en Kuki sin abrir la app, con los mismos datos que «Nuevo gasto».")

    @Parameter(title: "Monto", inclusiveRange: (1, 9_999_999_999), requestValueDialog: "¿Cuánto gastaste?")
    var amount: Int
    @Parameter(title: "¿En qué fue?") var note: String?
    @Parameter(title: "Categoría", optionsProvider: CategoryOptions()) var category: String?
    @Parameter(title: "Medio de pago", optionsProvider: MethodOptions()) var method: String?
    @Parameter(title: "Cuotas", description: "Solo para tarjetas de crédito. Vacío: Kuki te pregunta al ejecutar.", inclusiveRange: (1, 48))
    var installments: Int?
    @Parameter(title: "Fecha") var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar gasto de \(\.$amount)") { \.$note; \.$category; \.$method; \.$installments; \.$date }
    }

    // Sin diálogo ni tarjeta: el aviso es la Live Activity (así Atajos no muestra «Mostrar al ejecutar»).
    // Lo que el atajo no trae se pregunta al ejecutarlo; en una automatización (sin pantalla) se omite.
    func perform() async throws -> some IntentResult {
        var text = note?.trimmingCharacters(in: .whitespaces) ?? ""
        if note == nil, let asked = try? await $note.requestValue("¿En qué fue?") { text = asked.trimmingCharacters(in: .whitespaces) }

        var catName = category
        if catName == nil {
            var names = try await CategoryOptions().results()
            if let guess = Categorizer.guess(text)?.name, let i = names.firstIndex(of: guess) { names.insert(names.remove(at: i), at: 0) }
            catName = try? await $category.requestDisambiguation(among: names, dialog: "¿De qué categoría?")
        }
        let own = CustomCategory.all.first { $0.name == catName }
        let cat = Category.expenses.first { $0.name == catName } ?? (own == nil ? Categorizer.guess(text) : nil) ?? .other

        var methodName = method
        if methodName == nil, !Store.paymentMethods.isEmpty {
            methodName = try? await $method.requestDisambiguation(among: Store.paymentMethods, dialog: "¿Con qué pagaste?")
        }
        let pm = Store.paymentMethod(in: methodName)

        var cuotas = installments
        if cuotas == nil, PaymentMethod.isCredit(label: pm) {
            cuotas = try? await $installments.requestDisambiguation(among: PaymentMethod.installmentChoices, dialog: "¿A cuántas cuotas?")
        }

        _ = try await SavingActivity.run(amount: -amount, category: cat, method: pm) {
            try Store.add(title: text.isEmpty ? (own?.name ?? cat.name) : text, category: cat, amount: -amount, source: "siri",
                          paymentMethod: pm, customCategory: own?.id ?? "", date: date, installments: cuotas)
        }
        return .result()
    }
}

struct AddIncomeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Kuki - Registrar ingreso"
    static let description = IntentDescription("Anota un ingreso en Kuki sin abrir la app.")

    @Parameter(title: "Monto", inclusiveRange: (1, 9_999_999_999), requestValueDialog: "¿Cuánto te entró?")
    var amount: Int
    @Parameter(title: "¿De dónde vino?") var note: String?
    @Parameter(title: "Fecha") var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar ingreso de \(\.$amount)") { \.$note; \.$date }
    }

    func perform() async throws -> some IntentResult {
        var text = note?.trimmingCharacters(in: .whitespaces) ?? ""
        if note == nil, let asked = try? await $note.requestValue("¿De dónde vino?") { text = asked.trimmingCharacters(in: .whitespaces) }
        _ = try await SavingActivity.run(amount: amount, category: .income, method: "") {
            try Store.add(title: text.isEmpty ? Category.income.name : text, category: .income, amount: amount, source: "siri", date: date)
        }
        return .result()
    }
}

/// Las categorías de gasto que se ven en «Nuevo gasto» (las de Kuki no ocultas y las propias).
struct CategoryOptions: DynamicOptionsProvider {
    func results() async throws -> [String] {
        Category.expenses.filter { !CustomCategory.hidden.contains($0.rawValue) }.map(\.name) + CustomCategory.all.map(\.name)
    }
}

/// Los medios de pago de Kuki como lista para elegir en Atajos.
struct MethodOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { Store.paymentMethods }
}

// MARK: - Atajos > Automatización > Transacción (Cartera)

struct ApplePayIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Kuki - Registrar pago de Apple Pay"
    static let description = IntentDescription(
        "Úsalo en una automatización de Atajos con el disparador «Transacción» de Cartera.")

    @Parameter(title: "Monto") var amount: Double
    @Parameter(title: "Comercio") var merchant: String
    @Parameter(title: "Tarjeta") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$amount) en \(\.$merchant)") { \.$card }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let value = Int(money: amount), value > 0 else { return .result(dialog: "Monto inválido, no anoté nada.", view: SavedSnippet(uid: nil)) }
        // Algunas transacciones llegan sin comercio: que no quede un gasto sin nombre
        let merchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Pago con Apple Pay" : merchant
        let known = Store.paymentMethod(in: card)
        let learned = Store.lastCategory(for: merchant)
        let cat = learned?.0 ?? Categorizer.guess(merchant) ?? .other
        let pm = known.isEmpty ? (card ?? "") : known
        guard let uid = try await SavingActivity.run(amount: -value, category: cat, method: pm, {
            try Store.add(title: merchant, category: cat, amount: -value, source: "applepay",
                          paymentMethod: pm, customCategory: learned?.custom ?? "")
        }) else {
            return .result(dialog: "Ya estaba anotado 👍", view: SavedSnippet(uid: nil))
        }
        // Comercio nuevo que no reconoce: queda «Por revisar» para que la persona elija la categoría una vez
        if learned == nil && Categorizer.guess(merchant) == nil {
            Review.uids.insert(uid)
            return .result(dialog: "Kuki anotó \(merchant): \(value.money). Elige su categoría en Kuki.", view: SavedSnippet(uid: uid))
        }
        return .result(dialog: "Kuki anotó \(merchant): \(value.money)", view: SavedSnippet(uid: uid))
    }
}

// MARK: - Abrir "Agregar gasto" (Centro de Control, botón de Acción, widget)

struct OpenAddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Kuki - Abrir para anotar"
    static let description = IntentDescription("Abre Kuki directo en la pantalla para anotar.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        Store.defaults.set(true, forKey: "openAdd") // la app lo lee al activarse
        return .result()
    }
}

// MARK: - "Registrando…" en la isla dinámica y la pantalla de bloqueo

struct SavingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var done = false
        var duplicate = false
        var left: Int?
    }
    let amount: Int
    let category: String
    let icon: String
    let method: String
}

enum SavingActivity {
    /// Muestra la Live Activity mientras guarda; si iOS no la deja (apagadas en Ajustes), guarda igual.
    static func run(amount: Int, category: Category, method: String, _ save: () throws -> String?) async throws -> String? {
        let activity = try? Activity.request(
            attributes: SavingAttributes(amount: amount, category: category.name, icon: category.icon, method: method),
            content: .init(state: .init(), staleDate: nil))
        let uid: String?
        do { uid = try save() } catch {
            await activity?.end(nil, dismissalPolicy: .immediate)
            throw error
        }
        guard let activity else { return uid }
        // ponytail: guardar tarda milisegundos; la pausa deja ver el "Registrando…" antes del ✓
        try? await Task.sleep(for: .seconds(1))
        let done = ActivityContent(state: SavingAttributes.ContentState(done: true, duplicate: uid == nil, left: Store.summary().left), staleDate: nil)
        await activity.end(done, dismissalPolicy: .after(.now + 4))
        return uid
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

/// Tarjeta fija (iOS 17+). La versión con botones (deshacer / cambiar categoría) exige iOS 26
/// y otro tipo de resultado en cada acción; se quitó al bajar el mínimo a iOS 17.
// ponytail: si algún día el mínimo es iOS 26, volver a SnippetIntent (está en el historial de git, build 5)
struct SavedSnippet: View {
    let uid: String?

    var body: some View {
        if let uid, let m = Store.movement(uid, in: ModelContext(Store.container)) {
            let left = Store.summary().left
            HStack(spacing: 12) {
                Text(Pet.current.emoji)
                    .font(.system(size: 28))
                    .frame(width: 48, height: 48)
                    .background(K.mint, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(m.title) · \(Review.contains(m.uid) ? "Por revisar" : m.categoryName)").font(.kuki(15)).lineLimit(1)
                    Text(m.amount > 0 ? "+" + m.amount.money : m.amount.money).font(.kuki(22, .black))
                    Text(left >= 0 ? "Te quedan \(left.money) este mes" : "Te pasaste por \(abs(left).money)")
                        .font(.kuki(12, .semibold)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary) // ponytail: colores del sistema; K.ink no se leía sobre el fondo oscuro de Atajos
            .padding(16)
        }
    }
}
