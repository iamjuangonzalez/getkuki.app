import Foundation
import PDFKit

/// Lector de extractos: el teléfono arma el texto y quita datos personales, la IA lo entiende (servidor),
/// el teléfono verifica que cuadre y la persona confirma. Ver docs/decisiones.md.
enum StatementText {
    /// Texto por filas: agrupa las líneas de cada página por altura y las ordena de izquierda a derecha.
    /// Así una fila de la cuenta de ahorros queda "fecha descripción | valor saldo" aunque el PDF la guarde por columnas.
    static func rows(from doc: PDFDocument) -> String {
        var out: [String] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let sel = page.selection(for: page.bounds(for: .mediaBox)) else { continue }
            let lines = sel.selectionsByLine().compactMap { s -> (y: CGFloat, x: CGFloat, text: String)? in
                guard let t = s.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
                let b = s.bounds(for: page)
                return (b.midY, b.minX, t)
            }
            var rows: [(y: CGFloat, items: [(x: CGFloat, text: String)])] = []
            for l in lines.sorted(by: { $0.y > $1.y }) {
                if let k = rows.indices.last, abs(rows[k].y - l.y) < 3 { rows[k].items.append((l.x, l.text)) }
                else { rows.append((l.y, [(l.x, l.text)])) }
            }
            out.append("--- página \(i + 1)")
            for r in rows {
                var seen: [String] = []
                for item in r.items.sorted(by: { $0.x < $1.x }) {
                    let t = dedupe(item.text)
                    if !seen.contains(t) { seen.append(t) }
                }
                out.append(seen.joined(separator: " | "))
            }
        }
        return out.joined(separator: "\n")
    }

    /// "Tarjeta: *1234 Tarjeta: *1234 Tarjeta: *1234" → "Tarjeta: *1234" (algunos bancos repiten cada texto).
    static func dedupe(_ line: String) -> String {
        let words = line.split(separator: " ", omittingEmptySubsequences: true)
        for times in [3, 2] where words.count >= times && words.count % times == 0 {
            let n = words.count / times
            let first = words[0..<n]
            if (1..<times).allSatisfy({ words[($0 * n)..<(($0 + 1) * n)].elementsEqual(first) }) { return first.joined(separator: " ") }
        }
        return line
    }

    /// Quita lo que identifica a la persona antes de enviar el texto a la IA.
    /// `name`: el nombre de su cuenta Kuki (Apple/Google); se borra donde aparezcan 2+ palabras seguidas de él.
    // ponytail: reglas simples; los bancos ya enmascaran tarjetas (***1234). Revisar con extractos de más bancos
    static func redact(_ text: String, name: String?) -> String {
        let fold = { (s: String) in s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
        let nameWords = Set((name ?? "").split(separator: " ").map { fold(String($0)) }.filter { $0.count >= 3 })
        let address = try! NSRegularExpression(pattern: #"\b(CL|CLL|CR|KR|CRA|CALLE|CARRERA|AV|AVENIDA|DG|TV|TRANSVERSAL|DIAGONAL|APTO|APT|TORRE|MZ|MANZANA)\b.*\d"#, options: .caseInsensitive)
        let rules: [(NSRegularExpression, String)] = [
            (try! NSRegularExpression(pattern: #"[\w.+-]+@[\w-]+\.[\w.]+"#), "[CORREO]"),
            (try! NSRegularExpression(pattern: #"\b\d{8,}\b"#), "[NÚMERO]"),                          // cuentas, cédulas
            (try! NSRegularExpression(pattern: #"\b3\d{2}[ -]?\d{3}[ -]?\d{4}\b"#), "[TELÉFONO]"),     // celulares
        ]
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { raw -> String in
            var line = String(raw)
            let ns = line as NSString
            if !line.contains("$"), address.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil { return "[DIRECCIÓN]" }
            for (re, token) in rules {
                line = re.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: (line as NSString).length), withTemplate: token)
            }
            guard !nameWords.isEmpty else { return line }
            // Reemplaza secuencias de 2+ palabras del nombre (ej. "JUAN JOSE GONZALEZ", "JUAN JOSE GO")
            var words = line.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            var i = 0
            while i < words.count {
                var j = i
                while j < words.count, nameWords.contains(where: { fold(words[j]).count >= 2 && ($0 == fold(words[j]) || ($0.hasPrefix(fold(words[j])) && j > i)) }) { j += 1 }
                if j - i >= 2 { words.replaceSubrange(i..<j, with: ["[NOMBRE]"]); i += 1 } else { i += 1 }
            }
            // Línea que es solo un nombre ("[NOMBRE] DULCEY"): el resto de palabras también es nombre (otro apellido)
            if words.first == "[NOMBRE]", words.count <= 4,
               words.dropFirst().allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isLetter) }) { return "[NOMBRE]" }
            return words.joined(separator: " ")
        }.joined(separator: "\n")
    }
}

// MARK: - Lo que devuelve la IA (mismo esquema que server/src/index.ts → STATEMENT_SCHEMA)

struct StatementResult: Codable, Equatable {
    enum DocType: String, Codable { case credit_card, savings_account, checking_account, loan, other }
    struct Summary: Codable, Equatable {
        var product_last4: String?
        var previous_balance, total_credits, total_debits, current_balance, credit_limit: Double?
        var minimum_payment, total_payment: Double?
        var payment_due_date: String?
        var interest_charged, late_interest, fees, purchase_rate_ea: Double?
    }
    struct Installment: Codable, Equatable, Identifiable {
        var description: String
        var date: String?
        var original_amount: Double?
        var current_installment, total_installments: Int?
        var installment_amount, rate_ea, pending_balance: Double?
        var id: String { "\(description)\(date ?? "")\(original_amount ?? 0)" }
    }
    struct Line: Codable, Equatable {
        enum Kind: String, Codable { case expense, income, payment, fee, transfer }
        var date: String?
        var description: String
        var amount: Double
        var kind: Kind
        var balance_after: Double? = nil
    }
    var document_type: DocType
    var bank, currency, period_start, period_end: String?
    var summary: Summary
    var installments: [Installment]
    var movements: [Line]
}

enum StatementError: LocalizedError {
    case unreadable, empty, monthlyLimit, tooLong, server(Int)
    var errorDescription: String? {
        switch self {
        case .unreadable: "No pude abrir ese archivo. Si tiene clave, escríbela; si es una foto, prueba con el PDF del banco."
        case .empty: "Ese PDF no tiene texto (parece una imagen escaneada). Prueba con el extracto que descargas de la app del banco."
        case .monthlyLimit: "Ya leíste tu extracto gratis de este mes. Con Kuki PRO lees todos los que quieras."
        case .tooLong: "El extracto es muy largo. Prueba con un periodo más corto (un mes)."
        case .server(401): "Tu sesión venció. Cierra sesión y vuelve a entrar."
        case .server: "No pude leer el extracto ahora. Intenta de nuevo en un momento."
        }
    }
}

enum StatementReader {
    private static let url = URL(string: "https://getkuki.app/api/statement")!

    /// Texto listo para la IA: filas del PDF sin datos personales. nil si el PDF no tiene texto.
    static func preparedText(pdf: PDFDocument, name: String?) -> String? {
        let text = StatementText.rows(from: pdf)
        guard text.filter(\.isNumber).count > 20 else { return nil }
        return StatementText.redact(text, name: name)
    }

    @MainActor static func read(text: String) async throws -> StatementResult {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = Auth.sessionToken { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        else { req.setValue(KukiChat.appKey, forHTTPHeaderField: "X-Kuki-Key") }
        req.setValue(KukiChat.deviceId, forHTTPHeaderField: "X-Device-Id")
        if let jws = await Pro.signedTransaction() { req.setValue(jws, forHTTPHeaderField: "X-Kuki-Pro") }
        req.httpBody = try JSONSerialization.data(withJSONObject: ["text": String(text.prefix(80_000))])
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = String(data: data, encoding: .utf8) ?? ""
        guard status == 200 else {
            if body.contains("monthly_limit") { throw StatementError.monthlyLimit }
            if body.contains("too_long") { throw StatementError.tooLong }
            throw StatementError.server(status)
        }
        return try JSONDecoder().decode(StatementResult.self, from: data)
    }
}

// MARK: - Verificación en el teléfono: que los números cuadren antes de confiar

enum StatementCheck {
    /// Avisos para la persona. Vacío = todo cuadra.
    static func warnings(_ r: StatementResult) -> [String] {
        var out: [String] = []
        let s = r.summary
        if r.document_type == .savings_account || r.document_type == .checking_account,
           let prev = s.previous_balance, let cr = s.total_credits, let db = s.total_debits, let cur = s.current_balance {
            let expected = prev + cr - db
            if abs(expected - cur) > max(1, abs(cur) * 0.01) {
                out.append("El saldo no cuadra: \(Int(prev).money) + \(Int(cr).money) − \(Int(db).money) debería dar \(Int(expected).money), y el extracto dice \(Int(cur).money).")
            }
            let lineCredits = r.movements.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
            if cr > 0, lineCredits > 0, abs(lineCredits - cr) / cr > 0.05 {
                out.append("Puede que falten movimientos: los ingresos leídos suman \(Int(lineCredits).money) y el total del extracto es \(Int(cr).money).")
            }
        }
        if r.document_type == .credit_card, let cur = s.current_balance {
            let pending = r.installments.compactMap(\.pending_balance).reduce(0, +)
            if pending > cur * 1.05 {
                out.append("La deuda leída (\(Int(cur).money)) es menor que lo que falta de tus compras a cuotas (\(Int(pending).money)). Revisa el saldo de la tarjeta.")
            }
            if let limit = s.credit_limit, cur > limit * 1.1 {
                out.append("La deuda leída (\(Int(cur).money)) supera el cupo de la tarjeta (\(Int(limit).money)).")
            }
        }
        for i in r.installments {
            if let c = i.current_installment, let t = i.total_installments, c > t || t <= 0 {
                out.append("Revisa la cuota de «\(i.description)»: \(c) de \(t).")
            }
            if let p = i.pending_balance, let o = i.original_amount, o > 0, p > o * 1.05 {
                out.append("El saldo pendiente de «\(i.description)» es mayor que la compra.")
            }
            if let rate = i.rate_ea, rate > 80 { out.append("La tasa de «\(i.description)» (\(Int(rate))%) parece muy alta; revisa que sea efectiva anual.") }
        }
        if r.movements.isEmpty && r.installments.isEmpty { out.append("No encontré movimientos en el extracto.") }
        return out
    }

    /// Compras pequeñas diferidas a muchas cuotas con interés: lo que terminarán costando de más.
    static func expensiveInstallments(_ r: StatementResult) -> [(item: StatementResult.Installment, extraInterest: Int)] {
        r.installments.compactMap { i in
            guard let original = i.original_amount, original < 600_000, let total = i.total_installments, total >= 12,
                  let rate = i.rate_ea, rate > 0, let pending = i.pending_balance, pending > 0,
                  let pay = i.installment_amount, pay > 0,
                  let schedule = DebtEngine.schedule(balance: Int(pending), ea: rate, payment: Int(pay)) else { return nil }
            return (i, schedule.interest)
        }
    }
}

// MARK: - Convertir a movimientos y deudas de Kuki

struct StatementImport {
    struct Row: Identifiable {
        let id = UUID()
        var line: StatementResult.Line
        var date: Date
        var title: String
        var category: Category
        var duplicate: Bool
        var selected: Bool
    }

    /// "COMPRA EN TEXACO LA" → "Texaco La"; quita prefijos de los bancos.
    static func cleanTitle(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespaces)
        for p in ["COMPRA INTL ", "COMPRA EN ", "COMPRA ", "PAGO QR ", "PAGO ELECTRONICO ", "PAGO PSE ", "PAGO ", "RETIRO ", "TRANSF A ", "TRANSFERENCIA DESDE "]
        where t.uppercased().hasPrefix(p) { t = String(t.dropFirst(p.count)); break }
        let words = t.split(separator: " ").map { w -> String in
            let s = String(w)
            return s.count <= 3 && s == s.uppercased() && s.rangeOfCharacter(from: .decimalDigits) == nil && s.count > 1 ? s : s.capitalized
        }
        return String(words.joined(separator: " ").prefix(40))
    }

    static func date(_ s: String?, fallback: Date) -> Date {
        guard let s else { return fallback }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s).map { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: $0) ?? $0 } ?? fallback
    }

    /// Filas para revisar. Pagos a tarjetas y traslados entre cuentas propias vienen sin marcar (no son gasto nuevo);
    /// lo que ya está anotado (mismo valor ±2 días) viene marcado como repetido.
    static func rows(_ r: StatementResult, existing: [Movement]) -> [Row] {
        let fallback = date(r.period_end, fallback: .now)
        let r = fixedSigns(r)
        // Lo de antes del periodo (ej. compras diferidas de meses anteriores) no es un movimiento de este extracto
        let start = r.period_start.map { Calendar.current.date(byAdding: .day, value: -3, to: date($0, fallback: .distantPast)) ?? .distantPast } ?? .distantPast
        return r.movements.filter { date($0.date, fallback: fallback) >= start }.map { l in
            let d = date(l.date, fallback: fallback)
            let signed = l.kind == .income ? Int(l.amount.rounded()) : -Int(l.amount.rounded())
            let dup = existing.contains { $0.amount == signed && abs($0.date.timeIntervalSince(d)) < 2.5 * 86_400 }
            let title = l.kind == .fee ? l.description.capitalized : cleanTitle(l.description)
            let category: Category = l.kind == .income ? .income : l.kind == .fee ? .other : (QuickParse.category(for: l.description) ?? .other)
            let counts = l.kind == .expense || l.kind == .income || l.kind == .fee
            return Row(line: l, date: d, title: title.isEmpty ? l.description : title, category: category,
                       duplicate: dup, selected: counts && !dup && l.amount >= 1)
        }
    }

    /// Corrige entrada/salida con el saldo de cada fila: si el saldo subió en el valor del movimiento es una entrada,
    /// si bajó es una salida. Así no dependemos de que la IA acierte el signo.
    static func fixedSigns(_ r: StatementResult) -> StatementResult {
        var r = r
        var previous = r.summary.previous_balance
        for i in r.movements.indices {
            let m = r.movements[i]
            defer { if let b = m.balance_after { previous = b } }
            guard let before = previous, let after = m.balance_after else { continue }
            let diff = after - before
            guard abs(abs(diff) - m.amount) <= max(1, m.amount * 0.001) else { continue }
            if diff > 0, m.kind != .income { r.movements[i].kind = .income }
            if diff < 0, m.kind == .income { r.movements[i].kind = .expense }
        }
        return r
    }

    /// Deuda que propone el extracto: la tarjeta o el crédito con su saldo, cuota y tasa.
    static func proposedDebt(_ r: StatementResult) -> GoalDraft? {
        let s = r.summary
        guard r.document_type == .credit_card || r.document_type == .loan,
              let balance = s.current_balance ?? s.total_payment, balance > 0 else { return nil }
        let last4 = s.product_last4.map { " ****\($0.suffix(4))" } ?? ""
        let isCard = r.document_type == .credit_card
        var d = GoalDraft(kind: .debt, name: "\(isCard ? "Tarjeta" : "Crédito") \(r.bank ?? "")\(last4)".replacingOccurrences(of: "  ", with: " "),
                          icon: isCard ? "creditcard.fill" : "building.columns.fill", hex: isCard ? 0xFFB8A3 : 0xFFD43B)
        d.target = Int(balance.rounded())
        let installmentsTotal = r.installments.compactMap(\.installment_amount).reduce(0, +)
        d.monthlyPayment = Int((s.minimum_payment ?? (installmentsTotal > 0 ? installmentsTotal : 0)).rounded())
        let rates = r.installments.compactMap(\.rate_ea).filter { $0 > 0 }
        d.interestRate = s.purchase_rate_ea ?? rates.max() ?? 0
        d.debtType = isCard ? .card : .consumer
        if let due = s.payment_due_date { d.paymentDay = Calendar.current.component(.day, from: date(due, fallback: .now)) }
        return d
    }
}
