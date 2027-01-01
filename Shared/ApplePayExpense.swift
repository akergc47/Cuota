import Foundation

// MARK: - Gastos que llegan de Apple Pay (automatización «Transacción» de Atajos)
// Apple no deja que las apps lean Wallet. La automatización personal de Atajos «Transacción»
// se dispara al pagar con una tarjeta de Wallet y entrega monto, comercio y tarjeta; esa
// automatización llama a la acción «Registrar gasto» de Cuota, que usa estas funciones.

enum ApplePayExpense {
    struct Amount: Equatable {
        let value: Double
        /// Moneda que se pudo leer del texto (MXN, USD, EUR...). nil si solo venía el número o "$".
        let currency: String?
        /// El monto venía en negativo (un reembolso o devolución).
        let isRefund: Bool
    }

    enum Outcome: Equatable {
        case added(UUID)
        case duplicate(UUID)
        case refundIgnored
        case invalidAmount
    }

    /// Si el atajo corre dos veces por la misma compra, la segunda no se guarda.
    static let duplicateWindow: TimeInterval = 180

    static let autoNote = "Registrado solo desde Apple Pay (Atajos)."

    // MARK: Monto

    /// Lee montos como "$1,234.56", "MX$45.00", "1.234,56 €", "-$20", "45" o "45.5".
    static func parseAmount(_ raw: String) -> Amount? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let upper = text.uppercased()

        var currency: String? = nil
        if upper.contains("MXN") || upper.contains("MX$") || upper.contains("MXP") { currency = "MXN" }
        else if upper.contains("USD") || upper.contains("US$") || upper.contains("U$S") { currency = "USD" }
        else if upper.contains("EUR") || upper.contains("€") { currency = "EUR" }
        else if upper.contains("CAD") || upper.contains("CA$") { currency = "CAD" }
        else if upper.contains("GBP") || upper.contains("£") { currency = "GBP" }

        // Solo el primer grupo de cifras (por si viene texto extra después).
        var number = ""
        var started = false
        var negative = false
        for ch in text {
            if ch.isASCII && ch.isNumber {
                started = true
                number.append(ch)
            } else if (ch == "." || ch == ",") && started {
                number.append(ch)
            } else if (ch == "-" || ch == "−") && !started {
                negative = true
            } else if ch == " " || ch == "\u{00A0}" || ch == "\u{202F}" {
                continue
            } else if started {
                break
            }
        }
        while let last = number.last, last == "." || last == "," { number.removeLast() }
        guard !number.isEmpty else { return nil }

