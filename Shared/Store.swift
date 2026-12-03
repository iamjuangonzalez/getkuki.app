import Foundation
import SwiftData
import WidgetKit

/// Datos compartidos entre la app, los widgets y Siri/Atajos (App Group).
enum Store {
    static let group = "group.co.kuki.app"
    static let defaults = UserDefaults(suiteName: group) ?? .standard

    static let container: ModelContainer = {
        let schema = Schema([Movement.self, Goal.self, FixedExpense.self])
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            let url = dir.appending(path: "kuki.store")
            migrateLegacyStore(to: url)
            if let c = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url)) {
                return c
            }
        }
        // Sin App Group (firma sin permiso): la app sigue funcionando, pero los widgets no ven los datos.
        return try! ModelContainer(for: schema)
    }()

    static var isPro: Bool { defaults.bool(forKey: "isPro") }

    // ponytail: JSON en UserDefaults del App Group; pasar a iCloud (NSUbiquitousKeyValueStore) en la Fase 4
    /// Medios de pago con tipo y últimos 4. La primera vez convierte la lista vieja de nombres.
    static var methods: [PaymentMethod] {
        get {
            if let data = defaults.data(forKey: "paymentMethodsV2"),
               let list = try? JSONDecoder().decode([PaymentMethod].self, from: data) { return list }
            return (defaults.stringArray(forKey: "paymentMethods") ?? []).map(PaymentMethod.init(legacyName:))
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "paymentMethodsV2") }
    }

    /// Nombres para mostrar ("Visa ••0292"); es lo que se guarda en cada movimiento.
    static var paymentMethods: [String] { methods.map(\.label) }

    /// Medio de pago mencionado en un texto (SMS del banco, Apple Pay): primero por los últimos 4 ("*0292"),
    /// luego por el nombre ("Nequi").
    static func paymentMethod(in text: String?) -> String {
        PaymentMethod.match(text, in: methods)?.label ?? ""
    }

    static func method(last4: String?) -> PaymentMethod? {
        guard let l = last4?.filter(\.isNumber).suffix(4), l.count == 4 else { return nil }
        return methods.first { $0.last4 == String(l) }
    }

    /// Guarda un movimiento desde fuera de la app (Siri, Apple Pay, SMS, widget).
    /// Devuelve false si parece duplicado: mismo monto en los últimos 2 minutos
    /// (pasa cuando llegan a la vez el aviso de Apple Pay y el SMS del banco).
    @discardableResult
    static func add(title: String, category: Category, amount: Int, source: String,
                    paymentMethod: String = "") throws -> String? {
        let ctx = ModelContext(container)
        let since = Date.now.addingTimeInterval(-120)
        let recent = try ctx.fetch(FetchDescriptor<Movement>(predicate: #Predicate { $0.date > since }))
        if source != "manual" && recent.contains(where: { $0.amount == amount }) { return nil }

        let m = Movement(title: title, category: category, amount: amount, source: source, paymentMethod: paymentMethod)
        m.chargedDebtID = PaymentMethod.debtFor(label: paymentMethod, amount: amount)
        ctx.insert(m)
        try ctx.save()
        didChange(recordedToday: true)
        return m.uid
    }

    /// Avisar a widgets y recordatorio que los datos cambiaron.
    static func didChange(recordedToday: Bool? = nil) {
        WidgetCenter.shared.reloadAllTimelines()
        Reminder.reschedule(recordedToday: recordedToday ?? hasEntryToday())
        let m = Stats.month(allMovements())
        Reminder.checkSpending(spent: m.spent, income: m.income)
        Reminder.scheduleCharges()
    }

    static func hasEntryToday() -> Bool {
        let start = Calendar.current.startOfDay(for: .now)
        let count = try? ModelContext(container).fetchCount(FetchDescriptor<Movement>(predicate: #Predicate { $0.date >= start }))
        return (count ?? 0) > 0
    }

    /// Resumen para los widgets.
    static func summary() -> (left: Int, streak: Int) {
        let all = allMovements()
        return (Stats.month(all).left, Stats.streak(all.map(\.date)))
    }

    /// Busca un movimiento por su uid en un contexto nuevo (para intents que corren fuera de la app).
    static func movement(_ uid: String, in ctx: ModelContext) -> Movement? {
        try? ctx.fetch(FetchDescriptor<Movement>(predicate: #Predicate { $0.uid == uid })).first
    }

    static func allMovements() -> [Movement] {
        (try? ModelContext(container).fetch(FetchDescriptor<Movement>())) ?? []
    }

    /// La v0.1 guardaba en el almacén por defecto y el presupuesto en UserDefaults estándar.
    /// Se copian una sola vez al App Group para no perder lo ya anotado.
    private static func migrateLegacyStore(to url: URL) {
        let fm = FileManager.default
        let old = URL.applicationSupportDirectory.appending(path: "default.store").path(percentEncoded: false)
        let new = url.path(percentEncoded: false)
        if fm.fileExists(atPath: old) && !fm.fileExists(atPath: new) {
            for suffix in ["", "-shm", "-wal"] {
                try? fm.copyItem(atPath: old + suffix, toPath: new + suffix)
            }
        }
        if defaults.object(forKey: "budget") == nil, let b = UserDefaults.standard.object(forKey: "budget") {
            defaults.set(b, forKey: "budget")
        }
    }
}
