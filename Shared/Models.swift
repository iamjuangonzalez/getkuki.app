import SwiftUI
import SwiftData

enum Category: String, Codable, CaseIterable, Sendable {
    case food, transport, home, fun, health, subscriptions, other, income, goals

    static let expenses: [Category] = [.food, .transport, .home, .fun, .health, .subscriptions, .other]

    var name: String {
        switch self {
        case .food: "Comida"
        case .transport: "Transporte"
        case .home: "Hogar"
        case .fun: "Ocio"
        case .health: "Salud"
        case .subscriptions: "Suscripciones"
        case .other: "Otros"
        case .income: "Ingreso"
        case .goals: "Metas y deudas"
        }
    }
    var icon: String {
        switch self {
        case .food: "fork.knife"
        case .transport: "car.fill"
        case .home: "house.fill"
        case .fun: "gamecontroller.fill"
        case .health: "cross.case.fill"
        case .subscriptions: "play.rectangle.fill"
        case .other: "square.grid.2x2.fill"
        case .income: "arrow.down.circle.fill"
        case .goals: "target"
        }
    }
    var color: Color {
        switch self {
        case .food: K.yellow
        case .transport: Color(hex: 0x9CC3FF)
        case .home: Color(hex: 0xC9B6FF)
        case .fun: Color(hex: 0xFFC2DD)
        case .health: Color(hex: 0xB5EAD7)
        case .subscriptions: Color(hex: 0xFFB8A3)
        case .other: Color(hex: 0xE8DFD2)
        case .income: K.mintSoft
        case .goals: Color(hex: 0xB5EAD7)
        }
    }
}

extension Int {
    /// Monto en pesos desde un Double que llega de afuera (Atajos, dictado). nil si no es un número razonable:
    /// convertir un Double enorme o infinito a Int cierra la app.
    init?(money d: Double) {
        guard d.isFinite, abs(d) < 1e12 else { return nil }
        self = Int(d.rounded())
    }
}

// Todos los campos tienen valor por defecto y no hay @Attribute(.unique): así lo exige CloudKit
// para sincronizar con iCloud más adelante sin migrar datos.
@Model
final class Movement {
    var title: String = ""
    var category: Category = Category.other
    var amount: Int = 0 // negativo = gasto, positivo = ingreso
    var date: Date = Date.now
    var source: String = "manual" // manual | siri | applepay | widget (sms: movimientos viejos, ya no se crean)
    var paymentMethod: String = "" // "Nequi", "Efectivo"... vacío si no se sabe
    var customCategory: String = "" // id de una categoría creada por la persona; vacío = usar `category`
    var uid: String = UUID().uuidString // identificador estable (lo usan los botones de la tarjeta de Atajos)
    var goalID: String = "" // si es un abono, la meta a la que pertenece
    /// Compra con tarjeta de crédito: uid de la deuda de esa tarjeta (la compra la sube).
    var chargedDebtID: String = ""
    var installments: Int = 1   // cuotas de una compra con tarjeta de crédito
    /// Pago a una tarjeta de crédito: no es gasto nuevo (la compra ya contó), así no se resta dos veces.
    var isTransfer: Bool = false
    var iconOverride: String = "" // ícono propio (ej. el del gasto fijo que lo creó); vacío = el de la categoría
    var hexOverride: Int = 0      // color propio; 0 = el de la categoría
    /// Gasto dividido: lo que otros te deben de este gasto, y cuánto ya te devolvieron.
    var owed: Int = 0
    var owedPaid: Int = 0

    init(title: String, category: Category, amount: Int, date: Date = .now,
         source: String = "manual", paymentMethod: String = "", customCategory: String = "") {
        self.title = title
        self.category = category
        self.amount = amount
        self.date = date
        self.source = source
        self.paymentMethod = paymentMethod
        self.customCategory = customCategory
    }

    /// Lo que este gasto pesa en tu mes: sin lo que te deben y sin pagos de tarjeta.
    var spent: Int { amount < 0 && !isTransfer ? -amount - owed : 0 }
    /// Ingreso de verdad: sin lo que te devuelven de un gasto dividido.
    var earned: Int { amount > 0 && !isTransfer ? amount : 0 }
    var owedLeft: Int { max(owed - owedPaid, 0) }

    private var custom: CustomCategory? { customCategory.isEmpty ? nil : CustomCategory.find(customCategory) }
    var categoryName: String { custom?.name ?? category.name }
    var categoryIcon: String { custom?.symbol ?? category.icon }
    var categoryColor: Color { custom?.color ?? category.color }
    /// Clave estable de la categoría (rawValue o id de la propia), la que usan los topes.
    var categoryKey: String { custom == nil ? category.rawValue : customCategory }

    var sourceLabel: String? {
        switch source {
        case "siri": "Siri"
        case "applepay": "Apple Pay"
        case "sms": "SMS"
        case "widget": "Widget"
        case "kuki": "Kuki"
        case "fixed": "Gasto fijo"
        case "statement": "Extracto"
        default: nil
        }
    }
}

