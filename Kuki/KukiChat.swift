import Foundation
import SwiftData

/// Chat con Kuki: habla con getkuki.app/api/chat (que reenvía a OpenAI) y ejecuta las herramientas en el iPhone.
@MainActor @Observable
final class KukiChat {
    struct Item: Identifiable {
        enum Kind { case user, kuki, action, error, limit }
        let id = UUID()
        let kind: Kind
        var text: String
    }

    private(set) var items: [Item] = []

    init() {
        #if DEBUG
        if Demo.on { items = Demo.chat; remaining = 12 }
        #endif
    }
    private(set) var busy = false
    /// Mensajes que quedan hoy en el plan gratis; nil si es PRO o aún no se sabe.
    private(set) var remaining: Int?
    /// Historial en el formato de la API. ponytail: solo en memoria; guardar si la gente pide retomar chats
    private var history: [APIMessage] = []

    private static let url = URL(string: "https://getkuki.app/api/chat")!
    static let appKey = Bundle.main.object(forInfoDictionaryKey: "KukiAppKey") as? String ?? ""

    func clear() {
        items = []
        history = []
    }

    func send(_ text: String, context: ModelContext) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }

        items.append(Item(kind: .user, text: text))
        history.append(APIMessage(role: "user", content: text))
        // Mantener el historial corto (el servidor acepta hasta 40) y que empiece en un mensaje del usuario:
        // OpenAI rechaza respuestas de herramientas sin la llamada que las pidió.
        if history.count > 30 { history.removeFirst(history.count - 30) }
        while let first = history.first, first.role != "user" { history.removeFirst() }
        let start = history.count - 1

        // Hasta 3 rondas: Kuki puede pedir herramientas y luego responder con sus resultados
        for _ in 0..<3 {
            do {
                let reply = try await stream(summary: KukiTools.summary(context))
                history.append(APIMessage(role: "assistant", content: reply.text.isEmpty ? nil : reply.text,
                                          tool_calls: reply.toolCalls.isEmpty ? nil : reply.toolCalls))
                guard !reply.toolCalls.isEmpty else { return }
                for call in reply.toolCalls {
                    let (result, label) = KukiTools.run(call.function.name, arguments: call.function.arguments, context: context)
                    if let label { items.append(Item(kind: .action, text: label)) }
                    history.append(APIMessage(role: "tool", content: result, tool_call_id: call.id))
                }
            } catch {
                let chatError = error as? ChatError
                if chatError?.dailyLimit == true { remaining = 0 }
                items.append(Item(kind: chatError?.dailyLimit == true ? .limit : .error,
                                  text: chatError?.message ?? "Uy, no pude conectarme 😓 Revisa tu internet."))
                history.removeSubrange(start...) // descartar el intercambio a medias para poder reintentar
                return
            }
        }
    }

    /// Envía el historial y va mostrando el texto a medida que llega.
    private func stream(summary: String) async throws -> (text: String, toolCalls: [ToolCall]) {
        var req = URLRequest(url: Self.url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = Auth.sessionToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else {
            req.setValue(Self.appKey, forHTTPHeaderField: "X-Kuki-Key") // modo desarrollo sin cuenta
        }
        req.setValue(Self.deviceId, forHTTPHeaderField: "X-Device-Id")
        if let jws = await Pro.signedTransaction() { req.setValue(jws, forHTTPHeaderField: "X-Kuki-Pro") }
        req.httpBody = try JSONEncoder().encode(ChatRequest(messages: history, context: summary))

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard status == 200 else {
            var body = ""
            for try await line in bytes.lines { body += line }
            throw ChatError(status: status, dailyLimit: body.contains("daily_limit"))
        }
        remaining = (http?.value(forHTTPHeaderField: "X-Kuki-Remaining")).flatMap(Int.init)

        var text = ""
        var calls: [Int: ToolCall] = [:]
        var index: Int?

        for try await line in bytes.lines {
            guard line.hasPrefix("data: ") else { continue }
            let payload = line.dropFirst(6)
            if payload == "[DONE]" { break }
            guard let delta = try? JSONDecoder().decode(Chunk.self, from: Data(payload.utf8)).choices.first?.delta else { continue }

            if let piece = delta.content, !piece.isEmpty {
                text += piece
                if let i = index { items[i].text = text } else {
                    items.append(Item(kind: .kuki, text: text))
                    index = items.count - 1
                }
            }
            // Las herramientas llegan por pedazos: se arman por su índice
            for tc in delta.tool_calls ?? [] {
                var call = calls[tc.index] ?? ToolCall(id: "", function: .init(name: "", arguments: ""))
                if let id = tc.id { call.id = id }
                if let name = tc.function?.name { call.function.name += name }
                if let args = tc.function?.arguments { call.function.arguments += args }
                calls[tc.index] = call
            }
        }
        return (text, calls.keys.sorted().compactMap { calls[$0] })
    }

    static var deviceId: String {
        if let id = Store.defaults.string(forKey: "deviceId") { return id }
        let id = UUID().uuidString
        Store.defaults.set(id, forKey: "deviceId")
        return id
    }
}

