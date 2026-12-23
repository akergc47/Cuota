import WidgetKit
import SwiftUI
import UIKit

// MARK: - Piezas comunes

private let darkBackground = Color(red: 0.09, green: 0.09, blue: 0.10)

private func dayText(_ date: Date, from now: Date) -> String {
    let d = Billing.daysUntil(date, from: now)
    if d < 0 { return "Vencido" }
    if d == 0 { return "Hoy" }
    if d == 1 { return "Mañana" }
    return "En \(d) días"
}

private func weekdayText(_ date: Date) -> String {
    date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
}

private func amountText(_ c: Charge, _ st: AppSettings) -> String {
    (c.sub.isVariable ? "≈ " : "") + Fmt.money(c.amount, c.sub.currency, cents: st.showCents)
}

private func homeMoney(_ v: Double, _ st: AppSettings) -> String {
    Fmt.money(v, st.homeCurrency, cents: st.showCents)
}

private func link(_ s: Subscription) -> URL {
    URL(string: "cuota://sub/\(s.id.uuidString)") ?? URL(fileURLWithPath: "/")
}

/// La figura 3D que dejó la app; si aún no existe, las iniciales.
private struct WidgetIcon: View {
    let sub: Subscription
    var size: CGFloat

    var body: some View {
        if let data = try? Data(contentsOf: SharedStore.iconURL(sub.id)), let img = UIImage(data: data) {
            fullColor(Image(uiImage: img).resizable())
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Text(sub.iconEmoji.isEmpty ? Palette.monogram(sub.name) : sub.iconEmoji)
                .font(.system(size: size * 0.4, weight: .heavy, design: .rounded))
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        }
    }

    /// En la pantalla de inicio con tinte o transparente, conserva los colores de la imagen.
    @ViewBuilder private func fullColor(_ image: Image) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            image.widgetAccentedRenderingMode(.fullColor)
        } else {
            image
        }
        #else
        image
        #endif
    }
}

/// Barra de gasto. Cada tramo baja de intensidad para distinguirse aun sin color.
private struct ShareBar: View {
    let items: [(sub: Subscription, value: Double)]
    let total: Double

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(items.prefix(6).enumerated()), id: \.element.sub.id) { i, item in
                    Rectangle()
                        .fill(Color(hex: item.sub.colorHex).opacity(1 - Double(i) * 0.12))
                        .frame(width: max(2, geo.size.width * CGFloat(item.value / total) - 2))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(Capsule())
        }
    }
}

private func spending(_ ledger: Ledger) -> [(sub: Subscription, value: Double)] {
    ledger.recurringActive
        .map { (sub: $0, value: ledger.monthly($0)) }
        .filter { $0.value > 0 }
        .sorted { $0.value > $1.value }
}

// MARK: - A1 · Próximo cobro

struct NextChargeView: View {
    let entry: CuotaEntry

