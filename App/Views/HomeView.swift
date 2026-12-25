import SwiftUI

enum HomeSheet: Identifiable {
    case catalog
    case custom(SubKind)
    case edit(Subscription)
    case importShot
    case reorder

    var id: String {
        switch self {
        case .catalog: return "catalog"
        case .custom(let k): return "custom-\(k.rawValue)"
        case .edit(let s): return "edit-\(s.id.uuidString)"
        case .importShot: return "import"
        case .reorder: return "reorder"
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @State private var path = NavigationPath()
    @State private var sheet: HomeSheet? = nil
    @State private var search = ""
    @State private var filter: HomeFilter = .all
    @State private var showCancelled = false
    @State private var showShared = false
    @AppStorage("cuota.home.byMonth") private var byMonth = true

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let update = store.availableUpdate {
                        UpdateBanner(update: update)
                    }
                    if store.data.subscriptions.isEmpty {
                        EmptyHomeView(onCatalog: { sheet = .catalog },
                                      onImport: { sheet = .importShot },
                                      onSamples: { store.loadSamples() })
                    } else {
                        content
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.data.subscriptions.map(\.id))
            }
            .tabBarSpace()
            .scrollDismissesKeyboard(.immediately)
            .background(ThemeBackground(theme: store.data.settings.background))
            .navigationTitle("Gastos")
            .searchable(text: $search, prompt: "Buscar")
            .toolbar { toolbarContent }
            .navigationDestination(for: UUID.self) { id in
                SubscriptionDetailView(subID: id)
            }
            .sheet(item: $sheet) { s in sheetView(s) }
            .sheet(isPresented: $showShared) {
                SharedView(onClose: { showShared = false })
                    .environmentObject(store)
                    .environmentObject(CalendarManager.shared)
            }
            .onAppear { openSharedIfPending() }
            .onChange(of: store.pendingShared) { openSharedIfPending() }
            .onAppear(perform: openPending)
            .onChange(of: store.pendingOpenSubID) { openPending() }
            .onChange(of: store.pendingAdd) { openPendingAdd() }
            .onAppear(perform: openPendingAdd)
        }
    }

    private func openSub(_ id: UUID) { path.append(id) }

    private func openPendingAdd() {
        guard store.pendingAdd else { return }
        store.pendingAdd = false
        path = NavigationPath()
        sheet = .catalog
    }

    private func openPending() {
        guard let id = store.pendingOpenSubID else { return }
        store.pendingOpenSubID = nil
        if store.subscription(id) != nil {
            path = NavigationPath()
            path.append(id)
        }
    }

    // MARK: - Contenido

    private func filtered() -> [Subscription] {
        var list = store.data.subscriptions
        let home = store.data.settings.homeCurrency
        switch filter {
        case .all: break
        case .foreign: list = list.filter { $0.currency != home }
        case .trials: list = list.filter(\.trialIsRunning)
        case .shared: list = list.filter(\.isShared)
        case .bills: list = list.filter { $0.kind == .bill }
        case .oneTime: list = list.filter { $0.kind == .oneTime }
        case .lowUse: list = list.filter { $0.usage == .low || $0.usage == .medium }
        case .overdue: list = list.filter { Billing.due($0)?.overdue == true }
        }
        let q = Catalog.normalize(search)
        if !q.isEmpty {
            list = list.filter {
                Catalog.normalize($0.name).contains(q) || Catalog.normalize($0.category.label).contains(q)
                    || Catalog.normalize($0.notes).contains(q)
            }
        }
        return list
    }

    @ViewBuilder private var content: some View {
        let all = filtered()
        let overdue = all.filter { $0.status == .active && Billing.due($0)?.overdue == true }
        let overdueIDs = Set(overdue.map(\.id))
        let active = store.sorted(all.filter { $0.status == .active && !overdueIDs.contains($0.id) })
        let trials = all.filter(\.trialIsRunning)
        let paused = all.filter { $0.status == .paused }
        let cancelled = all.filter { $0.status == .cancelled }

        if search.isEmpty {
            SummaryHeader()
        }

        FilterChips(selection: $filter)

        if !overdue.isEmpty {
            SectionTitle(title: "Vencidos", symbol: "exclamationmark.triangle.fill", trailing: "\(overdue.count)")
                .foregroundStyle(.red)
            ListStyleView(subs: overdue, onOpen: openSub)
        }

        SectionTitle(title: "Activas", symbol: store.data.settings.cardStyle.symbol, trailing: "\(active.count)")
        if active.isEmpty {
            Text(search.isEmpty ? "No hay suscripciones activas de este tipo." : "Sin resultados para “\(search)”.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            Picker("Agrupar", selection: $byMonth.animation()) {
                Text("Por mes").tag(true)
                Text("Todas").tag(false)
            }
            .pickerStyle(.segmented)
        }

        if byMonth {
            // Incluye las vencidas: sus cobros también son de estos meses.
            let ids = Set(all.filter { $0.status == .active }.map(\.id))
            if !ids.isEmpty {
                MonthGroupsView(ids: ids, onOpen: openSub)
            }
        } else if !active.isEmpty {
            SubscriptionCollection(subs: active, onOpen: openSub)
        }

        if !trials.isEmpty && search.isEmpty {
            SectionTitle(title: "Pruebas gratis", symbol: "hourglass", trailing: "\(trials.count)")
            TrialStrip(subs: trials, onOpen: openSub)
        }

        if !paused.isEmpty {
            SectionTitle(title: "En pausa", symbol: "pause.circle", trailing: "\(paused.count)")
            ListStyleView(subs: paused, onOpen: openSub)
        }

        if !cancelled.isEmpty && store.data.settings.showCancelled {
            Button {
                withAnimation { showCancelled.toggle() }
            } label: {
                HStack {
                    SectionTitle(title: "Canceladas", symbol: "xmark.circle", trailing: "\(cancelled.count)")
                    Image(systemName: showCancelled ? "chevron.up" : "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            if showCancelled {
                ListStyleView(subs: cancelled, onOpen: openSub)
                    .opacity(0.75)
            }
        }

        if search.isEmpty {
            SpendingBreakdownCard()
        }
    }

    // MARK: - Barra superior

    private func openSharedIfPending() {
        guard store.pendingShared else { return }
        store.pendingShared = false
        showShared = true
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Picker("Ordenar por", selection: $store.data.settings.sortMode) {
                    ForEach(SortMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                Button { sheet = .reorder } label: { Label("Ordenar a mano…", systemImage: "arrow.up.arrow.down") }
                Divider()
                Picker("Estilo de tarjetas", selection: $store.data.settings.cardStyle) {
                    ForEach(CardStyle.allCases) { style in
                        Label(style.label, systemImage: style.symbol).tag(style)
                    }
                }
                .pickerStyle(.menu)
                Picker("Superficie", selection: $store.data.settings.surface) {
                    ForEach(SurfaceStyle.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.menu)
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem(placement: .topBarLeading) {
            Button {
                store.data.settings.hideAmounts.toggle()
            } label: {
                Image(systemName: store.data.settings.hideAmounts ? "eye.slash" : "eye")
            }
            .accessibilityLabel("Ocultar montos")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showShared = true } label: { Image(systemName: "person.2") }
                .accessibilityLabel("Compartidos")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { sheet = .catalog } label: { Label("Desde el catálogo", systemImage: "square.grid.2x2") }
                Button { sheet = .custom(.subscription) } label: { Label("Suscripción personalizada", systemImage: "plus.app") }
                Button { sheet = .custom(.bill) } label: { Label("Recibo del hogar", systemImage: "house") }
                Button { sheet = .custom(.oneTime) } label: { Label("Gasto único", systemImage: "1.circle") }
                Divider()
                Button { sheet = .importShot } label: { Label("Importar desde una captura", systemImage: "text.viewfinder") }
            } label: {
                Image(systemName: "plus.circle.fill").font(.title3)
            }
        }
    }

    @ViewBuilder private func sheetView(_ s: HomeSheet) -> some View {
        switch s {
        case .catalog:
            CatalogPickerView(onFinish: { sheet = nil })
        case .custom(let kind):
            NavigationStack {
                EditSubscriptionView(draft: newDraft(kind), isNew: true, onFinish: { sheet = nil })
            }
        case .edit(let sub):
            NavigationStack {
                EditSubscriptionView(draft: sub, isNew: false, onFinish: { sheet = nil })
            }
        case .importShot:
            ImportScreenshotView(onFinish: { sheet = nil })
        case .reorder:
            ReorderView()
        }
    }

    private func newDraft(_ kind: SubKind) -> Subscription {
        let st = store.data.settings
        var s = Subscription(name: "", amount: 0, currency: st.homeCurrency, firstChargeDate: Billing.cal.startOfDay(for: Date()))
        s.kind = kind
        s.colorHex = st.accentHex
        switch kind {
        case .subscription:
            s.category = .other
        case .bill:
            s.category = .home
            s.autoPay = false
            s.iconSymbol = "house.fill"
            s.colorHex = SubCategory.home.colorHex
        case .oneTime:
            s.category = .shopping
            s.iconSymbol = "bag.fill"
            s.colorHex = SubCategory.shopping.colorHex
        }
        return s
    }
}

// MARK: - Encabezado con totales

struct SummaryHeader: View {
    @EnvironmentObject var store: AppStore
    @State private var showYearly = false

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let fg = cardForeground(st.accentHex, st.surface)
        let money: (Double) -> String = { Fmt.money($0, st.homeCurrency, cents: st.showCents) }
        let saved = ledger.savedPerYear
        let potential = ledger.potentialSavingsPerYear

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(showYearly ? "Gasto anual" : "Gasto mensual")
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.85)
                    Text(money(showYearly ? ledger.yearlyTotal : ledger.monthlyTotal))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    Text(showYearly
                         ? "≈ \(money(ledger.monthlyTotal)) al mes"
                         : "≈ \(money(ledger.yearlyTotal)) al año · \(money(ledger.dailyAverage)) al día")
                        .font(.caption.weight(.medium))
                        .opacity(0.8)
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(ledger.recurringActive.count)").font(.title2.weight(.heavy))
                    Text("activas").font(.caption2.weight(.semibold)).opacity(0.8)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { showYearly.toggle() } }

            HStack(spacing: 8) {
                HeaderPill(title: "Falta este mes", value: money(ledger.remainingThisMonth), symbol: "calendar.badge.clock", fg: fg)
                HeaderPill(title: "Te deben", value: money(ledger.owedToMe), symbol: "person.2.fill", fg: fg)
                if saved > 0 || potential == 0 {
                    HeaderPill(title: "Ahorras/año", value: money(saved), symbol: "leaf.fill", fg: fg)
                } else {
                    HeaderPill(title: "Podrías ahorrar", value: money(potential), symbol: "lightbulb.fill", fg: fg)
                }
            }

            if let p = ledger.budgetProgress {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Presupuesto del mes").font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(money(ledger.thisMonthTotal)) de \(money(st.monthlyBudget))").font(.caption.weight(.semibold)).monospacedDigit()
                    }
                    ProgressView(value: min(p, 1))
                        .tint(p > 1 ? Color.red : (p > 0.85 ? Color.orange : fg))
                    if p > 1 {
                        Text("Te pasaste por \(money(ledger.thisMonthTotal - st.monthlyBudget)).").font(.caption2.weight(.bold))
                    }
                }
            }

            let missing = ledger.unconvertibleCurrencies
            if !missing.isEmpty {
                Label("Sin tipo de cambio para \(missing.joined(separator: ", ")). Conéctate para actualizar.", systemImage: "wifi.exclamationmark")
                    .font(.caption2.weight(.semibold))
                    .opacity(0.9)
            }
        }
        .padding(14)
        .foregroundStyle(fg)
        .surface(st.accentHex, st.surface, radius: 26)
        .shadow(color: Color(hex: st.accentHex).opacity(st.surface == .glass ? 0.08 : 0.3), radius: 16, y: 8)
    }
}