/// Adivina la categoría por palabras clave del comercio o la nota.
enum Categorizer {
    // ponytail: búsqueda por subcadena con palabras largas; pasar a IA en el iPhone (Fase 3) cuando falle seguido
    static let rules: [(Category, [String])] = [
        (.food, ["rappi", "restaurante", "almuerzo", "desayuno", "cena", "café", "cafe", "tinto", "domicilio",
                 "ifood", "mcdonald", "burger", "pizza", "panader", "juan valdez", "oxxo", "exito", "éxito",
                 "carulla", "jumbo", "olimpica", "mercado", "comida", "frisby", "crepes", "d1 ", "tiendas ara",
                 "makro", "pricesmart", "starbucks", "kfc", "subway", "el corral", "dunkin"]),
        (.transport, ["uber", "didi", "cabify", "taxi", "indriver", "gasolina", "terpel", "primax", "peaje",
                      "transmilenio", "parqueadero", "parking"]),
        (.subscriptions, ["netflix", "spotify", "disney", "hbo", "prime video", "apple.com", "icloud",
                          "youtube", "chatgpt", "openai"]),
        (.health, ["farmacia", "droguer", "cruz verde", "medic", "clinica", "clínica", "odonto", "gimnasio", "smartfit"]),
        (.home, ["arriendo", "epm", "codensa", "enel", "vanti", "claro", "movistar", "tigo", "internet",
                 "acueducto", "administracion", "administración"]),
        (.fun, ["cine", "cinemark", "procinal", "steam", "playstation", "xbox", "concierto", "tuboleta", "discoteca"]),
    ]

    static func guess(_ text: String?) -> Category? {
        guard let t = text?.lowercased(), !t.isEmpty else { return nil }
        return rules.first { _, words in words.contains { t.contains($0) } }?.0
    }
}

/// Pagos que Kuki anotó solo sin saber la categoría (Apple Pay a un comercio nuevo): se marcan «Por revisar»
/// hasta que la persona abre el movimiento. Al corregir la categoría, el próximo pago a ese comercio ya entra bien.
enum Review {
    static let key = "reviewUIDs"
    static var uids: Set<String> {
        get { Set(Store.defaults.stringArray(forKey: key) ?? []) }
        set { Store.defaults.set(Array(newValue), forKey: key) }
    }
    static func contains(_ uid: String) -> Bool { uids.contains(uid) }
}

/// Cálculos de la gamificación. Funciones puras para poder probarlas (ver KukiTests).
enum Stats {
    static let levels = ["Ahorrador novato", "Domador de gastos", "Guardián del bolsillo",
                         "Maestro de la plata", "Leyenda Kuki"]
    static let perLevel = 10 // registros para subir de nivel

    /// Días seguidos con al menos un registro. Si hoy aún no registras, la racha de ayer sigue viva.
    static func streak(_ dates: [Date], today: Date = .now, cal: Calendar = .current) -> Int {
        let days = Set(dates.map { cal.startOfDay(for: $0) })
        var day = cal.startOfDay(for: today)
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while days.contains(day) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    static func level(records: Int) -> (number: Int, name: String, next: String?, progress: Double, missing: Int) {
        let i = min(records / perLevel, levels.count - 1)
        guard i < levels.count - 1 else { return (i + 1, levels[i], nil, 1, 0) }
        let done = records % perLevel
        return (i + 1, levels[i], levels[i + 1], Double(done) / Double(perLevel), perLevel - done)
    }

    /// Cuánto queda en el mes: lo que entró este mes menos lo que se gastó. Sin presupuesto fijo:
    /// los ingresos pueden variar, así que cuenta lo que de verdad llegó.
    static func month(_ movements: [Movement], now: Date = .now) -> (left: Int, spent: Int, income: Int) {
        let month = movements.filter { Calendar.current.isDate($0.date, equalTo: now, toGranularity: .month) }
        let spent = month.reduce(0) { $0 + $1.spent }
        let income = month.reduce(0) { $0 + $1.earned }
        return (income - spent, spent, income)
    }

    /// Lo que hay hoy en la cuenta principal: el saldo que dio + lo que entró y salió desde ese día. nil = no lo dio.
    /// Con cuenta principal: entran todos los ingresos y salen solo los gastos con ella (o sin medio, como los abonos).
    /// Sin cuenta principal: salen todos los gastos menos las compras con tarjeta de crédito.
    static func cash(_ movements: [Movement], main: String? = PaymentMethod.main?.label, defaults: UserDefaults = Store.defaults) -> Int? {
        guard defaults.object(forKey: "startBalance") != nil else { return nil }
        let since = Date(timeIntervalSince1970: defaults.double(forKey: "startBalanceAt"))
        let credit = Set(Store.methods.filter { $0.kind == .credit }.map(\.label))
        return movements.filter { m in
            guard m.date >= since else { return false }
            if m.amount > 0 { return true }
            if let main { return m.paymentMethod == main || (m.paymentMethod.isEmpty && m.chargedDebtID.isEmpty) }
            return m.chargedDebtID.isEmpty && !credit.contains(m.paymentMethod)
        }
        .reduce(defaults.integer(forKey: "startBalance")) { $0 + $1.amount }
    }

    /// Días que quedan en el mes, contando hoy.
    static func daysLeftInMonth(today: Date = .now, cal: Calendar = .current) -> Int {
        cal.range(of: .day, in: .month, for: today)!.count - cal.component(.day, from: today) + 1
    }
}

/// Categoría creada por la persona (emoji + nombre). Se guarda en el App Group para que la vean Siri y los widgets.
// ponytail: JSON en UserDefaults; pasar a SwiftData/iCloud junto con el resto en la Fase 4
struct CustomCategory: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name: String
    var emoji: String? = nil   // categorías creadas antes de los íconos SF
    var icon: String? = nil    // SF Symbol
    var hex: UInt? = nil       // color de fondo

