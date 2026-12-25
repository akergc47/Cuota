import SwiftUI

/// Los pagos de las activas separados en el mes actual y el próximo.
struct MonthGroupsView: View {
    @EnvironmentObject var store: AppStore
    let ids: Set<UUID>
    let onOpen: (UUID) -> Void

    var body: some View {
        let cal = Billing.cal
        let start = cal.dateInterval(of: .month, for: Date())?.start ?? cal.startOfDay(for: Date())
        let next = cal.date(byAdding: .month, value: 1, to: start) ?? start
        let after = cal.date(byAdding: .month, value: 2, to: start) ?? next
        VStack(alignment: .leading, spacing: 20) {
            group("Este mes", start, next)
            group("Próximo mes", next, after)
        }
    }

    private func group(_ title: String, _ start: Date, _ end: Date) -> some View {
        let st = store.data.settings
        let charges = store.ledger.charges(from: start, to: end).filter { ids.contains($0.sub.id) }
        let total = charges.reduce(0) { $0 + $1.homeAmount }
        var paid: Double = 0
        var left: Double = 0
        for c in charges {
            switch Billing.state(c.sub, on: c.date) {
            case .paid: paid += c.homeAmount
            case .pending, .overdue: left += c.homeAmount
            case .past: break
            }
        }
        let biggest = max(charges.map(\.homeAmount).max() ?? 1, 0.01)
        let month = start.formatted(.dateTime.month(.wide)).capitalizedFirst
        let money: (Double) -> String = { Fmt.money($0, st.homeCurrency, cents: st.showCents) }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(month).font(.headline)
                    Text("\(title) · \(charges.count) \(charges.count == 1 ? "pago" : "pagos")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(left > 0 ? "Falta \(money(left))" : (total > 0 ? "Todo pagado" : money(0)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(left > 0 ? Color.primary : Color.green)
                    Text("Pagado \(money(paid)) de \(money(total))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            if charges.isEmpty {
                Text("Sin pagos en \(month.lowercased()).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(charges) { c in row(c, fraction: c.homeAmount / biggest) }
        }
    }

    private func row(_ c: Charge, fraction: Double) -> some View {
        let st = store.data.settings
        let state = Billing.state(c.sub, on: c.date)
        let color = Color(hex: c.sub.colorHex)
        let done = state == .paid || state == .past
        return Button { onOpen(c.sub.id) } label: {
            HStack(spacing: 12) {
                ServiceIconView(sub: c.sub, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(detail(c, state))
                        .font(.caption)
                        .foregroundStyle(state == .overdue ? Color.red : (state == .paid ? Color.green : Color.secondary))
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Fmt.money(c.amount, c.sub.currency, cents: st.showCents))
                        .font(.headline)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if c.sub.currency != st.homeCurrency {
                        Text("≈ " + Fmt.money(c.homeAmount, st.homeCurrency, cents: st.showCents))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 64)
            .background(alignment: .leading) {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [color.opacity(0.55), color.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(44, geo.size.width * min(1, CGFloat(fraction))))
                }
            }
            .panel(st.surface, radius: 16)
            .opacity(done ? 0.6 : 1)
        }
        .buttonStyle(PressableStyle())
        .contextMenu {
            if !Billing.isPaid(c.sub, on: c.date) {
                Button {
                    store.markPaid(c.sub.id, due: c.date)
                    store.showToast("\(c.sub.name): pago registrado")
                } label: { Label("Marcar como pagado", systemImage: "checkmark.circle") }
            }
            SubMenuItems(sub: c.sub, allowPay: false)
        }
    }

    private func detail(_ c: Charge, _ state: Billing.ChargeState) -> String {
        let date = Fmt.shortDate(c.date)
        switch state {
        case .paid: return "\(date) · Pagado"
        case .overdue: return "\(date) · Vencido"
        case .past: return "\(date) · Ya pasó"
        case .pending: return "\(date) · \(Fmt.relativeDay(c.date))"
        }
    }
}