        let dots = number.filter { $0 == "." }.count
        let commas = number.filter { $0 == "," }.count
        var normalized = number
        if dots > 0 && commas > 0 {
            // El último separador es el decimal.
            let lastDot = number.lastIndex(of: ".")!
            let lastComma = number.lastIndex(of: ",")!
            if lastDot > lastComma {
                normalized = number.replacingOccurrences(of: ",", with: "")
            } else {
                normalized = number.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            }
        } else if dots + commas > 0 {
            let sep: Character = dots > 0 ? "." : ","
            let count = max(dots, commas)
            let after = number.split(separator: sep, omittingEmptySubsequences: false).last ?? ""
            if count == 1 && after.count != 3 {
                normalized = number.replacingOccurrences(of: String(sep), with: ".")
            } else {
                // "1,234" o "1.234.567": separador de miles.
                normalized = number.replacingOccurrences(of: String(sep), with: "")
            }
        }
        guard let value = Double(normalized), value.isFinite else { return nil }
        return Amount(value: value, currency: currency, isRefund: negative && value > 0)
    }

    // MARK: Categoría por comercio

    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX"))
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Palabras que aparecen en el nombre del comercio, en el orden en que se revisan.
    static let keywords: [(SubCategory, [String])] = [
        // Primero las entregas de comida, para que "Uber Eats" no quede como transporte.
        (.food, ["ubereats", "didifood", "rappi"]),
        (.transport, ["pemex", "gasolin", "gasera", "oxxogas", "g500", "mobil", "shell", "bpgas", "arcogas", "chevron",
                      "repsol", "totalgas", "hidrosina", "uber", "didi", "cabify", "indriver", "estacionamiento",
                      "parking", "caseta", "capufe", "autopista", "peaje", "aeromexico", "volaris", "vivaaerobus",
                      "ado", "metro", "taxi", "llantera", "autozone"]),
        (.food, ["ubereats", "rappi", "didifood", "starbucks", "mcdonald", "burgerking", "kfc", "dominos", "pizza",
                 "littlecaesars", "carlsjr", "subway", "wingstop", "popeyes", "vips", "sanborns", "toks", "italiannis",
                 "chilis", "applebees", "taco", "torta", "restaurant", "restaurante", "cafe", "coffee", "cafeteria",
                 "panaderia", "pasteleria", "elpollo", "pollo", "sushi", "mariscos", "buffet", "cocina", "comida",
                 "timhortons", "krispy", "dunkin", "neveria", "paleteria", "heladeria"]),
        (.health, ["farmacia", "benavides", "fguadalajara", "similares", "sanpablo", "delahorro", "yza", "hospital",
                   "clinica", "medic", "doctor", "dental", "dentista", "laboratorio", "optica", "veterinari"]),
        (.phone, ["telcel", "movistar", "att", "bait", "izzi", "totalplay", "megacable", "telmex", "infinitum",
                  "starlink"]),
        (.utilities, ["cfe", "comisionfederal", "aguadesaltillo", "simas", "sapa", "naturgy", "gasnatural"]),
        (.gaming, ["steam", "playstation", "xbox", "nintendo", "epicgames", "gamestop", "gameplanet", "riotgames"]),
        (.fitness, ["gym", "gimnasio", "smartfit", "sportsworld", "anytimefitness", "crossfit",
                    "innovasport", "decathlon"]),
        (.education, ["udemy", "coursera", "platzi", "libreria", "gandhi", "papeleria", "escuela", "colegiatura"]),
        (.home, ["homedepot", "lowes", "ferreteria", "truper", "comex", "ikea", "muebleria", "coppel", "elektra"]),
        (.shopping, ["oxxo", "7eleven", "seveneleven", "tiendasextra", "circlek", "walmart", "bodegaaurrera", "aurrera",
                     "soriana", "heb", "chedraui", "lacomer", "costco", "sams", "superama", "merco", "alsuper",
                     "liverpool", "palaciodehierro", "sears", "suburbia", "amazon", "mercadolibre", "shein", "temu",
                     "aliexpress", "apple", "bestbuy", "officedepot", "officemax", "zara", "bershka", "pullandbear",
                     "hm", "cklass", "price shoes", "priceshoes", "miniso", "dollar", "tienda", "abarrotes",
                     "super", "mercado", "boutique", "zapateria"]),
        (.streaming, ["netflix", "spotify", "disney", "hbo", "primevideo", "cinepolis", "cinemex", "vix",
                      "crunchyroll", "youtube"])
    ]

    static func category(for merchant: String) -> SubCategory? {
        let m = normalize(merchant)
        guard !m.isEmpty else { return nil }
        for (cat, words) in keywords {
            for w in words {
                let k = normalize(w)
                // Palabras muy cortas ("att", "hm", "ado", "yza") solo cuentan como palabra inicial.
                if k.count <= 3 {
                    if m == k || (m.hasPrefix(k) && merchantStartsWithWord(merchant, k)) { return cat }
                } else if m.contains(k) {
                    return cat
                }
            }
        }
        return nil
    }

    private static func merchantStartsWithWord(_ merchant: String, _ key: String) -> Bool {
        let first = merchant.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "&" }).first.map(String.init) ?? ""
        let f = normalize(first.replacingOccurrences(of: "&", with: ""))
        return f == key
    }

    // MARK: Guardar

    /// Busca un gasto igual registrado hace poco (el atajo corrió dos veces por la misma compra).
    static func findDuplicate(in data: AppData, merchant: String, amount: Double, currency: String, date: Date) -> Subscription? {
        let key = normalize(merchant)
        return data.subscriptions.first { s in
            s.kind == .oneTime && s.paymentMethod == .applePay
                && normalize(s.name) == key
                && s.currency == currency
                && abs(s.amount - amount) < 0.005
                && abs(s.createdAt.timeIntervalSince(date)) < duplicateWindow
        }
    }

    /// Guarda el gasto ya pagado. `style` permite a la app poner el color e ícono de un servicio conocido.
    @discardableResult
    static func register(in data: inout AppData, amountText: String, merchant: String, card: String,
                         date: Date, category explicit: SubCategory? = nil,
                         style: ((inout Subscription) -> Void)? = nil) -> Outcome {
        guard let parsed = parseAmount(amountText) else { return .invalidAmount }
        if parsed.isRefund { return .refundIgnored }
        guard parsed.value > 0 else { return .invalidAmount }

        let name = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let cardName = card.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = name.isEmpty ? "Compra con Apple Pay" : name
        let currency = parsed.currency ?? data.settings.homeCurrency
        let value = (parsed.value * 100).rounded() / 100

        if let dup = findDuplicate(in: data, merchant: title, amount: value, currency: currency, date: date) {
            return .duplicate(dup.id)
        }

        let day = Calendar.current.startOfDay(for: date)
        var s = Subscription(name: title, amount: value, currency: currency, firstChargeDate: day)
        s.kind = .oneTime
        s.autoPay = true
        s.remindersEnabled = false
        let cat = explicit ?? category(for: title) ?? .shopping
        s.category = cat
        s.colorHex = cat.colorHex
        s.iconSymbol = cat.symbol
        s.paymentMethod = .applePay
        s.paymentLabel = cardName
        s.notes = autoNote
        s.createdAt = date
        s.payments = [PaymentRecord(date: date, dueDate: day, amount: value, currency: currency)]
        s.sortIndex = (data.subscriptions.map(\.sortIndex).max() ?? 0) + 1
        style?(&s)
        data.subscriptions.append(s)
        return .added(s.id)
    }
}