    var symbol: String { icon ?? "tag.fill" }
    var color: Color { hex.map { Color(hex: $0) } ?? K.mintSoft }

    static let symbols = [
        "bag.fill", "cart.fill", "tshirt.fill", "sparkles", "cup.and.saucer.fill", "wineglass.fill", "takeoutbag.and.cup.and.straw.fill", "birthday.cake.fill",
        "carrot.fill", "fish.fill", "pawprint.fill", "cat.fill", "dog.fill", "stroller.fill", "teddybear.fill", "gift.fill",
        "party.popper.fill", "film.fill", "tv.fill", "headphones", "music.note", "camera.fill", "theatermasks.fill", "ticket.fill",
        "dumbbell.fill", "figure.run", "soccerball", "basketball.fill", "airplane", "beach.umbrella.fill", "tent.fill", "globe.americas.fill",
        "bicycle", "bus.fill", "tram.fill", "fuelpump.fill", "bed.double.fill", "sofa.fill", "washer.fill", "leaf.fill",
        "bolt.fill", "flame.fill", "wifi", "iphone", "laptopcomputer", "wrench.and.screwdriver.fill", "paintbrush.fill", "book.fill",
        "graduationcap.fill", "briefcase.fill", "pills.fill", "stethoscope", "heart.fill", "creditcard.fill", "banknote.fill", "building.columns.fill",
    ]
    static let palette: [UInt] = [0xFFD43B, 0xFFB8A3, 0xFFC2DD, 0xC9B6FF, 0x9CC3FF, 0x8BE5B6, 0xB5EAD7, 0xE8DFD2]

    static var all: [CustomCategory] {
        get { (try? JSONDecoder().decode([CustomCategory].self, from: Store.defaults.data(forKey: "customCategories") ?? Data())) ?? [] }
        set { Store.defaults.set(try? JSONEncoder().encode(newValue), forKey: "customCategories") }
    }
    static func find(_ id: String) -> CustomCategory? { all.first { $0.id == id } }

    /// Categorías de fábrica que la persona escondió del selector.
    static var hidden: Set<String> {
        get { Set(Store.defaults.stringArray(forKey: "hiddenCategories") ?? []) }
        set { Store.defaults.set(Array(newValue), forKey: "hiddenCategories") }
    }
}

/// Tope mensual por categoría (opcional). No es un presupuesto general: solo dice cuánto quieres gastar como máximo en algo.
enum CategoryLimit {
    static let key = "categoryLimits"
    /// clave de categoría → tope en pesos (sin entrada = sin tope)
    static var all: [String: Int] {
        get { Store.defaults.dictionary(forKey: key) as? [String: Int] ?? [:] }
        set { Store.defaults.set(newValue.filter { $0.value > 0 }, forKey: key) }
    }

    struct Usage: Identifiable { let key, name, icon: String; let color: Color; let spent, limit: Int; var id: String { key } }

    /// Cómo va cada categoría con tope en estos movimientos (los del mes), la más apretada primero.
    static func usage(_ month: [Movement], limits: [String: Int] = all) -> [Usage] {
        let customs = CustomCategory.all
        return limits.compactMap { key, limit -> Usage? in
            let spent = month.filter { $0.categoryKey == key }.reduce(0) { $0 + $1.spent }
            if let c = Category(rawValue: key) { return Usage(key: key, name: c.name, icon: c.icon, color: c.color, spent: spent, limit: limit) }
            guard let c = customs.first(where: { $0.id == key }) else { return nil } // categoría borrada
            return Usage(key: key, name: c.name, icon: c.symbol, color: c.color, spent: spent, limit: limit)
        }
        .sorted { Double($0.spent) / Double($0.limit) > Double($1.spent) / Double($1.limit) }
    }
}

import StoreKit

