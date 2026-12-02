import WidgetKit
import SwiftUI

// MARK: - Datos del widget

struct CuotaEntry: TimelineEntry {
    let date: Date
    let data: AppData
    var isSample: Bool = false

    var ledger: Ledger { Ledger(data: data, now: date) }
}

struct CuotaProvider: TimelineProvider {
    func placeholder(in context: Context) -> CuotaEntry {
        CuotaEntry(date: Date(), data: CuotaProvider.sample(), isSample: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (CuotaEntry) -> Void) {
        let d = SharedStore.load()
        if d.subscriptions.isEmpty && context.isPreview {
            completion(CuotaEntry(date: Date(), data: CuotaProvider.sample(), isSample: true))
        } else {
            completion(CuotaEntry(date: Date(), data: d))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CuotaEntry>) -> Void) {
        let d = SharedStore.load()
        let cal = Calendar.current
        let now = Date()
        var entries = [CuotaEntry(date: now, data: d)]
        var day = cal.startOfDay(for: now)
        for _ in 0..<4 {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            entries.append(CuotaEntry(date: day, data: d))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    static func sample() -> AppData {
        var data = AppData()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let currency = data.settings.homeCurrency
        func make(_ name: String, _ amount: Double, _ hex: String, _ days: Int) -> Subscription {
            var s = Subscription(name: name, amount: amount, currency: currency,
                                 firstChargeDate: cal.date(byAdding: .day, value: days, to: today) ?? today)
            s.colorHex = hex
            return s
        }
        data.subscriptions = [
            make("Netflix", 299, "#E50914", 2),
            make("Spotify", 129, "#1DB954", 6),
            make("iCloud+", 49, "#3693F3", 11),
            make("Xbox Game Pass", 299, "#107C10", 17)
        ]
        return data
    }
}

// MARK: - Piezas

private func money(_ v: Double, _ code: String, _ cents: Bool) -> String { Fmt.money(v, code, cents: cents) }

private func countdownText(_ date: Date, from now: Date) -> String {
    let d = Billing.daysUntil(date, from: now)
    if d < 0 { return "Vencido" }
    if d == 0 { return "Hoy" }
    if d == 1 { return "Mañana" }
    return "\(d) días"
}

struct EmptyWidgetView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "wallet.pass.fill").font(.title2)
            Text(SharedStore.isSharedWithWidget ? "Abre Cuota y agrega tus suscripciones" : "Abre Cuota para activar el widget")
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Próximo cobro

struct NextChargeView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CuotaEntry

    var body: some View {
        let ledger = entry.ledger
        let st = entry.data.settings
        let charges = ledger.nextCharges
        Group {
            if charges.isEmpty {
                EmptyWidgetView()
            } else {
                switch family {
                case .systemSmall: small(charges[0], st)
                case .systemMedium: medium(charges, ledger, st)
                case .systemLarge: large(charges, ledger, st)
                case .accessoryCircular: circular(charges[0])
                case .accessoryRectangular: rectangular(charges[0], st)
                case .accessoryInline: inline(charges[0], st)
                default: small(charges[0], st)
                }
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall, let first = charges.first {
                Palette.gradient(first.sub.colorHex)
            } else {
                Color(.systemBackground)
            }
        }
        .widgetURL(charges.first.map { URL(string: "cuota://sub/\($0.sub.id.uuidString)") } ?? URL(string: "cuota://home"))
    }

    private func small(_ c: Charge, _ st: AppSettings) -> some View {
        let fg = Palette.textColor(on: c.sub.colorHex)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                ServiceIconView(sub: c.sub, size: 34)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(fg.opacity(0.35), lineWidth: 1))
                Spacer()
                Text(countdownText(c.date, from: entry.date))
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(fg.opacity(0.2), in: Capsule())
            }
            Spacer(minLength: 0)
            Text(c.sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(money(c.amount, c.sub.currency, st.showCents))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(Fmt.shortDate(c.date)).font(.caption2.weight(.medium)).opacity(0.85)
        }
        .foregroundStyle(fg)
    }

