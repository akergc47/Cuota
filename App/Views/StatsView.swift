import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject var store: AppStore

    struct Slice: Identifiable {
        let id: String
        let label: String
        let hex: String
        let value: Double
    }

    struct MonthPoint: Identifiable {
        var id: Date { month }
        let month: Date
        let value: Double
        let isFuture: Bool
    }

    struct MethodPoint: Identifiable {
        var id: String { label }
        let label: String
        let value: Double
    }

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if ledger.recurringActive.isEmpty && store.data.subscriptions.isEmpty {
                        ContentUnavailableView("Sin datos todavía", systemImage: "chart.pie",
                                               description: Text("Agrega suscripciones para ver tus estadísticas."))
                            .padding(.top, 60)
                    } else {
                        kpis(ledger, st)
                        categoryChart(ledger, st)
                        monthsChart(ledger, st)
                        topList(ledger, st)
                        savings(ledger, st)
                        methodsChart(ledger, st)
                        priceIncreases(st)
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(ThemeBackground(theme: st.background))
            .tabBarSpace()
            .navigationTitle("Estadísticas")
            .navigationDestination(for: UUID.self) { id in SubscriptionDetailView(subID: id) }
        }
    }

    private func money(_ v: Double, _ st: AppSettings) -> String { Fmt.money(v, st.homeCurrency, cents: st.showCents) }

    // MARK: Indicadores

    private func kpis(_ ledger: Ledger, _ st: AppSettings) -> some View {
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            StatChip(title: "Al mes", value: money(ledger.monthlyTotal, st), symbol: "calendar")
            StatChip(title: "Al año", value: money(ledger.yearlyTotal, st), symbol: "calendar.circle", tint: .purple)
            StatChip(title: "Al día", value: money(ledger.dailyAverage, st), symbol: "sun.max.fill", tint: .orange)
            StatChip(title: "Este mes (real)", value: money(ledger.thisMonthTotal, st), symbol: "creditcard.fill", tint: .teal)
            StatChip(title: "Activas", value: "\(ledger.recurringActive.count)", symbol: "checkmark.circle.fill", tint: .green)
            StatChip(title: "Compartidas", value: "\(ledger.recurringActive.filter(\.isShared).count)", symbol: "person.2.fill", tint: .indigo)
        }
    }

    // MARK: Categorías

    private func categoryChart(_ ledger: Ledger, _ st: AppSettings) -> some View {
        let slices = ledger.byCategory.map { Slice(id: $0.0.rawValue, label: $0.0.label, hex: $0.0.colorHex, value: $0.1) }
        let total = max(slices.reduce(0) { $0 + $1.value }, 0.0001)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Por categoría").font(.headline)
            if slices.isEmpty {
                Text("Sin gastos recurrentes activos.").foregroundStyle(.secondary)
            } else {
                ZStack {
                    Chart(slices) { s in
                        SectorMark(angle: .value("Gasto", s.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .foregroundStyle(Color(hex: s.hex))
                            .cornerRadius(5)
                    }
                    .frame(height: 220)
                    VStack(spacing: 2) {
                        Text("Al mes").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(money(ledger.monthlyTotal, st)).font(.headline).monospacedDigit()
                    }
                }
                VStack(spacing: 6) {
                    ForEach(slices) { s in
                        HStack {
                            Circle().fill(Color(hex: s.hex)).frame(width: 10, height: 10)
                            Text(s.label).font(.subheadline)
                            Spacer()
                            Text(money(s.value, st)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            Text((s.value / total).formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Meses

    private func monthPoints(_ ledger: Ledger) -> [MonthPoint] {
        let cal = Billing.cal
        let thisMonth = CalendarTabView.startOfMonth(Date())
        var points: [MonthPoint] = []
        for offset in -5...6 {
            guard let start = cal.date(byAdding: .month, value: offset, to: thisMonth),
                  let end = cal.date(byAdding: .month, value: 1, to: start) else { continue }
            let total = ledger.charges(from: start, to: end, includeInactive: true).reduce(0) { $0 + $1.homeAmount }
            points.append(MonthPoint(month: start, value: total, isFuture: offset > 0))
        }
        return points
    }

    private func monthsChart(_ ledger: Ledger, _ st: AppSettings) -> some View {
        let points = monthPoints(ledger)
        let accent = Color(hex: st.accentHex)
        let average = points.isEmpty ? 0 : points.reduce(0) { $0 + $1.value } / Double(points.count)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Mes a mes").font(.headline)
                Spacer()
                Text("Promedio \(money(average, st))").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(points) { p in
                    BarMark(x: .value("Mes", p.month, unit: .month), y: .value("Gasto", p.value))
                        .foregroundStyle(p.isFuture ? accent.opacity(0.45) : accent)
                        .cornerRadius(5)
                }
                RuleMark(y: .value("Promedio", average))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.secondary)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.narrow))
                }
            }
            .frame(height: 200)
            Text("Barras claras: proyección de los próximos meses. Los meses pasados se estiman con tus cobros y los pagos que registraste.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Más caras

    private func topList(_ ledger: Ledger, _ st: AppSettings) -> some View {
        let top = ledger.recurringActive.sorted { ledger.monthly($0) > ledger.monthly($1) }.prefix(5)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Las que más cuestan").font(.headline)
            ForEach(Array(top.enumerated()), id: \.element.id) { i, s in
                NavigationLink(value: s.id) {
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.headline).foregroundStyle(.secondary).frame(width: 18)
                        ServiceIconView(sub: s, size: 32)
                        Text(s.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(money(ledger.monthly(s) * 12, st) + "/año").font(.subheadline.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(Color.primary)
                            Text(money(ledger.monthly(s), st) + "/mes").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Ahorro

    private func savings(_ ledger: Ledger, _ st: AppSettings) -> some View {
        let rank: (Subscription) -> Int = { $0.usage == .low ? 0 : 1 }
        let low = ledger.recurringActive.filter { $0.usage == .low || $0.usage == .medium }
            .sorted { a, b in
                if rank(a) != rank(b) { return rank(a) < rank(b) }
                return ledger.monthly(a) > ledger.monthly(b)
            }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Ahorro").font(.headline)
            HStack(spacing: 8) {
                StatChip(title: "Ya ahorras/año", value: money(ledger.savedPerYear, st), symbol: "leaf.fill", tint: .green)
                StatChip(title: "Ahorrado a hoy", value: money(ledger.savedSoFar, st), symbol: "banknote.fill", tint: .mint)
            }
            HStack(spacing: 8) {
                StatChip(title: "Podrías ahorrar", value: money(ledger.potentialSavingsPerYear, st), symbol: "lightbulb.fill", tint: .orange)
                StatChip(title: "Recuperas al compartir", value: money(ledger.sharedRecoveryPerYear, st), symbol: "person.2.fill", tint: .indigo)
            }
            if low.isEmpty {
                Text("Mantén presionada una suscripción (o ábrela) y elige “¿Cuánto la usas?”. Las que marques como “Casi no la uso” o “A veces” se suman aquí.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("Casi no la uso: \(money(ledger.lowUsagePerYear, st))/año").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    Spacer()
                    Text("A veces: \(money(ledger.mediumUsagePerYear, st))/año").font(.caption.weight(.semibold)).foregroundStyle(.yellow)
                }
                ForEach(low) { s in
                    NavigationLink(value: s.id) {
                        HStack {
                            ServiceIconView(sub: s, size: 26)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(s.name).font(.subheadline).foregroundStyle(Color.primary)
                                Text(s.usage.label).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(ledger.monthly(s) * 12, st) + "/año").font(.subheadline.weight(.semibold))
                                .foregroundStyle(s.usage == .low ? Color.orange : Color.yellow)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Métodos de pago

    private func methodsChart(_ ledger: Ledger, _ st: AppSettings) -> some View {
        var dict: [String: Double] = [:]
        for s in ledger.recurringActive {
            let key = s.paymentLabel.isEmpty ? s.paymentMethod.label : s.paymentLabel
            dict[key, default: 0] += ledger.monthly(s)
        }
        let points = dict.map { MethodPoint(label: $0.key, value: $0.value) }.sorted { $0.value > $1.value }
        let accent = Color(hex: st.accentHex)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Por método de pago (al mes)").font(.headline)
            if points.isEmpty {
                Text("Sin datos.").foregroundStyle(.secondary)
            } else {
                Chart(points) { p in
                    BarMark(x: .value("Monto", p.value), y: .value("Método", p.label))
                        .foregroundStyle(accent.gradient)
                        .cornerRadius(5)
                        .annotation(position: .trailing) {
                            Text(money(p.value, st)).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                }
                .chartXAxis(.hidden)
                .frame(height: CGFloat(max(1, points.count)) * 38 + 10)
            }
        }
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Aumentos de precio

    @ViewBuilder private func priceIncreases(_ st: AppSettings) -> some View {
        let changed = store.data.subscriptions.filter { s in
            guard let last = s.priceHistory.max(by: { $0.date < $1.date }) else { return false }
            return last.newAmount > last.oldAmount
        }
        if !changed.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Subieron de precio", systemImage: "arrow.up.right.circle.fill").font(.headline).foregroundStyle(.red)
                ForEach(changed) { s in
                    if let last = s.priceHistory.max(by: { $0.date < $1.date }) {
                        HStack {
                            ServiceIconView(sub: s, size: 26)
                            Text(s.name).font(.subheadline)
                            Spacer()
                            let pct = last.oldAmount > 0 ? (last.newAmount - last.oldAmount) / last.oldAmount : 0
                            Text("+" + pct.formatted(.percent.precision(.fractionLength(0))))
                                .font(.subheadline.weight(.bold)).foregroundStyle(.red)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .panel(st.surface)
        }
    }
}