/// Suscripción Kuki PRO (StoreKit 2).
enum Pro {
    static let products = ["co.kuki.pro.yearly", "co.kuki.pro.monthly"]
    static let freeDailyMessages = 15
    static let freeGoals = 2
    /// Metas que cuentan para el plan gratis: las deudas de las tarjetas (se crean solas desde Medios de pago) no gastan cupo.
    static func counted(_ goals: [Goal]) -> Int {
        let cards = Set(Store.methods.map(\.debtID))
        return goals.filter { !cards.contains($0.uid) }.count
    }

    /// Compra vigente firmada por Apple, para que el servidor la verifique.
    static func signedTransaction() async -> String? {
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, isActive(t) { return result.jwsRepresentation }
        }
        // Respaldo: justo después de comprar, currentEntitlements puede tardar en actualizarse
        for id in products {
            if let result = await Transaction.latest(for: id), case .verified(let t) = result, isActive(t) {
                return result.jwsRepresentation
            }
        }
        // Último recurso: el estado según Apple. Si dice suscrito manda Apple, aunque la fecha de la última
        // transacción ya pasó (la renovación se procesa tarde, sobre todo en TestFlight y sandbox).
        if let product = try? await Product.products(for: products).first,
           let statuses = try? await product.subscription?.status {
            for s in statuses where [.subscribed, .inGracePeriod, .inBillingRetryPeriod].contains(s.state) {
                if case .verified(let t) = s.transaction, products.contains(t.productID), t.revocationDate == nil { return s.transaction.jwsRepresentation }
            }
        }
        return nil
    }

    static func isActive(_ t: StoreKit.Transaction) -> Bool {
        products.contains(t.productID) && t.revocationDate == nil && (t.expirationDate ?? .distantFuture) > .now
    }

    /// Llamar con la compra que Apple acaba de confirmar: activa PRO sin esperar a que se actualicen las listas.
    /// Devuelve si quedó PRO: Apple puede devolver una compra vieja ya vencida («Ya estás suscrito» en pruebas).
    @discardableResult
    static func didPurchase(_ result: VerificationResult<StoreKit.Transaction>) async -> Bool {
        guard case .verified(let t) = result else { return false }
        await t.finish()
        if isActive(t), Store.defaults.string(forKey: overrideKey) != "free" { set(true); return true }
        try? await AppStore.sync()
        await refresh()
        return Store.defaults.bool(forKey: "isPro")
    }

    /// Plan puesto a mano desde el administrador: "pro", "free" o nil (= lo que diga App Store). Lo trae el ping.
    static let overrideKey = "planOverride"

    /// Actualiza isPro en el App Group (lo leen la app, el chat y los widgets).
    static func refresh() async {
        let override = Store.defaults.string(forKey: overrideKey)
        let bought = override == nil ? await signedTransaction() != nil : false
        set(override == "pro" || bought)
    }

    /// Si el plan cambió, el próximo ping (al volver a la app) sale ya, sin esperar el minuto: así el admin lo ve.
    private static func set(_ pro: Bool) {
        if pro != Store.defaults.bool(forKey: "isPro") { Store.defaults.removeObject(forKey: "lastPing") }
        Store.defaults.set(pro, forKey: "isPro")
    }

    /// Escucha renovaciones, cancelaciones y compras hechas fuera de la app mientras está abierta.
    static func listen() async {
        for await result in Transaction.updates {
            if case .verified(let t) = result { await t.finish() }
            await refresh()
        }
    }
}

// MARK: - Metas

/// Meta de ahorro (viaje, emergencia…) o deuda (tarjeta, préstamo…).
/// Lo abonado se calcula sumando los movimientos con su `goalID`: borrar un abono la actualiza sola.
@Model
final class Goal {
    enum Kind: String, Codable { case saving, debt }

    var uid: String = UUID().uuidString
    var kind: Kind = Kind.saving
    var name: String = ""
    var emoji: String = "🎯"   // metas creadas antes de los íconos SF
    var icon: String = ""       // SF Symbol; vacío = se deduce del emoji
    var hex: Int = 0            // color de fondo; 0 = el de su tipo
    /// Ahorro: monto objetivo. Deuda: saldo pendiente al crearla.
    var target: Int = 0
    /// Ahorro: lo que ya tenías. Deuda: lo que ya pagaste antes de crearla (normalmente 0).
    var initial: Int = 0
    /// Deuda: cuota mensual (0 si no aplica).
    var monthlyPayment: Int = 0
    /// Deuda: tasa efectiva anual en % (0 si no se sabe).
    var interestRate: Double = 0
    /// Ahorro: fecha en la que quieres lograrlo (opcional).
    var deadline: Date?
    var createdAt: Date = Date.now
    /// Deuda: tipo (`DebtType.rawValue`); vacío en las creadas antes de M-2.
    var debtType: String = ""
    /// Deuda: día del mes en que se paga la cuota (0 = no se sabe).
    var paymentDay: Int = 0
    /// Deuda: cuota por la que la persona dijo "todavía no" (para no volver a preguntar).
    var lastSkippedDue: Date?
    /// Tarjeta de crédito: día de corte (0 = no se sabe), cupo total y cuota de manejo mensual.
    var cutoffDay: Int = 0
    var creditLimit: Int = 0
    var cardFee: Int = 0