    private func row(_ c: Charge, _ st: AppSettings) -> some View {
        Link(destination: URL(string: "cuota://sub/\(c.sub.id.uuidString)") ?? URL(fileURLWithPath: "/")) {
            HStack(spacing: 8) {
                ServiceIconView(sub: c.sub, size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(c.sub.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(countdownText(c.date, from: entry.date) + " · " + Fmt.shortDate(c.date))
                        .font(.caption2)
                        .foregroundStyle(Billing.daysUntil(c.date, from: entry.date) <= 1 ? Color.orange : Color.secondary)
                }
                Spacer(minLength: 4)
                Text(money(c.amount, c.sub.currency, st.showCents))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private func medium(_ charges: [Charge], _ ledger: Ledger, _ st: AppSettings) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Al mes").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(money(ledger.monthlyTotal, st.homeCurrency, false))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("Falta este mes").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text(money(ledger.remainingThisMonth, st.homeCurrency, false))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: st.accentHex))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(width: 104, alignment: .leading)
            VStack(alignment: .leading, spacing: 7) {
                ForEach(charges.prefix(3)) { c in row(c, st) }
                Spacer(minLength: 0)
            }
        }
    }

    private func large(_ charges: [Charge], _ ledger: Ledger, _ st: AppSettings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Gasto mensual").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(money(ledger.monthlyTotal, st.homeCurrency, st.showCents)).font(.title2.weight(.bold)).monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Te deben").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(money(ledger.owedToMe, st.homeCurrency, false)).font(.headline).monospacedDigit()
                }
            }
            SpendingBar(ledger: ledger).frame(height: 10)
            Divider()
            ForEach(charges.prefix(6)) { c in row(c, st) }
            Spacer(minLength: 0)
        }
    }

    private func circular(_ c: Charge) -> some View {
        let d = max(0, Billing.daysUntil(c.date, from: entry.date))
        let cycle = max(1, Billing.approxDays(c.sub))
        return Gauge(value: max(0, min(1, 1 - Double(d) / cycle))) {
            Text(Palette.monogram(c.sub.name))
        } currentValueLabel: {
            Text(d == 0 ? "Hoy" : "\(d)d").font(.system(size: 14, weight: .bold))
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private func rectangular(_ c: Charge, _ st: AppSettings) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(c.sub.name).font(.headline).lineLimit(1)
            Text(countdownText(c.date, from: entry.date) + " · " + Fmt.shortDate(c.date)).font(.caption)
            Text(money(c.amount, c.sub.currency, st.showCents)).font(.caption.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inline(_ c: Charge, _ st: AppSettings) -> some View {
        Text("\(c.sub.name) \(countdownText(c.date, from: entry.date).lowercased()) · \(money(c.amount, c.sub.currency, false))")
    }
}

/// Barra horizontal de colores con la proporción de cada servicio.
struct SpendingBar: View {
    let ledger: Ledger

    var body: some View {
        let items = ledger.recurringActive
            .map { ($0.colorHex, ledger.monthly($0)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        let total = max(items.reduce(0) { $0 + $1.1 }, 0.0001)
        GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(Array(items.prefix(10).enumerated()), id: \.offset) { _, item in
                    Rectangle()
                        .fill(Color(hex: item.0))
                        .frame(width: max(2, geo.size.width * CGFloat(item.1 / total) - 1.5))
                }
            }
            .clipShape(Capsule())
        }
    }
}

// MARK: - Gasto del mes

struct SpendingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CuotaEntry

    var body: some View {
        let ledger = entry.ledger
        let st = entry.data.settings
        Group {
            if ledger.recurringActive.isEmpty {
                EmptyWidgetView()
            } else if family == .systemMedium {
                HStack(spacing: 14) {
                    summary(ledger, st)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(ledger.byCategory.prefix(4).enumerated()), id: \.offset) { _, item in
                            HStack(spacing: 6) {
                                Circle().fill(Color(hex: item.0.colorHex)).frame(width: 8, height: 8)
                                Text(item.0.label).font(.caption2).lineLimit(1)
                                Spacer(minLength: 2)
                                Text(money(item.1, st.homeCurrency, false)).font(.caption2.weight(.semibold)).monospacedDigit()
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                summary(ledger, st)
            }
        }
        .containerBackground(for: .widget) { Color(.systemBackground) }
        .widgetURL(URL(string: "cuota://stats"))
    }

    private func summary(_ ledger: Ledger, _ st: AppSettings) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Este mes", systemImage: "chart.pie.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: st.accentHex))
            Text(money(ledger.thisMonthTotal, st.homeCurrency, false))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("≈ \(money(ledger.yearlyTotal, st.homeCurrency, false)) al año")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            SpendingBar(ledger: ledger).frame(height: 8)
            if let p = ledger.budgetProgress {
                Text("Presupuesto: \(p.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(p > 1 ? Color.red : Color.secondary)
            } else {
                Text("Faltan \(money(ledger.remainingThisMonth, st.homeCurrency, false))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Configuración

struct NextChargeWidget: Widget {
    let kind = "CuotaNextCharge"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CuotaProvider()) { entry in
            NextChargeView(entry: entry)
        }
        .configurationDisplayName("Próximos cobros")
        .description("Cuenta regresiva al siguiente cobro y lo que viene.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct SpendingWidget: Widget {
    let kind = "CuotaSpending"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CuotaProvider()) { entry in
            SpendingView(entry: entry)
        }
        .configurationDisplayName("Gasto del mes")
        .description("Cuánto llevas este mes y en qué se va.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct CuotaWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextChargeWidget()
        SpendingWidget()
    }
}
