import WidgetKit
import SwiftUI
import AppIntents

// Widgets D3, E3, F2, I1, H1 y H5 del lienzo de propuestas.

private let dark = Color(red: 0.09, green: 0.09, blue: 0.10)

private func dayLabel(_ date: Date, from now: Date) -> String {
    let d = Billing.daysUntil(date, from: now)
    if d < 0 { return "Vencido" }
    if d == 0 { return "Hoy" }
    if d == 1 { return "Mañana" }
    if d < 7 { return date.formatted(.dateTime.weekday(.abbreviated).day()).capitalizedFirst }
    return date.formatted(.dateTime.day().month(.abbreviated))
}

private func link(_ s: Subscription) -> URL {
    URL(string: "cuota://sub/\(s.id.uuidString)") ?? URL(fileURLWithPath: "/")
}

private func amount(_ c: Charge, _ st: AppSettings) -> String {
    (c.sub.isVariable ? "≈" : "") + Fmt.money(c.amount, c.sub.currency, cents: st.showCents && c.amount != c.amount.rounded())
}

/// "$1.3k": para los círculos de la pantalla bloqueada.
private func compact(_ v: Double) -> String {
    if Fmt.hideAmounts { return "•••" }
    let value = max(0, v)
    if value < 1000 { return "$\(Int(value.rounded()))" }
    let k = String(format: value < 100_000 ? "%.1f" : "%.0f", value / 1000)
    return "$" + (k.hasSuffix(".0") ? String(k.dropLast(2)) : k) + "k"
}

/// Todos los cobros sin pagar desde hoy hasta `end`, más los vencidos.
private func unpaid(_ entry: CuotaEntry, until end: Date) -> [Charge] {
    let today = Billing.cal.startOfDay(for: entry.date)
    let late = entry.upcoming.filter { $0.date < today }
    let coming = entry.ledger.charges(from: today, to: end)
        .filter { !Billing.isPaid($0.sub, on: $0.date) }
    return (late + coming).sorted { $0.date == $1.date ? $0.sub.name < $1.sub.name : $0.date < $1.date }
}

private func days(_ n: Int, after date: Date) -> Date {
    Billing.cal.date(byAdding: .day, value: n, to: Billing.cal.startOfDay(for: date)) ?? date
}

// MARK: - D3 · Por pagar en 7 días

struct WeekDueView: View {
    let entry: CuotaEntry