    init(kind: Kind, name: String, emoji: String, target: Int, initial: Int = 0,
         monthlyPayment: Int = 0, interestRate: Double = 0, deadline: Date? = nil) {
        self.kind = kind
        self.name = name
        self.emoji = emoji
        self.target = target
        self.initial = initial
        self.monthlyPayment = monthlyPayment
        self.interestRate = interestRate
        self.deadline = deadline
    }

    var symbol: String { icon.isEmpty ? (Self.fromEmoji[emoji] ?? "target") : icon }
    var color: Color { hex != 0 ? Color(hex: UInt(hex)) : (kind == .debt ? Color(hex: 0xFFB8A3) : K.mintSoft) }

    private static let fromEmoji = ["✈️": "airplane", "🛟": "lifepreserver.fill", "💻": "laptopcomputer", "🏠": "house.fill",
        "🚗": "car.fill", "🎓": "graduationcap.fill", "💍": "heart.fill", "🎁": "gift.fill", "🏍️": "motorcycle", "📱": "iphone",
        "💳": "creditcard.fill", "🏦": "building.columns.fill", "🧾": "doc.text.fill", "🩺": "cross.case.fill", "🐾": "pawprint.fill"]

    static let symbols = [
        "target", "star.fill", "trophy.fill", "flag.checkered", "chart.line.uptrend.xyaxis", "banknote.fill", "dollarsign.circle.fill", "building.columns.fill",
        "lifepreserver.fill", "shield.fill", "creditcard.fill", "percent", "doc.text.fill", "calendar", "person.2.fill", "hand.raised.fill",
        "airplane", "beach.umbrella.fill", "suitcase.fill", "globe.americas.fill", "tent.fill", "mountain.2.fill", "ferry.fill", "map.fill",
        "house.fill", "key.fill", "building.2.fill", "sofa.fill", "bed.double.fill", "wrench.and.screwdriver.fill", "leaf.fill", "pawprint.fill",
        "car.fill", "bicycle", "scooter", "motorcycle", "laptopcomputer", "iphone", "gamecontroller.fill", "camera.fill",
        "graduationcap.fill", "book.fill", "briefcase.fill", "heart.fill", "gift.fill", "birthday.cake.fill", "party.popper.fill", "stroller.fill",
        "figure.2.and.child.holdinghands", "cross.case.fill", "dumbbell.fill", "tshirt.fill", "bag.fill", "tv.fill", "headphones", "music.note",
    ]

    /// Lo abonado menos lo que se ha cargado (compras con la tarjeta enlazada). Lo que falta = target − progress.
    func progress(_ movements: [Movement]) -> Int {
        initial + movements.filter { $0.goalID == uid }.reduce(0) { $0 - $1.amount }
            - movements.filter { $0.chargedDebtID == uid }.reduce(0) { $0 - $1.amount }
    }

    /// "Actualizar saldo": lo que dice el banco que debes. Mueve el total para que lo que falta (target − progress) sea ese saldo;
    /// no crea movimientos, así no cambia el gasto del mes.
    func setBalance(_ balance: Int, _ movements: [Movement]) {
        target = max(1, max(0, balance) + progress(movements))   // ponytail: con saldo 0 puede quedar faltando 1 peso si las compras superan lo pagado
    }

    /// Compras anotadas con esta tarjeta que ningún abono ha cubierto: pagarlas no es gasto nuevo (ya contaron al comprar).
    func unpaidCharges(_ movements: [Movement]) -> Int {
        let charged = movements.filter { $0.chargedDebtID == uid }.reduce(0) { $0 - $1.amount }
        let repaid = movements.filter { $0.goalID == uid && $0.isTransfer }.reduce(0) { $0 - $1.amount }
        return max(0, charged - repaid)
    }

    /// Lo abonado (para mostrar "Pagado"), sin contar las compras nuevas.
    func paid(_ movements: [Movement]) -> Int {
        initial + movements.filter { $0.goalID == uid }.reduce(0) { $0 - $1.amount }
    }

