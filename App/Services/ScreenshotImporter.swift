import Foundation
import UIKit
import Vision

/// Lo que se detectó en una captura de pantalla (por ejemplo, la lista de
/// Suscripciones de la App Store, un estado de cuenta o el correo de un cobro).
struct DetectedSub: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var catalogID: String?
    var amount: Double
    var currency: String
    var cycle: CyclePreset
    var nextDate: Date
    var selected: Bool = true
}

enum ScreenshotImporter {
    /// Reconocimiento de texto en el propio iPhone (Vision); la imagen no se sube a ningún lado.
    static func recognizeText(in image: UIImage) async throws -> [String] {
        guard let cg = image.cgImage else { return [] }
        let task = Task.detached(priority: .userInitiated) { () throws -> [String] in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["es-ES", "en-US", "pt-BR"]
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            return observations.compactMap { $0.topCandidates(1).first?.string }
        }
        return try await task.value
    }

    static func parse(lines: [String], defaultCurrency: String) -> [DetectedSub] {
        var results: [DetectedSub] = []
        let cal = Billing.cal
        for (i, line) in lines.enumerated() {
            guard let item = Catalog.match(in: line) else { continue }
            if results.contains(where: { $0.catalogID == item.id }) { continue }
            var amount: Double? = nil
            var currency: String? = nil
            var cycle = item.cycle
            var date: Date? = nil
            var j = i
            while j < min(lines.count, i + 6) {
                let l = lines[j]
                if j > i, Catalog.match(in: l) != nil { break }
                if amount == nil, let p = price(in: l, defaultCurrency: defaultCurrency) {
                    amount = p.0
                    currency = p.1
                }
                if let c = cycleHint(in: l) { cycle = c }
                if date == nil, let d = dateHint(in: l) { date = d }
                j += 1
            }
            let next = date ?? cal.startOfDay(for: Date())
            results.append(DetectedSub(name: item.name, catalogID: item.id, amount: amount ?? 0,
                                       currency: currency ?? defaultCurrency, cycle: cycle, nextDate: next))
        }
        return results
    }

    // MARK: - Precios

    private static let priceRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(US\$|USD|MX\$|MXN|R\$|BRL|EUR|€|£|GBP|COP|ARS|CLP|PEN|\$)?\s?(\d{1,3}(?:[.,\s]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)\s?(USD|MXN|EUR|BRL|COP|ARS|CLP|PEN|€)?"#,
        options: [.caseInsensitive])

