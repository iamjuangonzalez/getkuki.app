import Foundation

/// Lee SMS o notificaciones de bancos colombianos ("Compraste $45.000,00 en RAPPI*COL...").
/// Adaptado del parser de fina., sin IA por ahora (la IA en el iPhone llega en la Fase 3).
enum SMSParser {
    struct Result: Equatable {
        let amount: Int
        let isIncome: Bool
        let title: String
    }

    private static let marketing = ["genera hasta", "gana hasta", "listos para ti", "disponible para ti",
                                    "conoce mas", "conoce más", "aprovecha", "participa", "descarga",
                                    "http://", "https://", "bonus", "promoción", "promocion", "código", "codigo", "clave"]
    private static let incomeWords = ["recibiste", "consignaron", "depositaron", "te abonaron", "ingresó",
                                      "acreditaron", "abono", "te enviaron"]

    static func parse(_ message: String) -> Result? {
        let lower = message.lowercased()
        guard !marketing.contains(where: { lower.contains($0) }), let amount = amount(in: message) else { return nil }
        let isIncome = incomeWords.contains { lower.contains($0) }
        return Result(amount: amount, isIncome: isIncome, title: title(message, lower: lower, isIncome: isIncome))
    }

    /// "$45.000,00", "$45,000.00", "$ 1.250.000", "COP 8500" -> pesos enteros.
    private static func amount(in message: String) -> Int? {
        let patterns = [#"(?:\$|COP)\s*(\d{1,3}(?:[.,]\d{3})+)"#, #"(?:\$|COP)\s*(\d{4,})"#]
        for p in patterns {
            guard let m = message.firstMatch(of: try! Regex(p)), let digits = m.output[1].substring else { continue }
            if let v = Int(digits.filter(\.isNumber)), v >= 100 { return v }
        }
        return nil
    }

    private static func title(_ message: String, lower: String, isIncome: Bool) -> String {
        if lower.contains("compra") || lower.contains("pagaste") {
            // "en RAPPI*COLOMBIA con tu T.Deb" -> "Rappi"
            if let m = message.firstMatch(of: try! Regex(#"\s(?:en|EN)\s+([A-Za-z0-9 .*_\-]+?)(?:\s+con\b|\s+el\s+\d|\s*,|\.\s|$)"#)),
               let raw = m.output[1].substring {
                let name = raw.split(separator: "*").first.map(String.init) ?? String(raw)
                let clean = name.trimmingCharacters(in: .whitespaces).prefix(24)
                if !clean.isEmpty { return clean.capitalized }
            }
            return "Compra"
        }
        if lower.contains("cajero") || lower.contains("retiraste") { return "Retiro cajero" }
        if lower.contains("transferiste") || lower.contains("enviaste") { return "Transferencia enviada" }
        if lower.contains("pse") { return "Pago PSE" }
        if lower.contains("recarga") { return "Recarga" }
        return isIncome ? "Transferencia recibida" : "Pago"
    }
}