    var body: some View {
        let st = entry.settings
        let list = entry.upcoming
        let first = list.first
        let sameDay = first.map { f in list.filter { Billing.sameDay($0.date, f.date) } } ?? []

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else if let c = first {
                if sameDay.count == 1 {
                    single(c, st)
                } else {
                    several(sameDay, st)
                }
            } else {
                EmptyWidgetView(text: "Todo pagado 🎉")
            }
        }
        .containerBackground(for: .widget) {
            if sameDay.count == 1, let c = first {
                Palette.gradient(c.sub.colorHex)
            } else {
                darkBackground
            }
        }
        .widgetURL(first.map { link($0.sub) })
    }

    private func single(_ c: Charge, _ st: AppSettings) -> some View {
        let fg = Palette.textColor(on: c.sub.colorHex)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                WidgetIcon(sub: c.sub, size: 56)
                Spacer(minLength: 4)
                Text(dayText(c.date, from: entry.date))
                    .font(.caption2.weight(.heavy))
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(fg.opacity(0.2), in: Capsule())
            }
            Spacer(minLength: 0)
            Text(c.sub.name).font(.subheadline.weight(.bold)).lineLimit(1)
            Text(amountText(c, st))
                .font(.title3.weight(.heavy)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("Pagar: \(weekdayText(c.date))").font(.caption2.weight(.medium)).opacity(0.85).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(fg)
    }

    /// Varios cobros el mismo día: solo nombre, cantidad y día, sin logos.
    private func several(_ charges: [Charge], _ st: AppSettings) -> some View {
        let shown = charges.count > 3 ? 2 : charges.count
        return VStack(alignment: .leading, spacing: 5) {
            Text("\(dayText(charges[0].date, from: entry.date)) · \(weekdayText(charges[0].date))")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.orange)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ForEach(charges.prefix(shown)) { c in
                VStack(alignment: .leading, spacing: 0) {
                    Text(c.sub.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(amountText(c, st))
                        .font((charges.count > 2 ? Font.footnote : Font.title3).weight(.heavy))
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            if charges.count > shown {
                Text("+\(charges.count - shown) más ese día").font(.caption2.weight(.semibold)).opacity(0.7)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }
}

// MARK: - A2 · Gasto del mes

struct MonthSpendView: View {
    let entry: CuotaEntry

    var body: some View {
        let st = entry.settings
        let ledger = entry.ledger
        let items = spending(ledger)
        let total = max(items.reduce(0) { $0 + $1.value }, 0.0001)

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Gasto mensual").font(.caption.weight(.semibold)).opacity(0.7)
                    Text(homeMoney(ledger.monthlyTotal, st))
                        .font(.title2.weight(.heavy)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    ShareBar(items: items, total: total).frame(height: 10)
                    if let top = items.first {
                        Text("\(top.sub.name) es el \((top.value / total).formatted(.percent.precision(.fractionLength(0))))")
                            .font(.caption2).opacity(0.75).lineLimit(1)
                    }
                    Text("Falta este mes: \(homeMoney(ledger.remainingThisMonth, st))")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { darkBackground }
        .widgetURL(URL(string: "cuota://stats"))
    }
}

// MARK: - B1 · Los 4 próximos cobros

struct UpcomingFourView: View {
    let entry: CuotaEntry

    var body: some View {
        let st = entry.settings
        let list = entry.upcoming

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else if list.isEmpty {
                EmptyWidgetView(text: "Todo pagado 🎉")
            } else {
                VStack(spacing: 0) {
                    ForEach(list.prefix(4)) { c in
                        Link(destination: link(c.sub)) {
                            HStack(spacing: 8) {
                                Circle().fill(Color(hex: c.sub.colorHex)).frame(width: 8, height: 8)
                                Text(c.sub.name)
                                    .font(.subheadline.weight(.bold))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(dayText(c.date, from: entry.date))
                                    .font(.caption)
                                    .foregroundStyle(Billing.daysUntil(c.date, from: entry.date) <= 1 ? Color.orange : Color.white.opacity(0.65))
                                    .lineLimit(1)
                                    .frame(width: 72, alignment: .leading)
                                Text(amountText(c, st))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(width: 88, alignment: .trailing)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                    if list.count > 4 {
                        let extra = list.count - 4
                        Text("+ \(extra) \(extra == 1 ? "cobro más" : "cobros más")")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { darkBackground }
    }
}

// MARK: - C1 · Resumen del mes

struct SummaryView: View {
    let entry: CuotaEntry

    var body: some View {
        let st = entry.settings
        let ledger = entry.ledger
        let items = spending(ledger)
        let total = max(items.reduce(0) { $0 + $1.value }, 0.0001)
        let pending = entry.upcoming

        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Gasto mensual").font(.caption.weight(.semibold)).opacity(0.7)
                        Text(homeMoney(ledger.monthlyTotal, st))
                            .font(.title.weight(.heavy)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    ShareBar(items: items, total: total).frame(height: 12)
                    ForEach(items.prefix(4), id: \.sub.id) { item in
                        row(item.sub, value: item.value, share: item.value / total, pending: pending, st)
                    }
                    if items.count > 4 {
                        Text("+ \(items.count - 4) \(items.count == 5 ? "gasto más" : "gastos más")")
                            .font(.caption2.weight(.bold))
                            .opacity(0.6)
                    }
                    Spacer(minLength: 0)
                    Divider().overlay(Color.white.opacity(0.2))
                    HStack {
                        Text("Falta este mes")
                        Spacer()
                        Text(homeMoney(ledger.remainingThisMonth, st)).monospacedDigit()
                    }
                    .font(.caption.weight(.bold))
                    if let next = pending.first {
                        HStack {
                            Text("Sigue: \(next.sub.name)").lineLimit(1)
                            Spacer()
                            Text(dayText(next.date, from: entry.date))
                        }
                        .font(.caption)
                        .opacity(0.75)
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { darkBackground }
        .widgetURL(URL(string: "cuota://stats"))
    }

    private func row(_ sub: Subscription, value: Double, share: Double, pending: [Charge], _ st: AppSettings) -> some View {
        // Palomita: ya no queda nada por pagar de este gasto en el mes.
        let monthEnd = entry.ledger.monthRange.1
        let paid = !pending.contains { $0.sub.id == sub.id && $0.date < monthEnd }
            && sub.payments.contains { $0.dueDate >= entry.ledger.monthRange.0 && $0.dueDate < monthEnd }
        return Link(destination: link(sub)) {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: sub.colorHex)).frame(width: 8, height: 8)
                Text(sub.name).font(.subheadline).lineLimit(1)
                if paid {
                    Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                }
                Spacer(minLength: 4)
                Text("\(homeMoney(value, st)) · \(share.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
    }
}

// MARK: - Registro

struct NextChargeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CuotaA1", provider: StaticProvider()) { NextChargeView(entry: $0) }
            .configurationDisplayName("A1 · Próximo cobro")
            .description("El cobro más cercano. Si hay varios ese día, los muestra juntos.")
            .supportedFamilies([.systemSmall])
    }
}

struct MonthSpendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CuotaA2", provider: StaticProvider()) { MonthSpendView(entry: $0) }
            .configurationDisplayName("A2 · Gasto del mes")
            .description("Tu gasto mensual y lo que falta por pagar.")
            .supportedFamilies([.systemSmall])
    }
}

struct UpcomingFourWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CuotaB1", provider: StaticProvider()) { UpcomingFourView(entry: $0) }
            .configurationDisplayName("B1 · Próximos cobros")
            .description("Los 4 cobros más cercanos.")
            .supportedFamilies([.systemMedium])
    }
}

struct SummaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CuotaC1", provider: StaticProvider()) { SummaryView(entry: $0) }
            .configurationDisplayName("C1 · Resumen del mes")
            .description("Total mensual, en qué se va y qué falta pagar.")
            .supportedFamilies([.systemLarge])
    }
}