    enum DebtType: String, CaseIterable, Identifiable {
        case card, consumer, freeInvestment, vehicle, mortgage, digital, person
        var id: String { rawValue }
        var name: String {
            switch self {
            case .card: "Tarjeta de crédito"
            case .consumer: "Crédito de consumo"
            case .freeInvestment: "Libre inversión"
            case .vehicle: "Vehículo"
            case .mortgage: "Vivienda"
            case .digital: "Crédito digital"
            case .person: "Préstamo de alguien"
            }
        }
        var icon: String {
            switch self {
            case .card: "creditcard.fill"
            case .consumer: "bag.fill"
            case .freeInvestment: "building.columns.fill"
            case .vehicle: "car.fill"
            case .mortgage: "house.fill"
            case .digital: "iphone"
            case .person: "person.2.fill"
            }
        }
        var hex: Int {
            switch self {
            case .card: 0xFFB8A3
            case .consumer: 0xFFC2DD
            case .freeInvestment: 0xFFD43B
            case .vehicle: 0x9CC3FF
            case .mortgage: 0xC9B6FF
            case .digital: 0xB5EAD7
            case .person: 0xE8DFD2
            }
        }
    }
    var type: DebtType? { DebtType(rawValue: debtType) }

    /// Próxima fecha de pago de la cuota (hoy incluido), o nil si no tiene día.
    func nextPayment(after now: Date = .now, cal: Calendar = .current) -> Date? {
        guard kind == .debt, paymentDay > 0 else { return nil }
        return FixedExpense.nextDue(cycle: .monthly, day: paymentDay, month: 1, after: now, cal: cal)
    }

    /// Cuota mensual de una compra a `n` cuotas con la tasa de esta tarjeta. A 1 cuota no hay intereses.
    func installment(of amount: Int, in n: Int) -> Int {
        n <= 1 ? amount : DebtEngine.payment(principal: amount, ea: (0...100).contains(interestRate) ? interestRate : 0, months: n)
    }

    /// Mes en que se paga la primera cuota de una compra. Con corte: la compra entra al primer corte desde ese día y se paga
    /// en la siguiente fecha de pago (el mismo mes si el pago cae después del corte). Sin corte: el mes siguiente.
    func firstDueMonth(of purchase: Date, cal: Calendar = .current) -> Date {
        let month = cal.dateInterval(of: .month, for: purchase)!.start
        guard cutoffDay > 0 else { return cal.date(byAdding: .month, value: 1, to: month)! }
        let statement = cal.component(.day, from: purchase) > cutoffDay ? 1 : 0
        let due = paymentDay > cutoffDay || paymentDay == 0 ? 0 : 1
        return cal.date(byAdding: .month, value: statement + due, to: month)!
    }

    /// Lo que toca pagar en el mes de `due`: la cuota escrita (la del saldo que ya traías) más lo que toca de cada compra
    /// a cuotas con esta tarjeta. Sin día de pago, el mes actual.
    func payment(_ movements: [Movement], due: Date? = nil, cal: Calendar = .current) -> Int {
        let month = cal.dateInterval(of: .month, for: due ?? nextPayment(cal: cal) ?? .now)!.start
        return movements.filter { $0.chargedDebtID == uid }.reduce(monthlyPayment) { sum, m in
            let k = cal.dateComponents([.month], from: firstDueMonth(of: m.date, cal: cal), to: month).month ?? -1
            return (0..<max(1, m.installments)).contains(k) ? sum + installment(of: -m.amount, in: m.installments) : sum
        }
    }

    /// Fecha límite para pagar una compra hecha ese día (su primera cuota), o nil sin día de pago.
    func dueDate(forPurchase d: Date, cal: Calendar = .current) -> Date? {
        guard paymentDay > 0 else { return nil }
        let month = firstDueMonth(of: d, cal: cal)
        let day = min(paymentDay, cal.range(of: .day, in: .month, for: month)!.count)
        return cal.date(byAdding: .day, value: day - 1, to: month)
    }

    /// Fecha del próximo corte (hoy incluido), o nil sin día de corte.
    func nextCutoff(after now: Date = .now, cal: Calendar = .current) -> Date? {
        guard cutoffDay > 0 else { return nil }
        return FixedExpense.nextDue(cycle: .monthly, day: cutoffDay, month: 1, after: now, cal: cal)
    }

    /// ¿Ya abonó a esta cuota? Cuenta cualquier abono desde 25 días antes hasta 5 días después (pagos atrasados).
    // ponytail: no distingue una cuota de un abono extra; basta para no avisar ni proyectar dos veces
    func isPaid(due: Date, _ movements: [Movement], cal: Calendar = .current) -> Bool {
        let from = cal.date(byAdding: .day, value: -25, to: cal.startOfDay(for: due))!
        let to = cal.date(byAdding: .day, value: 6, to: cal.startOfDay(for: due))!
        return movements.contains { $0.goalID == uid && $0.amount < 0 && $0.date >= from && $0.date < to }
    }