// MARK: - Formato de la API (el mismo de OpenAI)

struct APIMessage: Codable {
    var role: String
    var content: String?
    var tool_calls: [ToolCall]?
    var tool_call_id: String?
}

struct ToolCall: Codable {
    var id: String
    var type = "function"
    var function: Function
    struct Function: Codable { var name: String; var arguments: String }
}

private struct ChatRequest: Encodable {
    let messages: [APIMessage]
    let context: String
}

private struct Chunk: Decodable {
    let choices: [Choice]
    struct Choice: Decodable { let delta: Delta }
    struct Delta: Decodable {
        let content: String?
        let tool_calls: [ToolDelta]?
    }
    struct ToolDelta: Decodable {
        let index: Int
        let id: String?
        let function: FunctionDelta?
    }
    struct FunctionDelta: Decodable {
        let name: String?
        let arguments: String?
    }
}

struct ChatError: Error {
    let status: Int
    var dailyLimit = false
    var message: String {
        if dailyLimit { return "Por hoy usaste tus \(Pro.freeDailyMessages) mensajes gratis \(Pet.current.emoji) Vuelve mañana o hazte PRO para hablar sin límite." }
        return switch status {
        case 401: "Tu sesión no es válida 🔑 Cierra sesión en Ajustes y vuelve a entrar."
        case 429: "Vas muy rápido 🐷 Espera un minuto y seguimos."
        case 502: "La IA no responde ahora 😓 Si sigue pasando, revisa la llave de OpenAI en el servidor."
        default: "Uy, algo falló (\(status)). Intenta de nuevo."
        }
    }
}

// MARK: - Herramientas que Kuki puede usar (se ejecutan aquí, en el iPhone)

enum KukiTools {
    /// Ejecuta una herramienta. Devuelve el resultado para la IA y, si aplica, un texto para mostrar en el chat.
    static func run(_ name: String, arguments: String, context: ModelContext) -> (result: String, label: String?) {
        let args = (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) as? [String: Any] ?? [:]
        switch name {
        case "add_movement":
            guard let amount = args["amount"] as? Int, amount > 0 else { return ("error: monto inválido", nil) }
            let income = args["is_income"] as? Bool ?? false
            let category = income ? .income : (Category(rawValue: args["category"] as? String ?? "") ?? .other)
            let title = (args["title"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(40)) } ?? category.name
            context.insert(Movement(title: title, category: category, amount: income ? amount : -amount, source: "kuki"))
            try? context.save()
            Store.didChange(recordedToday: true)
            return ("ok: anotado \(title) por \(amount.money)", "✓ Anoté \(title) · \(income ? "+" : "-")\(amount.money)")

        case "get_spending":
            let period = args["period"] as? String ?? "month"
            let category = (args["category"] as? String).flatMap(Category.init(rawValue:))
            return (spending(period: period, category: category, context: context), nil)

        case "simulate_debt":
            let movements = (try? context.fetch(FetchDescriptor<Movement>())) ?? []
            let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
            return (simulateDebt(args, movements: movements, goals: goals), nil)

        default:
            return ("error: herramienta desconocida", nil)
        }
    }

