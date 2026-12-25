import Foundation

/// Motor de fechas: calcula próximos cobros, historial estimado y costos normalizados.
enum Billing {
    static var cal: Calendar { Calendar.current }

    static func dayKey(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(fromKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func sameDay(_ a: Date, _ b: Date) -> Bool { cal.isDate(a, inSameDayAs: b) }

    static func daysUntil(_ date: Date, from: Date = Date()) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: date)).day ?? 0
    }

    /// Duración aproximada del ciclo en días (sirve para estimaciones, no para fechas exactas).
    static func approxDays(_ s: Subscription) -> Double {
        let n = Double(max(1, s.cycleCount))
        switch s.cycleUnit {
        case .day: return n
        case .week: return 7 * n
        case .month: return 30.436875 * n
        case .year: return 365.2425 * n
        }
    }

    /// Cobros por mes de un ciclo (mensual = 1, anual = 1/12, semanal ≈ 4.35).
    static func monthlyFactor(_ s: Subscription) -> Double {
        let n = Double(max(1, s.cycleCount))
        switch s.cycleUnit {
        case .day: return 30.436875 / n
        case .week: return 30.436875 / (7 * n)
        case .month: return 1 / n
        case .year: return 1 / (12 * n)
        }
    }

    /// El n-ésimo cobro contando desde la fecha de referencia.
    /// Se calcula siempre desde el ancla para que un 31 no se vuelva 28 para siempre.
    static func occurrence(_ s: Subscription, index n: Int) -> Date? {
        let anchor = cal.startOfDay(for: s.firstChargeDate)
        let count = max(1, s.cycleCount)
        switch s.cycleUnit {
        case .day: return cal.date(byAdding: .day, value: n * count, to: anchor)
        case .week: return cal.date(byAdding: .day, value: n * count * 7, to: anchor)
        case .month: return cal.date(byAdding: .month, value: n * count, to: anchor)
        case .year: return cal.date(byAdding: .year, value: n * count, to: anchor)
        }
    }

    /// Último día en que puede existir un cobro.
    static func cutoff(_ s: Subscription) -> Date? {
        var limits: [Date] = []
        if let e = s.endDate { limits.append(cal.startOfDay(for: e)) }
        if s.status == .cancelled { limits.append(cal.startOfDay(for: s.cancelledDate ?? Date())) }
        if s.status == .paused { limits.append(cal.startOfDay(for: s.pausedDate ?? Date())) }
        return limits.min()
    }

    /// Todos los cobros entre `start` (incluido) y `end` (excluido).
    static func occurrences(_ s: Subscription, from start: Date, to end: Date) -> [Date] {
        let anchor = cal.startOfDay(for: s.firstChargeDate)
        let limit = cutoff(s)
        if s.kind == .oneTime {
            guard anchor >= start, anchor < end else { return [] }
            if let l = limit, anchor > l { return [] }
            return [anchor]
        }
        var n = 0
        if start > anchor {
            let days = start.timeIntervalSince(anchor) / 86_400
            n = max(0, Int(days / approxDays(s)) - 2)
        }
        var result: [Date] = []
        var safety = 0
        while safety < 6000, let d = occurrence(s, index: n) {
            safety += 1
            if d >= end { break }
            if let l = limit, d > l { break }
            if d >= start { result.append(d) }
            n += 1
        }
        return result
    }

    static func nextCharge(_ s: Subscription, from date: Date = Date()) -> Date? {
        guard s.status == .active else { return nil }
        let today = cal.startOfDay(for: date)
        let anchor = cal.startOfDay(for: s.firstChargeDate)
        if s.kind == .oneTime {
            if isPaid(s, on: anchor) || (s.autoPay && anchor < today) { return nil }
            return anchor
        }
        let base = max(today, anchor)
        let far = cal.date(byAdding: .day, value: Int(approxDays(s) * 2) + 3, to: base) ?? base
        return occurrences(s, from: today, to: far).first
    }

    static func previousCharge(_ s: Subscription, before date: Date = Date()) -> Date? {
        let today = cal.startOfDay(for: date)
        let back = cal.date(byAdding: .day, value: -(Int(approxDays(s) * 2) + 3), to: today) ?? today
        return occurrences(s, from: back, to: today).last
    }

    static func upcoming(_ s: Subscription, count: Int, from date: Date = Date()) -> [Date] {
        guard s.status == .active else { return [] }
        let today = cal.startOfDay(for: date)
        let base = max(today, cal.startOfDay(for: s.firstChargeDate))
        let span = Int(approxDays(s) * Double(count + 1)) + 3
        let far = cal.date(byAdding: .day, value: span, to: base) ?? base
        return Array(occurrences(s, from: today, to: far).prefix(count))
    }

    static func isPaid(_ s: Subscription, on date: Date) -> Bool {
        s.payments.contains { sameDay($0.dueDate, date) }
    }

    enum ChargeState { case paid, overdue, past, pending }

    /// Cómo va un cobro concreto. Los automáticos que ya pasaron cuentan como pagados.
    static func state(_ s: Subscription, on date: Date, now: Date = Date()) -> ChargeState {
        if isPaid(s, on: date) { return .paid }
        let today = cal.startOfDay(for: now)
        if date >= today { return .pending }
        if s.autoPay { return .paid }
        // Lo anterior a cuando capturaste el gasto no se marca como vencido.
        let counts = date >= cal.startOfDay(for: s.createdAt) || sameDay(date, s.firstChargeDate)
        return counts ? .overdue : .past
    }

    struct Due: Hashable {
        let date: Date
        let overdue: Bool
    }

    /// Lo que toca pagar ahora: un cobro vencido sin pagar (pagos manuales) o el siguiente.
    static func due(_ s: Subscription, now: Date = Date()) -> Due? {
        guard s.status == .active else { return nil }
        let today = cal.startOfDay(for: now)
        if s.kind == .oneTime {
            let a = cal.startOfDay(for: s.firstChargeDate)
            if isPaid(s, on: a) || (s.autoPay && a < today) { return nil }
            return Due(date: a, overdue: a < today)
        }
        if !s.autoPay, let prev = previousCharge(s, before: now) {
            let created = cal.startOfDay(for: s.createdAt)
            let anchor = cal.startOfDay(for: s.firstChargeDate)
            if (prev >= created || sameDay(prev, anchor)) && !isPaid(s, on: prev) {
                return Due(date: prev, overdue: true)
            }
        }
        guard let next = nextCharge(s, from: now) else { return nil }
        return Due(date: next, overdue: false)
    }

    /// Precio vigente en una fecha, usando el historial de cambios.
    static func price(_ s: Subscription, at date: Date) -> Double {
        let changes = s.priceHistory.sorted { $0.date < $1.date }
        guard let first = changes.first, let last = changes.last else { return s.amount }
        if date >= last.date { return s.amount }
        if date < first.date { return first.oldAmount }
        var value = first.newAmount
        for ch in changes where ch.date <= date { value = ch.newAmount }
        return value
    }

    /// Monto típico: para recibos variables es el promedio de los últimos 3 pagos.
    static func typicalAmount(_ s: Subscription) -> Double {
        guard s.isVariable else { return s.amount }
        // Después de un cambio, los pagos anteriores ya no representan lo que gastas.
        let since = s.averageSince.map { cal.startOfDay(for: $0) }
        let valid = s.payments.filter { p in since.map { p.date >= $0 } ?? true }
        guard !valid.isEmpty else { return s.amount }
        let last = valid.sorted { $0.dueDate > $1.dueDate }.prefix(3)
        return last.reduce(0) { $0 + $1.amount } / Double(last.count)
    }

    /// Monto de un cobro concreto: el pagado si lo registraste, si no el precio de esa fecha.
    static func chargeAmount(_ s: Subscription, on date: Date) -> Double {
        if let p = s.payments.first(where: { sameDay($0.dueDate, date) }) { return p.amount }
        if s.isVariable { return typicalAmount(s) }
        return price(s, at: date)
    }

    static func monthlyCost(_ s: Subscription, onlyMine: Bool) -> Double {
        guard s.kind != .oneTime else { return 0 }
        var base = typicalAmount(s)
        if onlyMine && s.isShared { base = max(0, base - s.othersShare) }
        return base * monthlyFactor(s)
    }

    /// Clave del periodo actual para pagos compartidos: el último cobro ya ocurrido (o el próximo).
    static func currentPeriod(_ s: Subscription, now: Date = Date()) -> Date? {
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
        return previousCharge(s, before: tomorrow) ?? nextCharge(s, from: now)
    }

    static func recentPeriods(_ s: Subscription, count: Int, now: Date = Date()) -> [Date] {
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
        let span = Int(approxDays(s) * Double(count + 1)) + 3
        let back = cal.date(byAdding: .day, value: -span, to: tomorrow) ?? tomorrow
        let past = occurrences(s, from: back, to: tomorrow).suffix(count)
        if past.isEmpty, let next = nextCharge(s, from: now) { return [next] }
        return Array(past.reversed())
    }
}

