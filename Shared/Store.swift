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
            // Solo la app sincroniza con iCloud; los widgets leen el mismo archivo sin sincronizar.
            let isApp = !Bundle.main.bundlePath.hasSuffix(".appex")
            if isApp, let c = try? ModelContainer(for: schema, configurations:
                ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .private("iCloud.co.kuki.app"))) {
                return c
            }
            // Sin iCloud (firma sin el permiso): funciona igual, solo en este iPhone.
            if let c = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)) {
                return c
            }
        }
        // Sin App Group (firma sin permiso): la app sigue funcionando, pero los widgets no ven los datos.
        if let c = try? ModelContainer(for: schema) { return c }
        // ponytail: última salida para no cerrar la app; los datos de esta sesión no se guardan
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }()

    static var isPro: Bool { defaults.bool(forKey: "isPro") }

    // ponytail: JSON en UserDefaults del App Group; pasar a iCloud (NSUbiquitousKeyValueStore) en la Fase 4
    /// Medios de pago con tipo y últimos 4. La primera vez convierte la lista vieja de nombres.
    static var methods: [PaymentMethod] {
        get {
            if let data = defaults.data(forKey: "paymentMethodsV2"),
               let list = try? JSONDecoder().decode([PaymentMethod].self, from: data) { return list.filter { $0.kind != .cash } }
            // ponytail: Efectivo ya no existe (el saldo vive en la cuenta principal); los viejos se esconden, sus movimientos quedan
            return (defaults.stringArray(forKey: "paymentMethods") ?? []).map(PaymentMethod.init(legacyName:)).filter { $0.kind != .cash }
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "paymentMethodsV2") }
    }

    /// Nombres para mostrar ("Visa ••0292"); es lo que se guarda en cada movimiento.
    static var paymentMethods: [String] { methods.map(\.label) }

    /// Medio de pago mencionado en un texto (Apple Pay): primero por los últimos 4 ("*0292"),
    /// luego por el nombre ("Nequi").
    static func paymentMethod(in text: String?) -> String {
        PaymentMethod.match(text, in: methods)?.label ?? ""
    }

    static func method(last4: String?) -> PaymentMethod? {
        guard let l = last4?.filter(\.isNumber).suffix(4), l.count == 4 else { return nil }
        return methods.first { $0.last4 == String(l) }
    }

    /// Categoría del último movimiento con ese comercio: si lo corregiste una vez, los siguientes entran igual.
    static func lastCategory(for title: String) -> (Category, custom: String)? {
        var d = FetchDescriptor<Movement>(predicate: #Predicate { $0.title == title }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 1
        return (try? ModelContext(container).fetch(d))?.first.map { ($0.category, $0.customCategory) }
    }

    /// Guarda un movimiento desde fuera de la app (Siri, Apple Pay, widget).
    /// Devuelve false si parece duplicado: mismo monto en los últimos 2 minutos
    /// (p. ej. si la automatización de Apple Pay corre dos veces por el mismo pago).
    @discardableResult
    static func add(title: String, category: Category, amount: Int, source: String,
                    paymentMethod: String = "", customCategory: String = "",
                    date: Date? = nil, installments: Int? = nil) throws -> String? {
        let ctx = ModelContext(container)
        let since = Date.now.addingTimeInterval(-120)
        let recent = try ctx.fetch(FetchDescriptor<Movement>(predicate: #Predicate { $0.date > since }))
        if source != "manual" && recent.contains(where: { $0.amount == amount }) { return nil }

        let m = Movement(title: title, category: category, amount: amount, date: date ?? .now, source: source,
                         paymentMethod: paymentMethod, customCategory: customCategory)
        m.chargedDebtID = PaymentMethod.debtFor(label: paymentMethod, amount: amount)
        // Sin cuotas (Apple Pay no las dice): 0 = por confirmar (Inicio pregunta; mientras tanto cuenta como 1)
        if PaymentMethod.isCredit(label: paymentMethod) { m.installments = installments ?? (m.chargedDebtID.isEmpty ? 1 : 0) }
        ctx.insert(m)
        try ctx.save()
        didChange(recordedToday: Calendar.current.isDateInToday(m.date))
        return m.uid
    }

    /// Avisar a widgets y recordatorio que los datos cambiaron.
    static func didChange(recordedToday: Bool? = nil) {
        let logged = recordedToday ?? hasEntryToday()
        if logged { setNoSpend(false) }      // si anotaste algo hoy, ya no fue un día sin gastos
        WidgetCenter.shared.reloadAllTimelines()
        Reminder.reschedule(recordedToday: logged || isNoSpend(), streak: Stats.streak(streakDates(allMovements())))
        let all = allMovements()
        let m = Stats.month(all)
        Reminder.checkSpending(spent: m.spent, income: m.income)
        Reminder.checkLimits(CategoryLimit.usage(all.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .month) }))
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
        return (Stats.month(all).left, Stats.streak(streakDates(all)))
    }

    // MARK: Días sin gastos ("Hoy no gasté"): cuentan para la racha sin anotar nada

    static let noSpendKey = "noSpendDays"
    /// Días marcados como "yyyy-MM-dd" separados por coma (texto plano para usarlo con @AppStorage).
    static func noSpendDays(_ raw: String? = nil) -> [Date] {
        (raw ?? defaults.string(forKey: noSpendKey) ?? "").split(separator: ",").compactMap { key in
            let p = key.split(separator: "-").compactMap { Int($0) }
            return p.count == 3 ? Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
        }
    }
    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func isNoSpend(_ day: Date = .now) -> Bool {
        (defaults.string(forKey: noSpendKey) ?? "").split(separator: ",").contains { $0 == dayKey(day) }
    }
    static func setNoSpend(_ on: Bool, day: Date = .now) {
        var keys = (defaults.string(forKey: noSpendKey) ?? "").split(separator: ",").map(String.init).filter { $0 != dayKey(day) }
        if on { keys.append(dayKey(day)) }
        defaults.set(keys.joined(separator: ","), forKey: noSpendKey)
    }
    /// Días que cuentan para la racha: los que tienen movimientos y los marcados sin gastos.
    static func streakDates(_ movements: [Movement], raw: String? = nil) -> [Date] {
        movements.map(\.date) + noSpendDays(raw)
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