    private static func spending(period: String, category: Category?, context: ModelContext) -> String {
        let cal = Calendar.current
        let now = Date.now
        let startOfMonth = cal.dateInterval(of: .month, for: now)!.start
        let (from, to): (Date, Date) = switch period {
        case "today": (cal.startOfDay(for: now), now)
        case "week": (cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now))!, now)
        case "last_month": (cal.date(byAdding: .month, value: -1, to: startOfMonth)!, startOfMonth)
        default: (startOfMonth, now)
        }
        let all = (try? context.fetch(FetchDescriptor<Movement>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let found = all.filter { $0.amount < 0 && $0.date >= from && $0.date <= to && (category == nil || $0.category == category) }
        let total = found.reduce(0) { $0 - $1.amount }
        let lines = found.prefix(15).map(line).joined(separator: "\n")
        return "Total gastado: \(total.money) en \(found.count) movimientos.\n\(lines)"
    }

    /// Resumen del mes que se envía con cada mensaje. Solo lo necesario, nunca la base de datos completa.
    static func summary(_ context: ModelContext) -> String {
        let all = (try? context.fetch(FetchDescriptor<Movement>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let month = all.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .month) }
        let spent = month.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount }
        let byCategory = Dictionary(grouping: month.filter { $0.amount < 0 }, by: \.categoryName)
            .map { ($0.key, $0.value.reduce(0) { $0 - $1.amount }) }
            .sorted { $0.1 > $1.1 }
            .map { "\($0.0): \($0.1.money)" }
            .joined(separator: ", ")
        let m = Stats.month(all)
        return """
        Hoy: \(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Locale(identifier: "es_CO"))))
        Moneda: \(Currency.current.rawValue)
        Kuki no usa presupuesto: lo que le queda es lo que entró este mes (\(m.income.money)) menos lo gastado. Gastado este mes: \(spent.money). Le quedan: \(m.left.money) para \(Stats.daysLeftInMonth()) días.
        Racha: \(Stats.streak(Store.streakDates(all))) días. Días sin gastos este mes: \(Store.noSpendDays().filter { Calendar.current.isDate($0, equalTo: .now, toGranularity: .month) }.count).
        Gastos por categoría este mes: \(byCategory.isEmpty ? "ninguno" : byCategory)
        Metas y deudas:
        \(goalsSummary(context, all))
        Gastos fijos:
        \(fixedSummary(context))
        \(analystSummary(movements: all, goals: (try? context.fetch(FetchDescriptor<Goal>())) ?? [],
                         fixed: (try? context.fetch(FetchDescriptor<FixedExpense>())) ?? []))
        Últimos movimientos:
        \(all.prefix(10).map(line).joined(separator: "\n"))
        """
    }

    /// Respuesta de la herramienta simulate_debt, con números del motor.
    static func simulateDebt(_ args: [String: Any], movements: [Movement], goals: [Goal], now: Date = .now) -> String {
        let es = Locale(identifier: "es_CO")
        let month = { (n: Int) in (Calendar.current.date(byAdding: .month, value: n, to: now) ?? now).formatted(.dateTime.month(.wide).year().locale(es)) }
        let debts = goals.filter { $0.kind == .debt && $0.target > $0.progress(movements) && $0.monthlyPayment > 0 }
        guard !debts.isEmpty else { return "error: no hay deudas con cuota registrada" }
        let ready = debts.map { $0.engineDebt(movements) }

        if let extra = args["extra_monthly"] as? Int, extra > 0 {
            guard let base = DebtEngine.plan(ready, extra: 0, strategy: .avalanche),
                  let p = DebtEngine.plan(ready, extra: extra, strategy: .avalanche) else { return "error: con las cuotas actuales alguna deuda no baja" }
            return "ok: con \(extra.money) extra cada mes queda libre de deudas en \(month(p.months)) en vez de \(month(base.months)) (\(base.months - p.months) meses antes) y ahorra \((base.totalInterest - p.totalInterest).money) en intereses."
        }
        if let once = args["one_time"] as? Int, once > 0 {
            let wanted = (args["debt_name"] as? String)?.lowercased() ?? ""
            let target = debts.first { !wanted.isEmpty && $0.name.lowercased().contains(wanted) }
                ?? debts.max { $0.interestRate < $1.interestRate }!
            let d = target.engineDebt(movements)
            guard once < d.balance else { return "ok: \(once.money) alcanza para pagar toda \(target.name) (le faltan \(d.balance.money))." }
            guard let r = DebtEngine.prepayment(balance: d.balance, ea: d.ea, payment: d.minimumPayment, extra: once) else {
                return "error: la cuota de \(target.name) no cubre sus intereses"
            }
            return "ok: abono único de \(once.money) a \(target.name). Reducir plazo: ahorra \(r.termSavings.money) y termina \(r.monthsGained) meses antes (\(month(r.reduceTerm.months))). Reducir cuota: ahorra \(r.installmentSavings.money) y la cuota baja de \(r.currentPayment.money) a \(r.newPayment.money)."
        }
        return "error: indica extra_monthly o one_time"
    }

    /// Plan de deudas, simulaciones y diagnóstico calculados por el motor de la app.
    /// La IA solo los explica: así nunca inventa una cuota, una fecha o un interés.
    static func analystSummary(movements: [Movement], goals: [Goal], fixed: [FixedExpense], now: Date = .now) -> String {
        let es = Locale(identifier: "es_CO")
        let month = { (n: Int) in (Calendar.current.date(byAdding: .month, value: n, to: now) ?? now).formatted(.dateTime.month(.wide).year().locale(es)) }
        let debts = goals.filter { $0.kind == .debt && $0.target > $0.progress(movements) && $0.monthlyPayment > 0 }
        let name = Dictionary(uniqueKeysWithValues: debts.map { ($0.uid, $0.name) })
        var lines = ["Cálculos de la app (usa estos números tal cual; no hagas tus propias cuentas de intereses):"]

        let ready = debts.map { $0.engineDebt(movements) }
        if !ready.isEmpty, let base = DebtEngine.plan(ready, extra: 0, strategy: .avalanche) {
            lines.append("- Plan de deudas (avalancha: primero la tasa más alta) solo pagando cuotas: libre de deudas en \(month(base.months)) (\(base.months) meses), \(base.totalInterest.money) en intereses.")
            lines.append("  Orden y fecha en que termina cada una: " + base.order.map { "\(name[$0] ?? $0) → \(month(base.payoffMonth[$0] ?? 0))" }.joined(separator: "; ") + ".")
            for extra in [100_000, 200_000, 500_000] {
                if let p = DebtEngine.plan(ready, extra: extra, strategy: .avalanche) {
                    lines.append("  Con \(extra.money) extra cada mes: libre en \(month(p.months)), \(base.months - p.months) meses antes, ahorra \((base.totalInterest - p.totalInterest).money) en intereses.")
                }
            }
            if let snow = DebtEngine.plan(ready, extra: 0, strategy: .snowball), snow.order != base.order {
                lines.append("  Bola de nieve (primero el saldo más pequeño): \(snow.totalInterest.money) en intereses, \((snow.totalInterest - base.totalInterest).money) más que avalancha.")
            }
            if let first = debts.first(where: { $0.uid == base.order.first }) {
                let d = first.engineDebt(movements)
                for once in [first.monthlyPayment, 500_000] where once < d.balance {
                    if let r = DebtEngine.prepayment(balance: d.balance, ea: d.ea, payment: d.minimumPayment, extra: once) {
                        lines.append("  Abono único de \(once.money) hoy a \(first.name): reducir plazo ahorra \(r.termSavings.money) y termina \(r.monthsGained) meses antes; reducir cuota ahorra \(r.installmentSavings.money) y la cuota baja a \(r.newPayment.money).")
                    }
                }
            }
        } else if !debts.isEmpty {
            lines.append("- Con las cuotas actuales alguna deuda no baja (la cuota no cubre los intereses).")
        }
        let missing = goals.filter { $0.kind == .debt && $0.monthlyPayment <= 0 }.map(\.name)
        if !missing.isEmpty { lines.append("- Deudas sin cuota registrada (no entran en el plan): \(missing.joined(separator: ", ")).") }

        let suggestion = Planner.thisMonth(movements: movements, goals: goals, fixed: fixed)
        lines.append("- Este mes: \(suggestion.headline)" + (suggestion.suggestions.isEmpty ? "" : " " + suggestion.suggestions.map(\.text).joined(separator: " ")))

        let dx = Diagnosis.evaluate(movements: movements, goals: goals, fixed: fixed, now: now)
        lines.append("- Diagnóstico: puntaje Kuki \(dx.score.map { "\($0)/100" } ?? "sin datos suficientes") (\(dx.scoreLabel)). No es el puntaje de Datacrédito ni TransUnion.")
        for i in dx.indicators where i.level != nil {
            lines.append("  \(i.title): \(i.value). \(i.meaning)")
        }
        for f in dx.flags { lines.append("  Alerta: \(f.title). \(f.detail)") }
        return lines.joined(separator: "\n")
    }

    private static func goalsSummary(_ context: ModelContext, _ all: [Movement]) -> String {
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        guard !goals.isEmpty else { return "ninguna" }
        return goals.map { g in
            let done = g.progress(all)
            var s = "- \(g.kind == .debt ? "Deuda" : "Ahorro") \(g.name): \(done.money) de \(g.target.money)"
            if g.interestRate > 0 { s += ", tasa \(g.interestRate)% EA" }
            if g.monthlyPayment > 0 { s += ", cuota \(g.monthlyPayment.money)" }
            if g.paymentDay > 0 { s += ", paga el día \(g.paymentDay)" }
            if let t = g.type { s += " (\(t.name))" }
            if let d = g.deadline { s += ", fecha \(d.formatted(.dateTime.day().month().year()))" }
            return s
        }.joined(separator: "\n")
    }

    private static func fixedSummary(_ context: ModelContext) -> String {
        let items = (try? context.fetch(FetchDescriptor<FixedExpense>())) ?? []
        guard !items.isEmpty else { return "ninguno" }
        let total = items.reduce(0) { $0 + $1.perMonth }
        let subs = items.filter { $0.kind == .subscription }.reduce(0) { $0 + $1.perMonth }
        let lines = items.sorted { $0.nextDue() < $1.nextDue() }.map { f in
            let next = f.nextDue().formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO")))
            return "- \(f.name) (\(f.kind == .subscription ? "suscripción" : "hogar/servicio")): \(f.amount.money) \(f.cycle == .monthly ? "al mes" : "al año"), próximo cobro \(next)"
        }
        return (lines + ["Total al mes: \(total.money); en suscripciones: \(subs.money) (\((subs * 12).money) al año)."]).joined(separator: "\n")
    }

    private static func line(_ m: Movement) -> String {
        let date = m.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_CO")))
        return "- \(date) · \(m.title) (\(m.categoryName)) \(m.amount > 0 ? "+" : "-")\(abs(m.amount).money)"
    }
}