// MARK: - Cuentas en la moneda principal

struct Charge: Identifiable, Hashable {
    var id: String { sub.id.uuidString + Billing.dayKey(date) }
    let sub: Subscription
    let date: Date
    let amount: Double
    let homeAmount: Double
}

struct Ledger {
    let data: AppData
    var now: Date = Date()

    var settings: AppSettings { data.settings }
    var home: String { data.settings.homeCurrency }
    var onlyMine: Bool { data.settings.countOnlyMyShare }

    func toHome(_ amount: Double, _ currency: String) -> Double {
        data.rates.convert(amount, from: currency, to: home) ?? amount
    }

    func canConvert(_ currency: String) -> Bool {
        data.rates.convert(1, from: currency, to: home) != nil
    }

    /// Monedas usadas que no se pueden convertir (falta descargar tipos de cambio).
    var unconvertibleCurrencies: [String] {
        Array(Set(data.subscriptions.map(\.currency))).filter { !canConvert($0) }.sorted()
    }

    var active: [Subscription] { data.subscriptions.filter { $0.status == .active } }
    var recurringActive: [Subscription] { active.filter { $0.kind != .oneTime } }

    func monthly(_ s: Subscription) -> Double {
        toHome(Billing.monthlyCost(s, onlyMine: onlyMine), s.currency)
    }

