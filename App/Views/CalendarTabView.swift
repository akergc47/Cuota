import SwiftUI

enum CalendarFilter: String, CaseIterable, Identifiable {
    case all = "Todo"
    case charges = "Cobros"
    case jobs = "Trabajos"
    var id: String { rawValue }
}

struct CalendarTabView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager

    @State private var month: Date = CalendarTabView.startOfMonth(Date())
    /// Sin día elegido se lista el mes completo.
    @State private var selected: Date? = nil
    @State private var filter: CalendarFilter = .all
    @State private var openJob: StudioSheet? = nil
    @State private var alertMessage: String? = nil

    static func startOfMonth(_ d: Date) -> Date {
        let cal = Billing.cal
        return cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    private var monthEnd: Date { Billing.cal.date(byAdding: .month, value: 1, to: month) ?? month }

    var body: some View {
        let ledger = store.ledger
        let charges = filter == .jobs ? [] : ledger.charges(from: month, to: monthEnd)
        let jobs = filter == .charges ? [] : store.data.studio.scheduled(from: month, to: monthEnd)
        let byDay = Dictionary(grouping: charges) { Billing.dayKey($0.date) }
        let jobsByDay = Dictionary(grouping: jobs) { Billing.dayKey($0.date) }
        let st = store.data.settings

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Mostrar", selection: $filter) {
                        ForEach(CalendarFilter.allCases) { f in Text(f.rawValue).tag(f) }
                    }
                    .pickerStyle(.segmented)
                    header
                    monthGrid(byDay, jobsByDay)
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
                    summary(charges, jobs, ledger)
                    dayList(charges, jobs, byDay, jobsByDay)
                    syncCard
                }
                .padding(16)
                .padding(.bottom, 14)
            }
            .tabBarSpace()
            .background(ThemeBackground(theme: st.background))
            .navigationTitle("Calendario")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Hoy") {
                        withAnimation(.snappy) {
                            month = CalendarTabView.startOfMonth(Date())
                            selected = Billing.cal.startOfDay(for: Date())
                        }
                    }
                }
            }
            .navigationDestination(for: UUID.self) { id in SubscriptionDetailView(subID: id) }
            .sheet(item: $openJob) { item in
                Group {
                    if case .job(let id) = item { StudioJobView(jobID: id) }
                }
                .environmentObject(store)
                .environmentObject(calendar)
            }
            .alert("Aviso", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) { alertMessage = nil }
            } message: { Text(alertMessage ?? "") }
            .onAppear(perform: focus)
            .onChange(of: store.calendarFocus) { focus() }
        }
    }

    private func focus() {
        guard let day = store.calendarFocus else { return }
        month = CalendarTabView.startOfMonth(day)
        selected = Billing.cal.startOfDay(for: day)
        store.calendarFocus = nil
    }

    private func shift(_ months: Int) {
        withAnimation(.snappy) {
            selected = nil
            month = Billing.cal.date(byAdding: .month, value: months, to: month) ?? month
        }
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44) }
                .accessibilityLabel("Mes anterior")
            Spacer()
            Text(Fmt.monthTitle(month)).font(.title3.weight(.bold))
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").font(.headline).frame(width: 44, height: 44) }
                .accessibilityLabel("Mes siguiente")
        }
        .padding(.horizontal, 6)
    }

    private func monthGrid(_ byDay: [String: [Charge]], _ jobsByDay: [String: [StudioJob]]) -> some View {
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
                                jobs: jobsByDay[Billing.dayKey(day)] ?? [],
                                isSelected: selected.map { Billing.sameDay(day, $0) } ?? false,
                                isToday: Billing.sameDay(day, Date()))
                            .onTapGesture {
                                withAnimation(.snappy) {
                                    selected = selected.map { Billing.sameDay(day, $0) } == true ? nil : day
                                }
                            }
                    } else {
                        Color.clear.frame(height: 54)
                    }
                }
            }
        }
    }

    @ViewBuilder private func summary(_ charges: [Charge], _ jobs: [StudioJob], _ ledger: Ledger) -> some View {
        let st = store.data.settings
        let total = charges.reduce(0) { $0 + $1.homeAmount }
        let today = Billing.cal.startOfDay(for: Date())
        let pending = charges.filter { $0.date >= today && !Billing.isPaid($0.sub, on: $0.date) }.reduce(0) { $0 + $1.homeAmount }
        let toCollect = jobs.reduce(0) { $0 + $1.remaining }
        HStack(spacing: 8) {
            if filter == .charges {
                StatChip(title: "Total del mes", value: Fmt.money(total, st.homeCurrency, cents: st.showCents), symbol: "sum")
                StatChip(title: "Por pagar", value: Fmt.money(pending, st.homeCurrency, cents: st.showCents), symbol: "hourglass", tint: .orange)
                StatChip(title: "Cobros", value: "\(charges.count)", symbol: "number", tint: .teal)
            } else {
                if filter == .all {
                    StatChip(title: "Por pagar", value: Fmt.money(pending, st.homeCurrency, cents: st.showCents), symbol: "hourglass", tint: .orange)
                }
                StatChip(title: "Por cobrar", value: Fmt.money(toCollect, st.homeCurrency, cents: st.showCents), symbol: "banknote", tint: .green)
                StatChip(title: "Trabajos", value: "\(jobs.count)", symbol: "paintbrush.pointed", tint: .blue)
            }
        }
    }

    @ViewBuilder private func dayList(_ charges: [Charge], _ jobs: [StudioJob],
                                      _ byDay: [String: [Charge]], _ jobsByDay: [String: [StudioJob]]) -> some View {
        let st = store.data.settings
        // Sin día elegido: solo lo que sigue pendiente en el mes.
        let today = Billing.cal.startOfDay(for: Date())
        let shownCharges = selected.map { byDay[Billing.dayKey($0)] ?? [] }
            ?? charges.filter { $0.date >= today && !Billing.isPaid($0.sub, on: $0.date) }
        let shownJobs = selected.map { jobsByDay[Billing.dayKey($0)] ?? [] } ?? jobs.filter { !$0.finished }
        let count = shownCharges.count + shownJobs.count
        VStack(alignment: .leading, spacing: 10) {
            Text(selected.map { Fmt.longDate($0).capitalizedFirst } ?? "Pendientes del mes: \(count)").font(.headline)
            if shownCharges.isEmpty && shownJobs.isEmpty {
                Text(selected == nil ? "Sin pendientes este mes." : "Ese día está libre.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shownJobs) { job in
                Button { openJob = .job(job.id) } label: { jobRow(job) }
                    .buttonStyle(.plain)
            }
            ForEach(shownCharges) { c in
                NavigationLink(value: c.sub.id) { chargeRow(c) }
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func jobRow(_ job: StudioJob) -> some View {
        let st = store.data.settings
        return HStack(spacing: 12) {
            Image(systemName: job.kind == .tattoo ? "paintbrush.pointed.fill" : "pencil.and.scribble")
                .foregroundStyle(Color.white)
                .frame(width: 36, height: 36)
                .background(StudioStyle.color(job.kind), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(job.kind == .tattoo ? "Tatuaje" : "Entrega") · \(job.title)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1)
                Text("\(Fmt.shortDate(job.date)) · \(StudioStyle.time(job.date)) · \(job.clientName)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(job.fullyPaid ? "Pagado" : "+" + Fmt.money(job.remaining, st.homeCurrency, cents: false))
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.green)
                if job.delivered {
                    Text("Entregado").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func chargeRow(_ c: Charge) -> some View {
        let st = store.data.settings
        let paid = Billing.isPaid(c.sub, on: c.date)
        return HStack(spacing: 12) {
            ServiceIconView(sub: c.sub, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.sub.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                Text("\(Fmt.shortDate(c.date)) · \(paid ? "Pagado" : c.sub.cycleDescription)")
                    .font(.caption)
                    .foregroundStyle(paid ? Color.green : Color.secondary)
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
        .contentShape(Rectangle())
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
                                store.showToast("Cobros y trabajos aparecerán en el calendario “Cuota”")
                            } else {
                                alertMessage = CalendarError.noAccess.errorDescription
                            }
                        }
                    } else {
                        store.data.settings.calendarSync = false
                    }
                }))
            Text("Crea un calendario llamado “Cuota” con tus trabajos del Estudio y cada cobro de los próximos meses y una alarma el día anterior y el mismo día. Se actualiza solo cuando cambias algo.")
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
    var jobs: [StudioJob] = []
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
            if !jobs.isEmpty {
                HStack(spacing: 2) {
                    ForEach(jobs.prefix(3)) { j in
                        Circle().fill(StudioStyle.color(j.kind)).frame(width: 6, height: 6)
                    }
                }
            }
            if charges.count > 3 {
                Text("+\(charges.count - 3)").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .top)
        .contentShape(Rectangle())
    }
}
