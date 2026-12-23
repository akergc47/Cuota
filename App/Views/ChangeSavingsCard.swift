import SwiftUI
import Charts

/// Registro de cuánto dejas de gastar gracias a los cambios en tus gastos.
struct ChangeSavingsCard: View {
    @EnvironmentObject var store: AppStore
    @State private var yearly = false
    @State private var editing: Subscription? = nil
    @State private var toDelete: ChangeSavings.Item? = nil

    private var st: AppSettings { store.data.settings }
    private func money(_ v: Double) -> String { Fmt.money(v, st.homeCurrency, cents: st.showCents) }
    private var candidates: [Subscription] {
        store.data.subscriptions.filter { $0.status == .active && $0.kind != .oneTime }
    }

    var body: some View {
        let log = ChangeSavings(data: store.data)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Ahorro por cambios", systemImage: "chart.line.downtrend.xyaxis").font(.headline)
                Spacer()
                Menu {
                    ForEach(candidates) { sub in
                        Button(sub.name) { editing = sub }
                    }
                } label: { Label("Cambiar gasto", systemImage: "slider.horizontal.3") }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .disabled(candidates.isEmpty)
            }
            if log.items.isEmpty {
                Text("Cuando bajes el monto o la frecuencia de un gasto (por ejemplo, llenar el tanque cada dos semanas), aquí verás cuánto llevas ahorrado.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                summary(log)
                Picker("Periodo", selection: $yearly) {
                    Text("Por mes").tag(false)
                    Text("Por año").tag(true)
                }
                .pickerStyle(.segmented)
                chart(log)
                register(log)
                Divider()
                ForEach(log.items) { item in row(item, log) }
                Text("Cálculo estimado: compara lo que costaba antes con lo que cuesta ahora, por los días que han pasado. No se suma a tu saldo ahorrado.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
        .sheet(item: $editing) { sub in
            NavigationStack {
                EditSubscriptionView(draft: sub, isNew: false) { editing = nil }
            }
        }
        .confirmationDialog("¿Quitar este registro?", isPresented: Binding(
            get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("Quitar registro", role: .destructive) {
                if let item = toDelete {
                    store.update(item.subID) { s in s.changes.removeAll { $0.id == item.id } }
                }
                toDelete = nil
            }
        } message: {
            Text("El gasto se queda como está; solo deja de contarse este ahorro.")
        }
    }

    private func summary(_ log: ChangeSavings) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Llevas ahorrado").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(money(log.total))
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(log.total < 0 ? Color.orange : Color.green)
            Text("\(money(log.monthlyRate)) al mes · \(money(log.yearlyRate)) al año")
                .font(.subheadline.weight(.medium))
        }
    }

    private func periodLabel(_ date: Date) -> String {
        yearly ? date.formatted(.dateTime.year()) : date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))
    }

    private func shown(_ log: ChangeSavings) -> [ChangeSavings.Period] {
        Array((yearly ? log.years : log.months).suffix(12))
    }

    private func chart(_ log: ChangeSavings) -> some View {
        Chart(shown(log)) { p in
            BarMark(x: .value("Periodo", periodLabel(p.start)), y: .value("Ahorro", p.amount))
                .foregroundStyle(p.amount < 0 ? Color.orange : Color.green)
                .cornerRadius(5)
        }
        .chartYAxis(st.hideAmounts ? .hidden : .automatic)
        .frame(height: 180)
    }

    private func register(_ log: ChangeSavings) -> some View {
        VStack(spacing: 4) {
            ForEach(shown(log).reversed()) { p in
                HStack {
                    Text(periodLabel(p.start).capitalized)
                    Spacer()
                    Text(money(p.amount)).monospacedDigit()
                }
                .font(.subheadline)
            }
        }
    }

    private func row(_ item: ChangeSavings.Item, _ log: ChangeSavings) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.semibold))
                Text(item.detail).font(.caption).foregroundStyle(.secondary)
                Text("Desde \(Fmt.shortDate(item.start))").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(money(log.saved(item))).font(.subheadline.weight(.bold)).monospacedDigit()
                Text("\(money(item.monthly))/mes").font(.caption2).foregroundStyle(.secondary)
            }
            if !item.isCancellation {
                Button { toDelete = item } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