    /// Cuota de este mes que aún no se ha pagado (para la proyección). 0 si no aplica.
    func pendingPayment(_ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Int {
        let remaining = target - progress(movements)
        guard remaining > 0, let due = nextPayment(after: now, cal: cal),
              cal.isDate(due, equalTo: now, toGranularity: .month), !isPaid(due: due, movements, cal: cal) else { return 0 }
        return min(payment(movements, due: due, cal: cal), remaining)
    }

    /// Cuota de hoy o de los últimos 5 días sin abono: el Home pregunta "¿Ya pagaste la cuota?".
    func unpaidRecentDue(_ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Date? {
        guard kind == .debt, paymentDay > 0, target > progress(movements) else { return nil }
        let today = cal.startOfDay(for: now)
        let due = FixedExpense.nextDue(cycle: .monthly, day: paymentDay, month: 1, after: cal.date(byAdding: .day, value: -5, to: today)!, cal: cal)
        guard due <= today, payment(movements, due: due, cal: cal) > 0, !isPaid(due: due, movements, cal: cal),
              lastSkippedDue.map({ cal.isDate($0, inSameDayAs: due) }) != true else { return nil }
        return due
    }

    static func stillToPay(_ goals: [Goal], _ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Int {
        goals.reduce(0) { $0 + $1.pendingPayment(movements, now: now, cal: cal) }
    }
}

// MARK: - Gastos fijos

/// Algo que se cobra cada mes o cada año: suscripciones (Netflix, Claude…) o servicios del hogar (arriendo, luz…).
@Model
final class FixedExpense {
    enum Kind: String, Codable, CaseIterable { case subscription, home }
    enum Cycle: String, Codable { case monthly, yearly }

    var uid: String = UUID().uuidString
    var kind: Kind = Kind.home
    var name: String = ""
    var amount: Int = 0
    var cycle: Cycle = Cycle.monthly
    var day: Int = 1          // día del mes en que se cobra
    var month: Int = 1        // solo anual: mes del cobro
    var icon: String = "repeat"
    var hex: Int = 0xE8DFD2
    var paymentMethod: String = ""
    var cancelURL: String = ""
    var createdAt: Date = Date.now
    /// Último cobro que la persona ya resolvió (lo anotó o dijo que no se cobró), para no volver a preguntar.
    var lastPaidDue: Date?

    init(kind: Kind, name: String, amount: Int, day: Int, icon: String, hex: Int, cancelURL: String = "") {
        self.kind = kind
        self.name = name
        self.amount = amount
        self.day = day
        self.icon = icon
        self.hex = hex
        self.cancelURL = cancelURL
    }

    var color: Color { Color(hex: UInt(hex)) }
    var category: Category { kind == .subscription ? .subscriptions : .home }
    /// Lo que pesa en un mes (los anuales se reparten en 12).
    var perMonth: Int { cycle == .monthly ? amount : amount / 12 }
    func nextDue(after now: Date = .now, cal: Calendar = .current) -> Date {
        Self.nextDue(cycle: cycle, day: day, month: month, after: now, cal: cal)
    }

    /// Cobro más reciente que ya llegó (hoy incluido).
    func lastDue(onOrBefore now: Date = .now, cal: Calendar = .current) -> Date {
        let today = cal.startOfDay(for: now)
        let back = cal.date(byAdding: .day, value: -1, to: cal.date(byAdding: cycle == .monthly ? .month : .year, value: -1, to: today)!)!
        var d = nextDue(after: back, cal: cal)
        while true {
            let n = nextDue(after: cal.date(byAdding: .day, value: 1, to: d)!, cal: cal)
            if n > today { return d }
            d = n
        }
    }

    /// Cobro de los últimos 5 días que aún no está anotado ni resuelto.
    func pendingDue(_ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Date? {
        let due = lastDue(onOrBefore: now, cal: cal)
        guard (cal.dateComponents([.day], from: due, to: cal.startOfDay(for: now)).day ?? 99) <= 5,
              lastPaidDue.map({ cal.isDate($0, inSameDayAs: due) }) != true else { return nil }
        return isLogged(due, movements, cal: cal) ? nil : due
    }

    /// ¿Ya hay un gasto con este nombre desde 7 días antes del cobro? (pagó antes, llegó por SMS o Apple Pay)
    func isLogged(_ due: Date, _ movements: [Movement], cal: Calendar = .current) -> Bool {
        let name = self.name.lowercased()
        let from = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: due))!
        return movements.contains { m in
            let t = m.title.lowercased()
            return m.amount < 0 && m.date >= from && !t.isEmpty && (t.contains(name) || name.contains(t))
        }
    }

    /// Lo que falta por cobrar este mes: cobros que vienen y cobros recientes sin anotar.
    static func stillToPay(_ items: [FixedExpense], _ movements: [Movement], now: Date = .now, cal: Calendar = .current) -> Int {
        let today = cal.startOfDay(for: now)
        return items.reduce(0) { sum, f in
            let next = f.nextDue(after: now, cal: cal)
            let coming = next > today && cal.isDate(next, equalTo: now, toGranularity: .month) && !f.isLogged(next, movements, cal: cal)
            let pending = f.pendingDue(movements, now: now, cal: cal).map { cal.isDate($0, equalTo: now, toGranularity: .month) } ?? false
            return sum + (coming || pending ? f.amount : 0)
        }
    }

    /// Próxima fecha de cobro desde hoy (hoy incluido). Si el día no existe en el mes (31 en febrero), usa el último.
    static func nextDue(cycle: Cycle, day: Int, month: Int, after now: Date, cal: Calendar = .current) -> Date {
        let today = cal.startOfDay(for: now)
        func date(year: Int, month: Int) -> Date {
            let first = cal.date(from: DateComponents(year: year, month: month, day: 1))!
            let last = cal.range(of: .day, in: .month, for: first)!.count
            return cal.date(from: DateComponents(year: year, month: month, day: min(max(day, 1), last)))!
        }
        let y = cal.component(.year, from: today), m = cal.component(.month, from: today)
        switch cycle {
        case .monthly:
            let this = date(year: y, month: m)
            return this >= today ? this : date(year: m == 12 ? y + 1 : y, month: m == 12 ? 1 : m + 1)
        case .yearly:
            let this = date(year: y, month: month)
            return this >= today ? this : date(year: y + 1, month: month)
        }
    }
}

// MARK: - Medios de pago

/// Efectivo, tarjeta débito, tarjeta de crédito o billetera (Nequi, Daviplata). Las tarjetas guardan sus últimos 4
/// para reconocerlas en Apple Pay y extractos; una tarjeta de crédito puede enlazarse con su deuda en Metas.
struct PaymentMethod: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case cash, debit, credit, wallet
        var name: String {
            switch self {
            case .cash: "Efectivo"
            case .debit: "Débito"
            case .credit: "Crédito"
            case .wallet: "Billetera"
            }
        }
        var icon: String {
            switch self {
            case .cash: "banknote.fill"
            case .debit: "creditcard.fill"
            case .credit: "creditcard.and.123"
            case .wallet: "iphone"
            }
        }
        var hex: UInt {
            switch self {
            case .cash: 0x8BE5B6
            case .debit: 0x9CC3FF
            case .credit: 0xFFB8A3
            case .wallet: 0xC9B6FF
            }
        }
        var usesCard: Bool { self == .debit || self == .credit }
        /// Lo que se puede crear. `cash` queda solo para leer listas viejas.
        static let choices: [Kind] = [.debit, .credit, .wallet]
    }

