import SwiftUI

struct CalendarTabView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager

    @State private var month: Date = CalendarTabView.startOfMonth(Date())
    @State private var selected: Date = Billing.cal.startOfDay(for: Date())
    @State private var alertMessage: String? = nil

    static func startOfMonth(_ d: Date) -> Date {
        let cal = Billing.cal
        return cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    private var monthEnd: Date { Billing.cal.date(byAdding: .month, value: 1, to: month) ?? month }

    var body: some View {
        let ledger = store.ledger
        let charges = ledger.charges(from: month, to: monthEnd)
        let byDay = Dictionary(grouping: charges) { Billing.dayKey($0.date) }
        let st = store.data.settings

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    monthGrid(byDay)
                        .padding(12)
                        .panel(st.surface)
                        .gesture(
                            DragGesture(minimumDistance: 30)
                                .onEnded { v in
                                    if abs(v.translation.width) > abs(v.translation.height) * 1.5 {
                                        shift(v.translation.width < 0 ? 1 : -1)
                                    }
                                }
                        )
                    summary(charges, ledger)
                    dayList(byDay[Billing.dayKey(selected)] ?? [])
                    syncCard
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(ThemeBackground(theme: st.background))
            .navigationTitle("Calendario")
            .navigationDestination(for: UUID.self) { id in SubscriptionDetailView(subID: id) }
            .alert("Aviso", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) { alertMessage = nil }
            } message: { Text(alertMessage ?? "") }
        }
    }

    private func shift(_ months: Int) {
        withAnimation(.snappy) {
            month = Billing.cal.date(byAdding: .month, value: months, to: month) ?? month
        }
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").font(.headline) }
            Spacer()
            Text(Fmt.monthTitle(month)).font(.title3.weight(.bold))
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").font(.headline) }
        }
        .overlay(alignment: .center) {
            if !Billing.cal.isDate(month, equalTo: Date(), toGranularity: .month) {
                Button("Hoy") {
                    withAnimation(.snappy) {
                        month = CalendarTabView.startOfMonth(Date())
                        selected = Billing.cal.startOfDay(for: Date())
                    }
                }
                .font(.caption.weight(.semibold))
                .offset(y: 24)
            }
        }
        .padding(.horizontal, 6)
    }

    private func monthGrid(_ byDay: [String: [Charge]]) -> some View {
        let cal = Billing.cal
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        let ordered = Array(symbols[first...] + symbols[..<first])
        let weekdayOfFirst = cal.component(.weekday, from: month)
        let leading = (weekdayOfFirst - cal.firstWeekday + 7) % 7
        let daysInMonth = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let cells: [Date?] = Array(repeating: nil, count: leading)
            + (0..<daysInMonth).map { cal.date(byAdding: .day, value: $0, to: month) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        return VStack(spacing: 8) {
            HStack {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        DayCell(day: day,
                                charges: byDay[Billing.dayKey(day)] ?? [],
                                isSelected: Billing.sameDay(day, selected),
                                isToday: Billing.sameDay(day, Date()))
                            .onTapGesture { withAnimation(.snappy) { selected = day } }
                    } else {
                        Color.clear.frame(height: 54)
                    }
                }
            }
        }
    }

    private func summary(_ charges: [Charge], _ ledger: Ledger) -> some View {
        let st = store.data.settings
        let total = charges.reduce(0) { $0 + $1.homeAmount }
        let today = Billing.cal.startOfDay(for: Date())
        let pending = charges.filter { $0.date >= today && !Billing.isPaid($0.sub, on: $0.date) }.reduce(0) { $0 + $1.homeAmount }
        return HStack(spacing: 8) {
            StatChip(title: "Total del mes", value: Fmt.money(total, st.homeCurrency, cents: st.showCents), symbol: "sum")
            StatChip(title: "Por pagar", value: Fmt.money(pending, st.homeCurrency, cents: st.showCents), symbol: "hourglass", tint: .orange)
            StatChip(title: "Cobros", value: "\(charges.count)", symbol: "number", tint: .teal)
        }
    }

    private func dayList(_ charges: [Charge]) -> some View {
        let st = store.data.settings
        return VStack(alignment: .leading, spacing: 10) {
            Text(Fmt.longDate(selected).capitalizedFirst).font(.headline)
            if charges.isEmpty {
                Text("Sin cobros este día.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(charges) { c in
                    NavigationLink(value: c.sub.id) {
                        HStack(spacing: 12) {
                            ServiceIconView(sub: c.sub, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.sub.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                Text(Billing.isPaid(c.sub, on: c.date) ? "Pagado" : c.sub.cycleDescription)
                                    .font(.caption)
                                    .foregroundStyle(Billing.isPaid(c.sub, on: c.date) ? Color.green : Color.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(Fmt.money(c.amount, c.sub.currency, cents: st.showCents))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.primary)
                                if c.sub.currency != st.homeCurrency {
                                    Text("≈ " + Fmt.money(c.homeAmount, st.homeCurrency, cents: st.showCents))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private var syncCard: some View {
        let st = store.data.settings
        return VStack(alignment: .leading, spacing: 12) {
            Label("Calendario del iPhone", systemImage: "calendar.badge.plus").font(.headline)
            Toggle("Sincronizar automáticamente", isOn: Binding(
                get: { st.calendarSync && calendar.hasEventAccess },
                set: { on in
                    if on {
                        Task {
                            if await calendar.requestEventAccess() {
                                store.data.settings.calendarSync = true
                                CalendarManager.shared.syncAll(store.data)
                                store.showToast("Tus cobros aparecerán en el calendario “Cuota”")
                            } else {
                                alertMessage = CalendarError.noAccess.errorDescription
                            }
                        }
                    } else {
                        store.data.settings.calendarSync = false
                    }
                }))
            Text("Crea un calendario llamado “Cuota” con cada cobro de los próximos meses y una alarma el día anterior y el mismo día. Se actualiza solo cuando cambias algo.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if st.calendarSync && calendar.hasEventAccess {
                Button(role: .destructive) {
                    store.data.settings.calendarSync = false
                    calendar.removeAllEvents()
                    store.showToast("Eventos de Cuota eliminados del Calendario")
                } label: {
                    Label("Quitar todos los eventos de Cuota", systemImage: "calendar.badge.minus")
                }
                .font(.subheadline)
            }
        }
        .padding(16)
        .panel(st.surface)
    }
}

struct DayCell: View {
    let day: Date
    let charges: [Charge]
    let isSelected: Bool
    let isToday: Bool

    var body: some View {
        VStack(spacing: 3) {
            Text("\(Billing.cal.component(.day, from: day))")
                .font(.subheadline.weight(isToday ? .heavy : .medium))
                .foregroundStyle(isSelected ? Color.white : (isToday ? Color.accentColor : Color.primary))
                .frame(width: 28, height: 28)
                .background(isSelected ? Color.accentColor : Color.clear, in: Circle())
            HStack(spacing: -4) {
                ForEach(charges.prefix(3)) { c in
                    ServiceIconView(sub: c.sub, size: 14)
                }
            }
            .frame(height: 14)
            if charges.count > 3 {
                Text("+\(charges.count - 3)").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .top)
        .contentShape(Rectangle())
    }
}
