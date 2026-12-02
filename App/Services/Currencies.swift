import Foundation

struct CurrencyInfo: Identifiable, Hashable {
    var id: String { code }
    let code: String
    var name: String { Locale.current.localizedString(forCurrencyCode: code)?.capitalizedFirst ?? code }
    var symbol: String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        return f.currencySymbol ?? code
    }
}

struct CountryInfo: Identifiable, Hashable {
    var id: String { region }
    let region: String
    let currency: String
    var name: String { Locale.current.localizedString(forRegionCode: region) ?? region }
    var flag: String { Currencies.flag(region) }
}

extension String {
    var capitalizedFirst: String {
        guard let f = first else { return self }
        return String(f).uppercased() + dropFirst()
    }
}

enum Currencies {
    /// Monedas disponibles (más de 60).
    static let codes: [String] = [
        "MXN", "USD", "EUR", "CAD", "GBP", "JPY", "CNY", "BRL", "ARS", "CLP", "COP", "PEN", "UYU", "PYG", "BOB",
        "VES", "GTQ", "HNL", "NIO", "CRC", "PAB", "DOP", "CUP", "JMD", "TTD", "BSD", "BZD", "HTG", "AUD", "NZD",
        "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "HUF", "RON", "BGN", "ISK", "TRY", "UAH", "RUB", "ILS", "AED",
        "SAR", "QAR", "KWD", "EGP", "MAD", "ZAR", "NGN", "KES", "GHS", "INR", "PKR", "BDT", "LKR", "IDR", "MYR",
        "SGD", "THB", "VND", "PHP", "KRW", "TWD", "HKD", "KZT", "GEL"
    ]

    static var all: [CurrencyInfo] { codes.map { CurrencyInfo(code: $0) } }

    /// Países y su moneda, para buscar “¿qué moneda uso en…?”.
    static let countries: [CountryInfo] = countryPairs.map { CountryInfo(region: $0.0, currency: $0.1) }

    private static let countryPairs: [(String, String)] = [
        ("MX", "MXN"), ("US", "USD"), ("CA", "CAD"), ("ES", "EUR"), ("AR", "ARS"), ("CL", "CLP"), ("CO", "COP"),
        ("PE", "PEN"), ("UY", "UYU"), ("PY", "PYG"), ("BO", "BOB"), ("VE", "VES"), ("EC", "USD"), ("SV", "USD"),
        ("GT", "GTQ"), ("HN", "HNL"), ("NI", "NIO"), ("CR", "CRC"), ("PA", "PAB"), ("DO", "DOP"), ("PR", "USD"),
        ("CU", "CUP"), ("JM", "JMD"), ("TT", "TTD"), ("BS", "BSD"), ("BZ", "BZD"), ("HT", "HTG"), ("BR", "BRL"),
        ("PT", "EUR"), ("FR", "EUR"), ("DE", "EUR"), ("IT", "EUR"), ("NL", "EUR"), ("BE", "EUR"), ("AT", "EUR"),
        ("IE", "EUR"), ("FI", "EUR"), ("GR", "EUR"), ("GB", "GBP"), ("CH", "CHF"), ("SE", "SEK"), ("NO", "NOK"),
        ("DK", "DKK"), ("PL", "PLN"), ("CZ", "CZK"), ("HU", "HUF"), ("RO", "RON"), ("BG", "BGN"), ("IS", "ISK"),
        ("TR", "TRY"), ("UA", "UAH"), ("RU", "RUB"), ("IL", "ILS"), ("AE", "AED"), ("SA", "SAR"), ("QA", "QAR"),
        ("KW", "KWD"), ("EG", "EGP"), ("MA", "MAD"), ("ZA", "ZAR"), ("NG", "NGN"), ("KE", "KES"), ("GH", "GHS"),
        ("IN", "INR"), ("PK", "PKR"), ("BD", "BDT"), ("LK", "LKR"), ("ID", "IDR"), ("MY", "MYR"), ("SG", "SGD"),
        ("TH", "THB"), ("VN", "VND"), ("PH", "PHP"), ("KR", "KRW"), ("JP", "JPY"), ("CN", "CNY"), ("TW", "TWD"),
        ("HK", "HKD"), ("AU", "AUD"), ("NZ", "NZD"), ("KZ", "KZT"), ("GE", "GEL")
    ]

    static func flag(_ region: String) -> String {
        let base: UInt32 = 127397
        var s = ""
        for v in region.uppercased().unicodeScalars {
            if let scalar = UnicodeScalar(base + v.value) { s.unicodeScalars.append(scalar) }
        }
        return s
    }

    static func name(_ code: String) -> String { CurrencyInfo(code: code).name }

    static func flagFor(currency code: String) -> String {
        let preferred: [String: String] = ["USD": "US", "EUR": "EU", "MXN": "MX", "GBP": "GB"]
        if let r = preferred[code] { return r == "EU" ? "🇪🇺" : flag(r) }
        if let c = countries.first(where: { $0.currency == code }) { return c.flag }
        return "💱"
    }
}