    var monthlyTotal: Double { recurringActive.reduce(0) { $0 + monthly($1) } }
    var yearlyTotal: Double { monthlyTotal * 12 }
    var dailyAverage: Double { yearlyTotal / 365.2425 }

    func charges(from start: Date, to end: Date, includeInactive: Bool = false) -> [Charge] {
        let subs = includeInactive ? data.subscriptions : active
        var out: [Charge] = []
        for s in subs {
            for d in Billing.occurrences(s, from: start, to: end) {
                var amt = Billing.chargeAmount(s, on: d)
                if onlyMine && s.isShared { amt = max(0, amt - s.othersShare) }
                out.append(Charge(sub: s, date: d, amount: amt, homeAmount: toHome(amt, s.currency)))
            }
        }
        return out.sorted { $0.date < $1.date }
    }

    var monthRange: (Date, Date) {
        let cal = Billing.cal
        let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let end = cal.date(byAdding: .month, value: 1, to: start) ?? now
        return (start, end)
    }

    var thisMonthCharges: [Charge] { charges(from: monthRange.0, to: monthRange.1) }
    var thisMonthTotal: Double { thisMonthCharges.reduce(0) { $0 + $1.homeAmount } }

    var remainingThisMonth: Double {
        let today = Billing.cal.startOfDay(for: now)
        return thisMonthCharges
            .filter { $0.date >= today && !Billing.isPaid($0.sub, on: $0.date) }
            .reduce(0) { $0 + $1.homeAmount }
    }

    /// El siguiente cobro SIN pagar de cada gasto activo (si ya pagaste uno, sigue el que viene).
    var pendingCharges: [Charge] {
        var list: [Charge] = []
        for s in active {
            guard let due = Billing.due(s, now: now) else { continue }
            var date = due.date
            if Billing.isPaid(s, on: date) {
                guard let next = Billing.upcoming(s, count: 24, from: now).first(where: { !Billing.isPaid(s, on: $0) })
                else { continue }
                date = next
            }
            var amt = Billing.chargeAmount(s, on: date)
            if onlyMine && s.isShared { amt = max(0, amt - s.othersShare) }
            list.append(Charge(sub: s, date: date, amount: amt, homeAmount: toHome(amt, s.currency)))
        }
        return list.sorted { $0.date == $1.date ? $0.sub.name < $1.sub.name : $0.date < $1.date }
    }

    /// Lo que las personas con las que compartes te deben en el periodo actual.
    var owedToMe: Double {
        var total = 0.0
        for s in active where s.isShared {
            guard let period = Billing.currentPeriod(s, now: now) else { continue }
            let key = Billing.dayKey(period)
            for m in s.members where !m.paidPeriods.contains(key) {
                total += toHome(m.share, s.currency)
            }
        }
        return total
    }