    var id = UUID().uuidString
    var name: String
    var kind: Kind
    var last4: String = ""
    /// Tarjeta de crédito: uid de su deuda en Metas (vacío = sin enlazar).
    var debtID: String = ""

    var label: String { last4.isEmpty ? name : "\(name) ••\(last4)" }
    var color: Color { Color(hex: kind.hex) }

    init(name: String, kind: Kind, last4: String = "", debtID: String = "") {
        self.name = name; self.kind = kind; self.last4 = last4; self.debtID = debtID
    }

    /// Lista vieja (solo nombres): adivina el tipo por el nombre.
    init(legacyName name: String) {
        let n = name.lowercased()
        let kind: Kind = n.contains("efectivo") ? .cash
            : ["nequi", "daviplata", "movii", "dale", "rappipay"].contains(where: n.contains) ? .wallet
            : ["crédito", "credito", "visa", "master", "amex", "american"].contains(where: n.contains) ? .credit
            : .debit
        self.init(name: name, kind: kind)
    }

    /// Tarjeta de crédito (enlazada o no a su deuda): la compra puede ir a cuotas.
    static func isCredit(label: String) -> Bool {
        !label.isEmpty && Store.methods.first(where: { $0.label == label })?.kind == .credit
    }

    static let installmentChoices = [1, 2, 3, 6, 12, 24, 36]

    /// La cuenta donde vive el saldo: los ingresos entran aquí y solo sus gastos lo bajan. Nunca una tarjeta de crédito.
    static let mainKey = "mainMethod"
    static var main: PaymentMethod? {
        let id = Store.defaults.string(forKey: mainKey) ?? ""
        return id.isEmpty ? nil : Store.methods.first { $0.id == id && $0.kind != .credit }
    }

    /// Deuda a la que suma un gasto pagado con este medio (solo tarjetas de crédito enlazadas, solo gastos).
    static func debtFor(label: String, amount: Int) -> String {
        guard amount < 0, !label.isEmpty,
              let m = Store.methods.first(where: { $0.label == label }), m.kind == .credit else { return "" }
        return m.debtID
    }

    /// El medio que menciona un texto: por los últimos 4 sueltos ("*0292", "terminada en 0292"), si no por el nombre.
    static func match(_ text: String?, in methods: [PaymentMethod]) -> PaymentMethod? {
        guard let t = text?.lowercased(), !t.isEmpty else { return nil }
        if let byCard = methods.first(where: { m in
            m.last4.count == 4 && t.range(of: "(?<![\\d.,])\(m.last4)(?![\\d.,])", options: .regularExpression) != nil
        }) { return byCard }
        return methods.first { t.contains($0.name.lowercased()) }
    }
}
