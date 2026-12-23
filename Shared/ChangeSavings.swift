import Foundation

/// Un ajuste hecho a un gasto (monto o frecuencia) para gastar menos.
/// Se guarda el costo mensual de antes y de después, en la moneda del gasto.
struct ExpenseChange: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var oldMonthly: Double
    var newMonthly: Double
    var oldText: String
    var newText: String
    var note: String = ""
    /// Moneda de los montos (la que tenía el gasto al registrarlo).
    var currency: String = "MXN"
}

extension ExpenseChange {
    private enum Keys: String, CodingKey {
        case id, date, oldMonthly, newMonthly, oldText, newText, note, currency
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        self.init(date: c.value(.date, Date()), oldMonthly: c.value(.oldMonthly, 0.0),
                  newMonthly: c.value(.newMonthly, 0.0), oldText: c.value(.oldText, ""),
                  newText: c.value(.newText, ""))
        id = c.value(.id, id)
        note = c.value(.note, note)
        currency = c.value(.currency, currency)
    }
}

/// Un periodo en que el gasto estuvo en pausa y ya se reactivó.
struct PauseSpan: Codable, Hashable {
    var start: Date
    var end: Date
}

/// Cuánto se ha dejado de gastar gracias a los cambios y cancelaciones.
struct ChangeSavings {
    struct Item: Identifiable {
        let id: UUID
        let subID: UUID
        let name: String
        let start: Date
        let end: Date?
        /// Ahorro al mes en la moneda principal (negativo si ahora gastas más).
        let monthly: Double
        let detail: String
        let isCancellation: Bool
        var pauses: [PauseSpan] = []
    }

    struct Period: Identifiable {
        let start: Date
        let amount: Double
        var id: Date { start }
    }

    let items: [Item]
    let now: Date
    private var cal: Calendar { Calendar.current }
    static let daysPerMonth = 30.436875

    /// Costo mensual configurado de un gasto (para recibos variables, su promedio).
    static func monthlyAmount(_ s: Subscription) -> Double {
        s.kind == .oneTime ? 0 : Billing.typicalAmount(s) * Billing.monthlyFactor(s)
    }

    init(data: AppData, now: Date = Date()) {
        self.now = now
        let cal = Calendar.current
        let ledger = Ledger(data: data, now: now)
        var list: [Item] = []
        for s in data.subscriptions where s.kind != .oneTime {
            let stop: Date? = s.status == .paused ? s.pausedDate.map { cal.startOfDay(for: $0) } : nil
            for c in s.changes {
                list.append(Item(id: c.id, subID: s.id, name: s.name, start: cal.startOfDay(for: c.date), end: stop,
                                 monthly: ledger.toHome(c.oldMonthly - c.newMonthly, c.currency),
                                 detail: "\(c.oldText) → \(c.newText)" + (c.note.isEmpty ? "" : " · \(c.note)"),
                                 isCancellation: false, pauses: s.pauses))
            }
            if s.status == .cancelled, let d = s.cancelledDate {
                list.append(Item(id: s.id, subID: s.id, name: s.name, start: cal.startOfDay(for: d), end: nil,
                                 monthly: ledger.toHome(Billing.monthlyCost(s, onlyMine: data.settings.countOnlyMyShare), s.currency),
                                 detail: "Cancelado", isCancellation: true))
            }
        }
        items = list.sorted { $0.start > $1.start }
    }

    private func isRunning(_ i: Item) -> Bool { i.start <= now && (i.end.map { $0 > now } ?? true) }

    /// Lo que ahorras cada mes con los cambios vigentes hoy.
    var monthlyRate: Double { items.filter(isRunning).reduce(0) { $0 + $1.monthly } }
    var yearlyRate: Double { monthlyRate * 12 }

    /// Ahorro acumulado de un cambio entre dos fechas (nunca más allá de hoy).
    func saved(_ item: Item, from a: Date? = nil, to b: Date? = nil) -> Double {
        let today = cal.startOfDay(for: now)
        let lower = max(item.start, a ?? item.start)
        let upper = min(min(item.end ?? today, b ?? today), today)
        guard upper > lower else { return 0 }
        var days = cal.dateComponents([.day], from: lower, to: upper).day ?? 0
        for p in item.pauses {
            let from = max(lower, cal.startOfDay(for: p.start))
            let until = min(upper, cal.startOfDay(for: p.end))
            if until > from { days -= cal.dateComponents([.day], from: from, to: until).day ?? 0 }
        }
        return item.monthly * Double(days) / ChangeSavings.daysPerMonth
    }

    var total: Double { items.reduce(0) { $0 + saved($1) } }

    var months: [Period] { periods(.month) }
    var years: [Period] { periods(.year) }

    /// Un renglón por mes o año desde el primer cambio hasta hoy.
    private func periods(_ unit: Calendar.Component) -> [Period] {
        guard let first = items.map(\.start).min() else { return [] }
        let parts: Set<Calendar.Component> = unit == .year ? [.year] : [.year, .month]
        var start = cal.date(from: cal.dateComponents(parts, from: first)) ?? first
        var out: [Period] = []
        while start <= now, out.count < 600, let next = cal.date(byAdding: unit, value: 1, to: start) {
            out.append(Period(start: start, amount: items.reduce(0) { $0 + saved($1, from: start, to: next) }))
            start = next
        }
        return out
    }
}
