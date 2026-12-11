import Foundation
import SwiftData
import CryptoKit
import UIKit

/// Copia de los datos en getkuki.app para recuperarlos al entrar con la cuenta en otro equipo (aunque sea otro Apple ID).
/// El servidor la guarda comprimida y cifrada y no la lee. iCloud sigue sincronizando en vivo entre iPhones del mismo Apple ID.
/// Solo con cuenta: sin cuenta los datos viven en el iPhone y el iCloud.
// ponytail: copia completa cada vez y al recuperar se suman los que falten (por uid); los borrados en otro equipo
// no se propagan. Pasar a cambios por registro con updated_at cuando haya Android o finanzas compartidas.
enum CloudBackup {
    static let url = URL(string: "https://getkuki.app/api/backup")!
    static let atKey = "backupAt"            // fecha de la última copia confirmada (segundos Unix)
    static let hashKey = "backupHash"       // huella de lo último subido: si nada cambió no se sube
    static let erasedKey = "backupErased"   // borraste tus datos y la copia vacía aún no sube: no restaurar la vieja

    // MARK: Formato (JSON; fechas en segundos Unix para que lo pueda leer Android)

    struct Snapshot: Codable {
        var version = 1
        var movements: [M]
        var goals: [G]
        var fixed: [F]
        var prefs: Data?   // plist binario con los ajustes que siguen a la persona (CloudPrefs.keys)
    }

    struct M: Codable, Equatable {
        var uid, title, source, paymentMethod, customCategory, goalID, chargedDebtID, iconOverride: String
        var category: Category
        var amount, hexOverride: Int
        var date: Date
        var isTransfer: Bool
        var installments: Int? // opcional: los respaldos de antes no lo traen
        var owed, owedPaid: Int? // gasto dividido; nil = no se dividió

        init(_ m: Movement) {
            (uid, title, source, paymentMethod, customCategory) = (m.uid, m.title, m.source, m.paymentMethod, m.customCategory)
            (goalID, chargedDebtID, iconOverride, hexOverride) = (m.goalID, m.chargedDebtID, m.iconOverride, m.hexOverride)
            (category, amount, date, isTransfer) = (m.category, m.amount, m.date, m.isTransfer)
            installments = m.installments == 1 ? nil : m.installments
            (owed, owedPaid) = m.owed == 0 ? (nil, nil) : (m.owed, m.owedPaid)
        }

        func make() -> Movement {
            let m = Movement(title: title, category: category, amount: amount, date: date,
                             source: source, paymentMethod: paymentMethod, customCategory: customCategory)
            (m.uid, m.goalID, m.chargedDebtID, m.isTransfer, m.iconOverride, m.hexOverride) =
                (uid, goalID, chargedDebtID, isTransfer, iconOverride, hexOverride)
            m.installments = installments ?? 1
            (m.owed, m.owedPaid) = (owed ?? 0, owedPaid ?? 0)
            return m
        }
    }

    struct G: Codable, Equatable {
        var uid, name, emoji, icon, debtType: String
        var kind: Goal.Kind
        var hex, target, initial, monthlyPayment, paymentDay: Int
        var interestRate: Double
        var deadline, lastSkippedDue: Date?
        var createdAt: Date
        var cutoffDay, creditLimit, cardFee: Int? // opcionales: los respaldos de antes no los traen

        init(_ g: Goal) {
            (cutoffDay, creditLimit, cardFee) = (g.cutoffDay, g.creditLimit, g.cardFee)
            (uid, name, emoji, icon, debtType, kind) = (g.uid, g.name, g.emoji, g.icon, g.debtType, g.kind)
            (hex, target, initial, monthlyPayment, paymentDay) = (g.hex, g.target, g.initial, g.monthlyPayment, g.paymentDay)
            (interestRate, deadline, lastSkippedDue, createdAt) = (g.interestRate, g.deadline, g.lastSkippedDue, g.createdAt)
        }

        func make() -> Goal {
            let g = Goal(kind: kind, name: name, emoji: emoji, target: target, initial: initial,
                         monthlyPayment: monthlyPayment, interestRate: interestRate, deadline: deadline)
            (g.uid, g.icon, g.hex, g.createdAt, g.debtType, g.paymentDay, g.lastSkippedDue) =
                (uid, icon, hex, createdAt, debtType, paymentDay, lastSkippedDue)
            (g.cutoffDay, g.creditLimit, g.cardFee) = (cutoffDay ?? 0, creditLimit ?? 0, cardFee ?? 0)
            return g
        }
    }

    struct F: Codable, Equatable {
        var uid, name, icon, paymentMethod, cancelURL: String
        var kind: FixedExpense.Kind
        var cycle: FixedExpense.Cycle
        var amount, day, month, hex: Int
        var createdAt: Date
        var lastPaidDue: Date?

        init(_ f: FixedExpense) {
            (uid, name, icon, paymentMethod, cancelURL, kind, cycle) = (f.uid, f.name, f.icon, f.paymentMethod, f.cancelURL, f.kind, f.cycle)
            (amount, day, month, hex, createdAt, lastPaidDue) = (f.amount, f.day, f.month, f.hex, f.createdAt, f.lastPaidDue)
        }

        func make() -> FixedExpense {
            let f = FixedExpense(kind: kind, name: name, amount: amount, day: day, icon: icon, hex: hex, cancelURL: cancelURL)
            (f.uid, f.cycle, f.month, f.paymentMethod, f.createdAt, f.lastPaidDue) = (uid, cycle, month, paymentMethod, createdAt, lastPaidDue)
            return f
        }
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()