struct HeaderPill: View {
    let title: String
    let value: String
    let symbol: String
    let fg: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: symbol)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(0.85)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(fg.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Barra de gasto dividida por color

struct SpendingBreakdownCard: View {
    @EnvironmentObject var store: AppStore
    @State private var byCategory = false

    struct Segment: Identifiable {
        let id: String
        let name: String
        let hex: String
        let value: Double
        let sub: Subscription?
    }

    private func segments(_ ledger: Ledger) -> [Segment] {
        if byCategory {
            return ledger.byCategory.map { Segment(id: $0.0.rawValue, name: $0.0.label, hex: $0.0.colorHex, value: $0.1, sub: nil) }
        }
        let sorted = ledger.recurringActive
            .map { ($0, ledger.monthly($0)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        var list = sorted.prefix(7).map { Segment(id: $0.0.id.uuidString, name: $0.0.name, hex: $0.0.colorHex, value: $0.1, sub: $0.0) }
        let rest = sorted.dropFirst(7).reduce(0) { $0 + $1.1 }
        if rest > 0 { list.append(Segment(id: "otros", name: "Otros", hex: "#8B8D98", value: rest, sub: nil)) }
        return list
    }

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let segs = segments(ledger)
        let total = max(segs.reduce(0) { $0 + $1.value }, 0.0001)

        if !segs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("¿A dónde se va?").font(.headline)
                    Spacer()
                    Picker("Ver", selection: $byCategory.animation()) {
                        Text("Servicios").tag(false)
                        Text("Categorías").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 190)
                }
                GeometryReader { geo in
                    let gaps = CGFloat(max(0, segs.count - 1)) * 2
                    HStack(spacing: 2) {
                        ForEach(segs) { seg in
                            Rectangle()
                                .fill(Color(hex: seg.hex))
                                .frame(width: max(3, (geo.size.width - gaps) * CGFloat(seg.value / total)))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 16)

                VStack(spacing: 8) {
                    ForEach(segs.prefix(6)) { seg in
                        HStack(spacing: 10) {
                            if let s = seg.sub {
                                ServiceIconView(sub: s, size: 24)
                            } else {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(hex: seg.hex))
                                    .frame(width: 24, height: 24)
                            }
                            Text(seg.name).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text(Fmt.money(seg.value, st.homeCurrency, cents: st.showCents))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                            Text((seg.value / total).formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                }
            }
            .padding(16)
            .panel(st.surface)
        }
    }
}

// MARK: - Pruebas gratis

struct TrialStrip: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(subs) { sub in
                    Button { onOpen(sub.id) } label: {
                        HStack(spacing: 10) {
                            ServiceIconView(sub: sub, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                if let end = sub.trialEndDate {
                                    let d = Billing.daysUntil(end)
                                    Text(d <= 0 ? "Termina hoy" : (d == 1 ? "Termina mañana" : "Termina en \(d) días"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(d <= 2 ? Color.red : Color.orange)
                                }
                            }
                        }
                        .padding(10)
                        .padding(.trailing, 6)
                        .panel(store.data.settings.surface, radius: 16)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - Vacío

struct EmptyHomeView: View {
    let onCatalog: () -> Void
    let onImport: () -> Void
    let onSamples: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "wallet.pass.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
                .padding(.top, 50)
            Text("Tu cartera está vacía").font(.title2.weight(.bold))
            Text("Agrega tus suscripciones, recibos del hogar o gastos únicos. Cuota te avisa 7, 3 y 1 día antes de cada cobro y suma todo en tu moneda.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 10) {
                Button(action: onCatalog) {
                    Label("Agregar desde el catálogo", systemImage: "square.grid.2x2.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button(action: onImport) {
                    Label("Importar desde una captura", systemImage: "text.viewfinder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button("Ver con datos de ejemplo", action: onSamples)
                    .font(.subheadline)
                    .padding(.top, 4)
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 12)
    }
}

// MARK: - Orden manual

struct ReorderView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Subscription] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { s in
                    HStack(spacing: 12) {
                        ServiceIconView(sub: s, size: 30)
                        Text(s.name)
                        Spacer()
                        Text(s.status.label).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onMove { from, to in items.move(fromOffsets: from, toOffset: to) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Orden manual")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") {
                        store.applyManualOrder(items.map(\.id))
                        store.data.settings.sortMode = .manual
                        dismiss()
                    }
                }
            }
            .onAppear {
                items = store.data.subscriptions.sorted { $0.sortIndex < $1.sortIndex }
            }
        }
    }
}

// MARK: - Filtros rápidos

struct FilterChips: View {
    @Binding var selection: HomeFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeFilter.allCases) { f in
                    let on = selection == f
                    Button {
                        withAnimation(.snappy) { selection = f }
                    } label: {
                        Label(f.label, systemImage: f.symbol)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .foregroundStyle(on ? Color(.systemBackground) : Color.primary)
                            .background(on ? Color.primary : Color(.secondarySystemGroupedBackground), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.secondary.opacity(on ? 0 : 0.2), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Aviso de actualización

struct UpdateBanner: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openURL) private var openURL
    let update: UpdateInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "arrow.down.app.fill").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Nueva versión disponible").font(.headline)
                    Text("\(update.version) · tienes la compilación \(UpdateChecker.currentBuild)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.availableUpdate = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                if let url = UpdateChecker.sideStoreURL(update.sourceURL) {
                    Button("SideStore") { openURL(url) }.buttonStyle(.borderedProminent)
                }
                if let url = UpdateChecker.altStoreURL(update.sourceURL) {
                    Button("AltStore") { openURL(url) }.buttonStyle(.bordered)
                }
                Button("Ver en GitHub") { openURL(update.ipaURL ?? update.pageURL) }.buttonStyle(.bordered)
            }
            .font(.subheadline.weight(.semibold))
            .controlSize(.small)
        }
        .padding(14)
        .panel(store.data.settings.surface)
    }
}