    var body: some View {
        let st = entry.settings
        let list = unpaid(entry, until: days(7, after: entry.date))
        let total = list.reduce(0) { $0 + $1.homeAmount }
        let shown = list.count > 3 ? 2 : list.count

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Por pagar en 7 días").font(.caption2.weight(.semibold)).opacity(0.7)
                    Text(Fmt.money(total, st.homeCurrency, cents: st.showCents))
                        .font(.title3.weight(.heavy)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    if list.isEmpty {
                        Text("Nada pendiente 🎉").font(.caption.weight(.semibold))
                    }
                    ForEach(list.prefix(shown)) { c in
                        HStack(spacing: 4) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.sub.name).font(.caption.weight(.semibold)).lineLimit(1)
                                Text(dayLabel(c.date, from: entry.date)).font(.caption2).opacity(0.65)
                            }
                            Spacer(minLength: 2)
                            Text(amount(c, st)).font(.caption.weight(.bold)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    if list.count > shown {
                        Text("+\(list.count - shown) más").font(.caption2.weight(.bold)).opacity(0.6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { dark }
    }
}

// MARK: - E3 · Pagar desde el widget

struct PayView: View {
    let entry: CuotaEntry

    var body: some View {
        let list = Array(entry.upcoming.prefix(2))

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else if list.isEmpty {
                EmptyWidgetView(text: "Todo pagado 🎉")
            } else {
                VStack(spacing: 8) {
                    ForEach(list) { c in
                        Link(destination: link(c.sub)) {
                            HStack {
                                Text("\(c.sub.name) · \(dayLabel(c.date, from: entry.date))")
                                    .font(.subheadline.weight(.bold)).lineLimit(1)
                                Spacer(minLength: 6)
                                Text(amount(c, entry.settings)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                            payButton(c, main: i == 0)
                        }
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { dark }
    }

    @ViewBuilder private func payButton(_ c: Charge, main: Bool) -> some View {
        let label = Text(c.sub.isVariable ? "Anotar \(c.sub.name)" : "✓ Pagar \(c.sub.name)")
            .font(.caption.weight(.heavy))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(main ? Color.green.opacity(0.75) : Color.white.opacity(0.16), in: Capsule())
        // Los recibos variables abren la app para escribir el monto real.
        if c.sub.isVariable {
            Link(destination: link(c.sub)) { label }
        } else {
            Button(intent: MarkPaidIntent(subID: c.sub.id.uuidString, due: Billing.dayKey(c.date))) { label }
                .buttonStyle(.plain)
        }
    }
}

// MARK: - F2 · Próximos 7 días

struct WeekView: View {
    let entry: CuotaEntry

    private struct Day: Identifiable {
        let date: Date
        let charges: [Charge]
        var id: Date { date }
    }

    var body: some View {
        let st = entry.settings
        let today = Billing.cal.startOfDay(for: entry.date)
        let list = unpaid(entry, until: days(7, after: entry.date))
        // Lo vencido se muestra junto con hoy.
        let rows = (0..<7).map { n -> Day in
            let d = days(n, after: today)
            return Day(date: d, charges: list.filter { Billing.sameDay($0.date, d) || (n == 0 && $0.date < today) })
        }

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Próximos 7 días").font(.headline.weight(.heavy))
                    ForEach(rows) { day in
                        HStack(spacing: 6) {
                            Text(day.date.formatted(.dateTime.weekday(.abbreviated).day()).capitalizedFirst)
                                .font(.caption).opacity(0.65)
                                .frame(width: 56, alignment: .leading)
                            Text(day.charges.isEmpty ? "—" : day.charges.map { $0.sub.name }.joined(separator: ", "))
                                .font(.subheadline.weight(day.charges.isEmpty ? .regular : .bold))
                                .foregroundStyle(day.charges.contains { $0.date < today } ? Color.orange : Color.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if !day.charges.isEmpty {
                                Text(Fmt.money(day.charges.reduce(0) { $0 + $1.homeAmount }, st.homeCurrency, cents: st.showCents))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                    Divider().overlay(Color.white.opacity(0.25))
                    HStack {
                        Text("Total")
                        Spacer()
                        Text(Fmt.money(list.reduce(0) { $0 + $1.homeAmount }, st.homeCurrency, cents: st.showCents)).monospacedDigit()
                    }
                    .font(.subheadline.weight(.bold))
                    .padding(.top, 6)
                }
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { dark }
        .widgetURL(URL(string: "cuota://calendar"))
    }
}

// MARK: - I1 · Los 3 próximos (pantalla bloqueada)

struct LockThreeView: View {
    let entry: CuotaEntry

    var body: some View {
        let list = entry.upcoming
        let shown = Array(list.prefix(3))
        let monthEnd = entry.ledger.monthRange.1
        // Cuántos cobros de este mes quedan además de los que se ven.
        let more = max(0, unpaid(entry, until: monthEnd).count - shown.filter { $0.date < monthEnd }.count)

        Group {
            if shown.isEmpty {
                Text("✓ Todo pagado").font(.headline)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { c in
                        HStack(spacing: 4) {
                            Text(c.sub.name).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(dayLabel(c.date, from: entry.date)).opacity(0.8).lineLimit(1)
                            Text(amount(c, entry.settings)).bold().monospacedDigit().lineLimit(1)
                        }
                    }
                    if more > 0 {
                        Text("+\(more) \(more == 1 ? "cobro más" : "cobros más") este mes")
                            .bold()
                            .frame(maxWidth: .infinity)
                    }
                }
                .font(.caption2)
                .minimumScaleFactor(0.8)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: - Anillos de la pantalla bloqueada (H1 y H5)

private struct LockRing: View {
    let progress: Double
    let top: String
    let value: String
    let bottom: String

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.25), lineWidth: 6)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: -1) {
                Text(top).font(.system(size: 9))
                Text(value).font(.system(size: 15, weight: .heavy))
                Text(bottom).font(.system(size: 9))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 8)
        }
        .padding(3)
    }
}

struct LockRemainingView: View {
    let entry: CuotaEntry

    var body: some View {
        let ledger = entry.ledger
        let left = ledger.remainingThisMonth
        let total = ledger.thisMonthTotal
        LockRing(progress: total > 0 ? left / total : 0, top: "Falta", value: compact(left), bottom: "este mes")
            .containerBackground(for: .widget) { Color.clear }
    }
}

struct LockGoalView: View {
    let entry: CuotaEntry

    var body: some View {
        let savings = entry.data.savings
        let balance = savings.balance()
        let goals = savings.goals.filter { $0.target > 0 }.sorted { $0.deadline < $1.deadline }
        // La meta más próxima sin cumplir; si ya se cumplieron todas, la última.
        let goal = goals.first { $0.target > balance } ?? goals.last

        Group {
            if let g = goal {
                let left = g.target - balance
                LockRing(progress: balance / g.target,
                         top: left > 0 ? "Faltan" : "Meta",
                         value: left > 0 ? compact(left) : "✓",
                         bottom: left > 0 ? "para meta" : "cumplida")
            } else {
                LockRing(progress: 0, top: "Crea", value: "meta", bottom: "de ahorro")
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: - Registro

private func widget<V: View>(_ kind: String, _ name: String, _ text: String, _ family: WidgetFamily,
                             @ViewBuilder _ view: @escaping (CuotaEntry) -> V) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: StaticProvider(), content: view)
        .configurationDisplayName(name)
        .description(text)
        .supportedFamilies([family])
}

struct WeekDueWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaD3", "D3 · Por pagar en 7 días", "Lo que toca pagar esta semana.", .systemSmall) { WeekDueView(entry: $0) }
    }
}

struct PayWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaE3", "E3 · Pagar desde el widget", "Marca como pagados tus dos próximos cobros.", .systemMedium) { PayView(entry: $0) }
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaF2", "F2 · Semana que viene", "Tus cobros de los próximos 7 días.", .systemLarge) { WeekView(entry: $0) }
    }
}

struct LockThreeWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaI1", "I1 · Los 3 próximos", "Con fecha, monto y cuántos quedan en el mes.", .accessoryRectangular) { LockThreeView(entry: $0) }
    }
}

struct LockRemainingWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaH1", "H1 · Falta este mes", "Anillo con lo que te falta pagar este mes.", .accessoryCircular) { LockRemainingView(entry: $0) }
    }
}

struct LockGoalWidget: Widget {
    var body: some WidgetConfiguration {
        widget("CuotaH5", "H5 · Meta de ahorro", "Cuánto te falta para tu meta.", .accessoryCircular) { LockGoalView(entry: $0) }
    }
}

struct SelectedWidgets: WidgetBundle {
    var body: some Widget {
        WeekDueWidget()
        PayWidget()
        WeekWidget()
        LockThreeWidget()
        LockRemainingWidget()
        LockGoalWidget()
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