    static func snapshot(_ ctx: ModelContext, defaults: UserDefaults = Store.defaults) -> Snapshot {
        let prefs = CloudPrefs.keys.reduce(into: [String: Any]()) { d, k in d[k] = defaults.object(forKey: k) }
        return Snapshot(movements: ((try? ctx.fetch(FetchDescriptor<Movement>())) ?? []).map(M.init),
                        goals: ((try? ctx.fetch(FetchDescriptor<Goal>())) ?? []).map(G.init),
                        fixed: ((try? ctx.fetch(FetchDescriptor<FixedExpense>())) ?? []).map(F.init),
                        prefs: try? PropertyListSerialization.data(fromPropertyList: prefs, format: .binary, options: 0))
    }

    /// Suma lo de la copia que no esté en este equipo (por uid) y los ajustes que falten. Nunca borra ni pisa nada local.
    /// Devuelve cuántos datos agregó.
    @discardableResult
    static func merge(_ s: Snapshot, into ctx: ModelContext, defaults: UserDefaults = Store.defaults) -> Int {
        let have = Set(((try? ctx.fetch(FetchDescriptor<Movement>())) ?? []).map(\.uid))
            .union(((try? ctx.fetch(FetchDescriptor<Goal>())) ?? []).map(\.uid))
            .union(((try? ctx.fetch(FetchDescriptor<FixedExpense>())) ?? []).map(\.uid))
        var added = 0
        for m in s.movements where !have.contains(m.uid) { ctx.insert(m.make()); added += 1 }
        for g in s.goals where !have.contains(g.uid) { ctx.insert(g.make()); added += 1 }
        for f in s.fixed where !have.contains(f.uid) { ctx.insert(f.make()); added += 1 }
        if let data = s.prefs, let prefs = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            for (k, v) in prefs where CloudPrefs.keys.contains(k) && defaults.object(forKey: k) == nil { defaults.set(v, forKey: k) }
        }
        try? ctx.save()
        return added
    }

    /// Quita copias repetidas del mismo dato (mismo uid). Pasa si iCloud trae lo mismo que ya se recuperó de la copia.
    static func removeDuplicates(_ ctx: ModelContext) {
        func dedupe<T: PersistentModel>(_ items: [T], _ uid: (T) -> String) {
            var seen = Set<String>()
            for item in items where !seen.insert(uid(item)).inserted { ctx.delete(item) }
        }
        dedupe((try? ctx.fetch(FetchDescriptor<Movement>())) ?? [], \.uid)
        dedupe((try? ctx.fetch(FetchDescriptor<Goal>())) ?? [], \.uid)
        dedupe((try? ctx.fetch(FetchDescriptor<FixedExpense>())) ?? [], \.uid)
        if ctx.hasChanges { try? ctx.save() }
    }

    // MARK: Red

    /// Sube la copia si cambió desde la última vez. Al pasar a segundo plano pide unos segundos a iOS para terminar.
    @MainActor
    static func upload() async {
        guard let token = Auth.sessionToken else { return }
        let ctx = Store.container.mainContext
        guard let body = try? encoder.encode(snapshot(ctx)) else { return }
        let hash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        guard hash != Store.defaults.string(forKey: hashKey) else { return }

        let task = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(task) }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = body
        guard let (data, r) = try? await URLSession.shared.data(for: req), let status = (r as? HTTPURLResponse)?.statusCode else { return }
        if status == 403 { Auth.accountSuspended(); return }
        guard status == 200, let reply = try? JSONDecoder().decode([String: Int].self, from: data), let at = reply["updated_at"] else { return }
        Store.defaults.set(hash, forKey: hashKey)
        Store.defaults.set(Double(at), forKey: atKey)
        Store.defaults.removeObject(forKey: erasedKey)
    }

    /// Trae la copia y suma lo que falte. Se usa al iniciar sesión y al abrir la app con cuenta si este equipo está vacío.
    /// Devuelve la copia que trajo (nil si no hay o falló) para mostrar qué se recuperó.
    @MainActor @discardableResult
    static func restore() async -> Snapshot? {
        guard let token = Auth.sessionToken else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, r) = try? await URLSession.shared.data(for: req), let status = (r as? HTTPURLResponse)?.statusCode else { return nil }
        if status == 403 { Auth.accountSuspended(); return nil }
        guard status == 200, let s = try? decoder.decode(Snapshot.self, from: data) else { return nil }
        let ctx = Store.container.mainContext
        if merge(s, into: ctx) > 0 { Store.didChange() }
        (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Updated-At").flatMap(Double.init).map { Store.defaults.set($0, forKey: atKey) }
        return s
    }

    /// Al abrir con cuenta: recupera si este equipo está vacío, limpia repetidos y sube si algo cambió.
    @MainActor
    static func sync() async {
        guard Auth.sessionToken != nil else { return }
        let ctx = Store.container.mainContext
        let empty = ((try? ctx.fetchCount(FetchDescriptor<Movement>())) ?? 0) == 0
            && ((try? ctx.fetchCount(FetchDescriptor<Goal>())) ?? 0) == 0
            && ((try? ctx.fetchCount(FetchDescriptor<FixedExpense>())) ?? 0) == 0
        if empty, !Store.defaults.bool(forKey: erasedKey) { await restore() }
        removeDuplicates(ctx)
        await upload()
    }
}