    static func price(in line: String, defaultCurrency: String) -> (Double, String)? {
        guard let regex = priceRegex else { return nil }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        for m in matches {
            let prefix = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
            let number = ns.substring(with: m.range(at: 2))
            let suffix = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : ""
            let hasDecimals = number.range(of: #"[.,]\d{2}$"#, options: .regularExpression) != nil
            // Sin símbolo de moneda ni centavos, probablemente es una fecha u otro número.
            guard !prefix.isEmpty || !suffix.isEmpty || hasDecimals else { continue }
            guard let value = parseNumber(number), value > 0, value < 1_000_000 else { continue }
            let marker = (prefix + suffix).uppercased()
            let code: String
            if marker.contains("US$") || marker.contains("USD") { code = "USD" }
            else if marker.contains("MX$") || marker.contains("MXN") { code = "MXN" }
            else if marker.contains("R$") || marker.contains("BRL") { code = "BRL" }
            else if marker.contains("€") || marker.contains("EUR") { code = "EUR" }
            else if marker.contains("£") || marker.contains("GBP") { code = "GBP" }
            else if marker.contains("COP") { code = "COP" }
            else if marker.contains("ARS") { code = "ARS" }
            else if marker.contains("CLP") { code = "CLP" }
            else if marker.contains("PEN") { code = "PEN" }
            else { code = defaultCurrency }
            return (value, code)
        }
        return nil
    }

    static func parseNumber(_ raw: String) -> Double? {
        let s = raw.replacingOccurrences(of: " ", with: "")
        guard let sep = s.lastIndex(where: { $0 == "." || $0 == "," }) else { return Double(s) }
        let decimals = s[s.index(after: sep)...]
        if decimals.count <= 2 {
            let whole = String(s[..<sep].filter { $0.isNumber })
            return Double(whole + "." + String(decimals))
        }
        return Double(String(s.filter { $0.isNumber }))
    }

    // MARK: - Pistas de ciclo y fecha

    static func cycleHint(in line: String) -> CyclePreset? {
        let l = line.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        if l.contains("anual") || l.contains("/ano") || l.contains("al ano") || l.contains("year") || l.contains("/yr") { return .yearly }
        if l.contains("semestral") { return .semiannual }
        if l.contains("trimestral") || l.contains("quarter") { return .quarterly }
        if l.contains("bimestral") { return .bimonthly }
        if l.contains("semanal") || l.contains("week") { return .weekly }
        if l.contains("mensual") || l.contains("/mes") || l.contains("al mes") || l.contains("month") || l.contains("/mo") { return .monthly }
        return nil
    }

    private static let months: [String: Int] = [
        "enero": 1, "ene": 1, "january": 1, "jan": 1,
        "febrero": 2, "feb": 2, "february": 2,
        "marzo": 3, "mar": 3, "march": 3,
        "abril": 4, "abr": 4, "april": 4, "apr": 4,
        "mayo": 5, "may": 5,
        "junio": 6, "jun": 6, "june": 6,
        "julio": 7, "jul": 7, "july": 7,
        "agosto": 8, "ago": 8, "august": 8, "aug": 8,
        "septiembre": 9, "setiembre": 9, "sep": 9, "sept": 9, "september": 9,
        "octubre": 10, "oct": 10, "october": 10,
        "noviembre": 11, "nov": 11, "november": 11,
        "diciembre": 12, "dic": 12, "december": 12, "dec": 12
    ]

    private static let dateRegexES: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(\d{1,2})\s*(?:de\s+)?([a-zA-ZáéíóúÁÉÍÓÚ]{3,10})\.?(?:\s*(?:de\s+)?(\d{4}))?"#)
    private static let dateRegexEN: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"([a-zA-Z]{3,10})\.?\s+(\d{1,2})(?:,?\s*(\d{4}))?"#)

    static func dateHint(in line: String) -> Date? {
        let l = line.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let ns = l as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let r = dateRegexES {
            for m in r.matches(in: l, range: range) {
                guard let day = Int(ns.substring(with: m.range(at: 1))),
                      let month = months[ns.substring(with: m.range(at: 2)).lowercased()] else { continue }
                let year = m.range(at: 3).location != NSNotFound ? Int(ns.substring(with: m.range(at: 3))) : nil
                if let d = makeDate(day: day, month: month, year: year) { return d }
            }
        }
        if let r = dateRegexEN {
            for m in r.matches(in: l, range: range) {
                guard let month = months[ns.substring(with: m.range(at: 1)).lowercased()],
                      let day = Int(ns.substring(with: m.range(at: 2))) else { continue }
                let year = m.range(at: 3).location != NSNotFound ? Int(ns.substring(with: m.range(at: 3))) : nil
                if let d = makeDate(day: day, month: month, year: year) { return d }
            }
        }
        return nil
    }

    private static func makeDate(day: Int, month: Int, year: Int?) -> Date? {
        guard (1...31).contains(day) else { return nil }
        let cal = Billing.cal
        let today = cal.startOfDay(for: Date())
        let currentYear = cal.component(.year, from: today)
        guard var date = cal.date(from: DateComponents(year: year ?? currentYear, month: month, day: day)) else { return nil }
        if year == nil, date < today, let next = cal.date(byAdding: .year, value: 1, to: date) { date = next }
        return date
    }
}