    /// Lo que te ahorras al año por lo que cancelaste.
    var savedPerYear: Double {
        data.subscriptions.filter { $0.status == .cancelled && $0.kind != .oneTime }
            .reduce(0) { $0 + toHome(Billing.monthlyCost($1, onlyMine: onlyMine), $1.currency) * 12 }
    }

    /// Lo ahorrado desde cada cancelación hasta hoy.
    var savedSoFar: Double {
        var total = 0.0
        for s in data.subscriptions where s.status == .cancelled && s.kind != .oneTime {
            guard let c = s.cancelledDate else { continue }
            let months = max(0, now.timeIntervalSince(c) / (86_400 * 30.436875))
            total += toHome(Billing.monthlyCost(s, onlyMine: onlyMine), s.currency) * months
        }
        return total
    }

    /// Lo que podrías ahorrar al año si cancelas lo que casi no usas o usas solo a veces.
    var potentialSavingsPerYear: Double { lowUsagePerYear + mediumUsagePerYear }

    var lowUsagePerYear: Double {
        recurringActive.filter { $0.usage == .low }.reduce(0) { $0 + monthly($1) * 12 }
    }

    var mediumUsagePerYear: Double {
        recurringActive.filter { $0.usage == .medium }.reduce(0) { $0 + monthly($1) * 12 }
    }

    /// Lo que recuperas al año por compartir planes.
    var sharedRecoveryPerYear: Double {
        recurringActive.filter(\.isShared).reduce(0) {
            $0 + toHome($1.othersShare * Billing.monthlyFactor($1), $1.currency) * 12
        }
    }

    var overdue: [Subscription] {
        active.filter { Billing.due($0, now: now)?.overdue == true }
    }

    var trials: [Subscription] { active.filter(\.trialIsRunning) }

    var nextCharges: [Charge] {
        var list: [Charge] = []
        for s in active {
            guard let d = Billing.due(s, now: now) else { continue }
            var amt = Billing.chargeAmount(s, on: d.date)
            if onlyMine && s.isShared { amt = max(0, amt - s.othersShare) }
            list.append(Charge(sub: s, date: d.date, amount: amt, homeAmount: toHome(amt, s.currency)))
        }
        return list.sorted { $0.date < $1.date }
    }

    var budgetProgress: Double? {
        guard settings.monthlyBudget > 0 else { return nil }
        return thisMonthTotal / settings.monthlyBudget
    }

    /// Gasto agrupado por categoría (mensual, en moneda principal).
    var byCategory: [(SubCategory, Double)] {
        var dict: [SubCategory: Double] = [:]
        for s in recurringActive { dict[s.category, default: 0] += monthly(s) }
        return dict.map { ($0.key, $0.value) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
    }
}

// MARK: - Formato

enum Fmt {
    /// Modo privado: oculta los montos en toda la app y en los widgets.
    static var hideAmounts = false

    static func money(_ value: Double, _ code: String, cents: Bool = true) -> String {
        if hideAmounts { return "$ •••" }
        let digits = cents ? 2 : 0
        return value.formatted(.currency(code: code).precision(.fractionLength(digits)))
    }

    static func relativeDay(_ date: Date, from now: Date = Date()) -> String {
        let d = Billing.daysUntil(date, from: now)
        switch d {
        case 0: return "Hoy"
        case 1: return "Mañana"
        case -1: return "Ayer"
        case let x where x > 1: return "En \(x) días"
        default: return "Hace \(-d) días"
        }
    }

    /// "en 3 días", "en 5 semanas", "en 2 meses".
    static func relativeLong(_ date: Date, from now: Date = Date()) -> String {
        let d = Billing.daysUntil(date, from: now)
        if d < 0 { return "Vencido" }
        if d == 0 { return "Cobra hoy" }
        if d == 1 { return "Cobra mañana" }
        if d < 14 { return "Cobra en \(d) días" }
        if d < 60 { return "Cobra en \(d / 7) semanas" }
        return "Cobra en \(d / 30) meses"
    }

    static func shortDate(_ date: Date) -> String {
        if Billing.cal.isDate(date, equalTo: Date(), toGranularity: .year) {
            return date.formatted(.dateTime.day().month(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    static func longDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }

    static func monthTitle(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year()).capitalized
    }
}
