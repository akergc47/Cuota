import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Datos del widget

struct CuotaEntry: TimelineEntry {
    let date: Date
    let data: AppData
    var isSample: Bool = false
    var content: WidgetContent = .next
    var theme: WidgetTheme = .color
    var showButtons: Bool = true
    var page: Int = 0

    var ledger: Ledger { Ledger(data: data, now: date) }
    var settings: AppSettings { data.settings }

    /// Cobros pendientes: vencidos + próximos que aún no se marcan pagados.
    var upcoming: [Charge] { ledger.pendingCharges }
}

enum WidgetData {
    static func load() -> AppData {
        let d = SharedStore.load()
        Fmt.hideAmounts = d.settings.hideAmounts
        return d
    }

    /// Una entrada hoy y una cada medianoche de la semana: el widget se actualiza solo cada día.
    static func dailyDates() -> [Date] {
        let cal = Calendar.current
        let now = Date()
        var dates = [now]
        var day = cal.startOfDay(for: now)
        for _ in 0..<7 {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            dates.append(day)
        }
        return dates
    }

    static var page: Int { SharedStore.sharedDefaults.integer(forKey: "cuota.widgetPage") }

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

/// Proveedor del widget configurable (mantén presionado › Editar widget).
struct ConfigProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CuotaEntry {
        CuotaEntry(date: Date(), data: WidgetData.sample(), isSample: true)
    }

    func snapshot(for configuration: CuotaWidgetConfig, in context: Context) async -> CuotaEntry {
        var d = WidgetData.load()
        var sample = false
        if d.subscriptions.isEmpty && context.isPreview {
            d = WidgetData.sample()
            sample = true
        }
        return CuotaEntry(date: Date(), data: d, isSample: sample, content: configuration.content,
                          theme: configuration.theme, showButtons: configuration.showButtons, page: WidgetData.page)
    }

    func timeline(for configuration: CuotaWidgetConfig, in context: Context) async -> Timeline<CuotaEntry> {
        let d = WidgetData.load()
        let page = WidgetData.page
        let entries = WidgetData.dailyDates().map {
            CuotaEntry(date: $0, data: d, content: configuration.content, theme: configuration.theme,
                       showButtons: configuration.showButtons, page: page)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

/// Proveedor simple para pantalla bloqueada, “Agregar gasto” y “Gasto del mes”.
struct StaticProvider: TimelineProvider {
    func placeholder(in context: Context) -> CuotaEntry {
        CuotaEntry(date: Date(), data: WidgetData.sample(), isSample: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (CuotaEntry) -> Void) {
        let d = WidgetData.load()
        if d.subscriptions.isEmpty && context.isPreview {
            completion(CuotaEntry(date: Date(), data: WidgetData.sample(), isSample: true))
        } else {
            completion(CuotaEntry(date: Date(), data: d))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CuotaEntry>) -> Void) {
        let d = WidgetData.load()
        let entries = WidgetData.dailyDates().map { CuotaEntry(date: $0, data: d) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Utilidades

private func money(_ v: Double, _ code: String, _ cents: Bool) -> String { Fmt.money(v, code, cents: cents) }

private func countdownText(_ date: Date, from now: Date) -> String {
    let d = Billing.daysUntil(date, from: now)
    if d < 0 { return "Vencido" }
    if d == 0 { return "Hoy" }
    if d == 1 { return "Mañana" }
    return "\(d) días"
}

private func subURL(_ s: Subscription) -> URL {
    URL(string: "cuota://sub/\(s.id.uuidString)") ?? URL(fileURLWithPath: "/")
}

private let addURL = URL(string: "cuota://add") ?? URL(fileURLWithPath: "/")

struct EmptyWidgetView: View {
    var text: String = SharedStore.isSharedWithWidget ? "Abre Cuota y agrega tus suscripciones" : "Abre Cuota para activar el widget"
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "wallet.pass.fill").font(.title2)
            Text(text)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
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

/// Botón redondo “marcar pagado”.
struct PaidButton: View {
    let charge: Charge
    var tint: Color

    var body: some View {
        Button(intent: MarkPaidIntent(subID: charge.sub.id.uuidString, due: Billing.dayKey(charge.date))) {
            Image(systemName: Billing.isPaid(charge.sub, on: charge.date) ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Widget principal (configurable e interactivo)

struct MainWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CuotaEntry

    private var accent: String { entry.settings.accentHex }

    /// Cobro que se muestra en el widget pequeño (se cambia con la flecha).
    private var current: Charge? {
        let list = entry.upcoming
        guard !list.isEmpty else { return nil }
        let i = ((entry.page % list.count) + list.count) % list.count
        return list[i]
    }

    private var backgroundHex: String? {
        switch entry.theme {
        case .color: return family == .systemSmall && entry.content == .next ? current?.sub.colorHex : nil
        case .accent: return accent
        case .light, .dark: return nil
        }
    }

    private var fg: Color {
        switch entry.theme {
        case .light: return .black
        case .dark: return .white
        default:
            if let hex = backgroundHex { return Palette.textColor(on: hex) }
            return .primary
        }
    }

    var body: some View {
        Group {
            if entry.data.subscriptions.isEmpty {
                EmptyWidgetView()
            } else {
                switch entry.content {
                case .next: nextView
                case .overdue: pendingView
                case .shared: sharedView
                case .month: monthView
                }
            }
        }
        .foregroundStyle(fg)
        .containerBackground(for: .widget) { background }
        .widgetURL(current.map { subURL($0.sub) })
    }

    @ViewBuilder private var background: some View {
        switch entry.theme {
        case .light: Color.white
        case .dark: Color(white: 0.08)
        default:
            if let hex = backgroundHex { Palette.gradient(hex) } else { Color(.systemBackground) }
        }
    }

    private func header(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption.weight(.semibold)).opacity(0.7)
                Text(value).font(.title3.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer()
            if entry.showButtons {
                Link(destination: addURL) {
                    Image(systemName: "plus.circle.fill").font(.title2)
                        .foregroundStyle(entry.theme == .light || entry.theme == .dark ? Color(hex: accent) : fg)
                }
            }
        }
    }

    private func row(_ c: Charge) -> some View {
        HStack(spacing: 8) {
            Link(destination: subURL(c.sub)) {
                HStack(spacing: 8) {
                    ServiceIconView(sub: c.sub, size: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c.sub.name).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(countdownText(c.date, from: entry.date) + " · " + Fmt.shortDate(c.date))
                            .font(.caption2)
                            .foregroundStyle(Billing.daysUntil(c.date, from: entry.date) <= 1 ? Color.orange : fg.opacity(0.65))
                    }
                    Spacer(minLength: 4)
                    Text(money(c.amount, c.sub.currency, entry.settings.showCents))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            if entry.showButtons {
                PaidButton(charge: c, tint: Color(hex: c.sub.colorHex))
            }
        }
    }

    // Próximos cobros
    @ViewBuilder private var nextView: some View {
        let ledger = entry.ledger
        let st = entry.settings
        let list = entry.upcoming
        switch family {
        case .systemSmall:
            if let c = current {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        ServiceIconView(sub: c.sub, size: 32)
                        Spacer()
                        Text(countdownText(c.date, from: entry.date))
                            .font(.caption.weight(.heavy))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(fg.opacity(0.18), in: Capsule())
                    }
                    Spacer(minLength: 0)
                    Text(c.sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(money(c.amount, c.sub.currency, st.showCents))
                        .font(.title3.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    HStack(spacing: 10) {
                        Text(Fmt.shortDate(c.date)).font(.caption2.weight(.medium)).opacity(0.8)
                        Spacer()
                        if entry.showButtons {
                            PaidButton(charge: c, tint: fg)
                            if list.count > 1 {
                                Button(intent: ChangePageIntent(step: 1)) {
                                    Image(systemName: "chevron.right.circle.fill").font(.title3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else {
                EmptyWidgetView(text: "Todo pagado 🎉")
            }
        case .systemMedium:
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Al mes").font(.caption.weight(.semibold)).opacity(0.7)
                    Text(money(ledger.monthlyTotal, st.homeCurrency, false))
                        .font(.title3.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    Text("Falta este mes").font(.caption2.weight(.semibold)).opacity(0.7)
                    Text(money(ledger.remainingThisMonth, st.homeCurrency, false))
                        .font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1)
                    Spacer(minLength: 0)
                    if entry.showButtons {
                        Link(destination: addURL) {
                            Label("Agregar", systemImage: "plus")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(hex: accent).opacity(0.2), in: Capsule())
                        }
                    }
                }
                .frame(width: 100, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    if list.isEmpty {
                        Text("Todo pagado 🎉").font(.caption.weight(.semibold))
                    }
                    ForEach(list.prefix(3)) { c in row(c) }
                    Spacer(minLength: 0)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 9) {
                header("Gasto mensual", value: money(ledger.monthlyTotal, st.homeCurrency, st.showCents))
                SpendingBar(ledger: ledger).frame(height: 9)
                HStack {
                    Text("Falta este mes: \(money(ledger.remainingThisMonth, st.homeCurrency, false))")
                    Spacer()
                    Text("Te deben: \(money(ledger.owedToMe, st.homeCurrency, false))")
                }
                .font(.caption2.weight(.semibold))
                .opacity(0.75)
                Divider()
                ForEach(list.prefix(6)) { c in row(c) }
                Spacer(minLength: 0)
            }
        }
    }

    // Pendientes y vencidos
    @ViewBuilder private var pendingView: some View {
        let st = entry.settings
        let soon = Calendar.current.date(byAdding: .day, value: 7, to: entry.date) ?? entry.date
        let list = entry.upcoming.filter { $0.date <= soon }
        let total = list.reduce(0) { $0 + $1.homeAmount }
        VStack(alignment: .leading, spacing: 7) {
            header(family == .systemSmall ? "Por pagar (7 días)" : "Por pagar en 7 días", value: money(total, st.homeCurrency, false))
            if list.isEmpty {
                Spacer()
                Text("Nada pendiente 🎉").font(.caption.weight(.semibold))
                Spacer()
            } else if family == .systemSmall {
                ForEach(list.prefix(2)) { c in
                    HStack(spacing: 6) {
                        ServiceIconView(sub: c.sub, size: 20)
                        Text(c.sub.name).font(.caption2.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 2)
                        if entry.showButtons { PaidButton(charge: c, tint: Color(hex: c.sub.colorHex)) }
                    }
                }
                Spacer(minLength: 0)
            } else {
                ForEach(list.prefix(family == .systemLarge ? 7 : 3)) { c in row(c) }
                Spacer(minLength: 0)
            }
        }
    }

    // Quién me debe
    @ViewBuilder private var sharedView: some View {
        let st = entry.settings
        let ledger = entry.ledger
        let items = owedItems()
        VStack(alignment: .leading, spacing: 7) {
            header("Te deben", value: money(ledger.owedToMe, st.homeCurrency, false))
            if items.isEmpty {
                Spacer()
                Text("Todos al corriente 🎉").font(.caption.weight(.semibold))
                Spacer()
            } else {
                ForEach(items.prefix(family == .systemLarge ? 7 : (family == .systemMedium ? 3 : 2)), id: \.id) { item in
                    HStack(spacing: 6) {
                        ServiceIconView(sub: item.sub, size: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.member.name.isEmpty ? "Sin nombre" : item.member.name).font(.caption.weight(.semibold)).lineLimit(1)
                            if family != .systemSmall {
                                Text(item.sub.name).font(.caption2).opacity(0.65).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 2)
                        if family != .systemSmall {
                            Text(money(item.member.share, item.sub.currency, st.showCents)).font(.caption.weight(.semibold)).monospacedDigit()
                        }
                        if entry.showButtons {
                            Button(intent: ToggleMemberPaidIntent(subID: item.sub.id.uuidString,
                                                                  memberID: item.member.id.uuidString,
                                                                  period: item.period)) {
                                Image(systemName: "circle").font(.title3).foregroundStyle(Color.green)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(URL(string: "cuota://shared"))
    }

    private struct OwedItem {
        let sub: Subscription
        let member: Member
        let period: String
        var id: String { sub.id.uuidString + member.id.uuidString }
    }

    private func owedItems() -> [OwedItem] {
        var out: [OwedItem] = []
        for s in entry.ledger.active where s.isShared {
            guard let p = Billing.currentPeriod(s, now: entry.date) else { continue }
            let key = Billing.dayKey(p)
            for m in s.members where !m.paidPeriods.contains(key) {
                out.append(OwedItem(sub: s, member: m, period: key))
            }
        }
        return out
    }

    // Gasto del mes
    @ViewBuilder private var monthView: some View {
        let st = entry.settings
        let ledger = entry.ledger
        VStack(alignment: .leading, spacing: 6) {
            header("Este mes", value: money(ledger.thisMonthTotal, st.homeCurrency, false))
            Text("≈ \(money(ledger.yearlyTotal, st.homeCurrency, false)) al año").font(.caption2).opacity(0.7)
            SpendingBar(ledger: ledger).frame(height: 8)
            if family != .systemSmall {
                ForEach(Array(ledger.byCategory.prefix(family == .systemLarge ? 8 : 3).enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 6) {
                        Circle().fill(Color(hex: item.0.colorHex)).frame(width: 8, height: 8)
                        Text(item.0.label).font(.caption2).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(money(item.1, st.homeCurrency, false)).font(.caption2.weight(.semibold)).monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 0)
            if let p = ledger.budgetProgress {
                Text("Presupuesto: \(p.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(p > 1 ? Color.red : fg.opacity(0.7))
            } else {
                Text("Faltan \(money(ledger.remainingThisMonth, st.homeCurrency, false))")
                    .font(.caption2.weight(.semibold))
                    .opacity(0.7)
            }
        }
        .widgetURL(URL(string: "cuota://stats"))
    }
}

// MARK: - Pantalla bloqueada

struct LockScreenView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CuotaEntry

    var body: some View {
        let list = entry.upcoming
        Group {
            if let c = list.first {
                switch family {
                case .accessoryCircular: circular(c)
                case .accessoryInline:
                    Text("\(c.sub.name) \(countdownText(c.date, from: entry.date).lowercased()) · \(money(c.amount, c.sub.currency, false))")
                default: rectangular(c)
                }
            } else {
                switch family {
                case .accessoryInline: Text("Cuota: todo pagado")
                default:
                    VStack(spacing: 1) {
                        Image(systemName: "checkmark.seal.fill")
                        Text("Al día").font(.caption2)
                    }
                }
            }
        }
        .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        .widgetURL(list.first.map { subURL($0.sub) })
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

    private func rectangular(_ c: Charge) -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(c.sub.name).font(.headline).lineLimit(1)
                Text(countdownText(c.date, from: entry.date) + " · " + Fmt.shortDate(c.date)).font(.caption)
                Text(money(c.amount, c.sub.currency, entry.settings.showCents)).font(.caption.weight(.semibold)).monospacedDigit()
            }
            Spacer(minLength: 0)
            Button(intent: MarkPaidIntent(subID: c.sub.id.uuidString, due: Billing.dayKey(c.date))) {
                Image(systemName: "checkmark.circle").font(.title2)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Agregar gasto

struct QuickAddView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CuotaEntry

    var body: some View {
        let accent = Color(hex: entry.settings.accentHex)
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "plus").font(.title.weight(.bold))
                }
            case .accessoryRectangular:
                HStack {
                    Image(systemName: "plus.circle.fill").font(.title)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Nuevo gasto").font(.headline)
                        Text("Cuota").font(.caption)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Text("Agregar gasto").font(.headline).foregroundStyle(.white)
                    Text("\(entry.ledger.recurringActive.count) activas · \(money(entry.ledger.monthlyTotal, entry.settings.homeCurrency, false))/mes")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall {
                Palette.gradient(entry.settings.accentHex)
            } else {
                AccessoryWidgetBackground()
            }
        }
        .widgetURL(addURL)
        .tint(accent)
    }
}

// MARK: - Configuración de widgets

struct MainWidget: Widget {
    let kind = "CuotaMain"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CuotaWidgetConfig.self, provider: ConfigProvider()) { entry in
            MainWidgetView(entry: entry)
        }
        .configurationDisplayName("Cuota")
        .description("Próximos cobros, pendientes, quién te debe o el gasto del mes. Mantén presionado › Editar widget para cambiarlo.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct LockScreenWidget: Widget {
    let kind = "CuotaLockScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StaticProvider()) { entry in
            LockScreenView(entry: entry)
        }
        .configurationDisplayName("Próximo cobro")
        .description("Cuenta regresiva al siguiente cobro; márcalo pagado desde la pantalla bloqueada.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct QuickAddWidget: Widget {
    let kind = "CuotaQuickAdd"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StaticProvider()) { entry in
            QuickAddView(entry: entry)
        }
        .configurationDisplayName("Agregar gasto")
        .description("Abre Cuota directo para registrar un gasto nuevo.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

/// Control para el Centro de Control y los botones de la pantalla bloqueada (iOS 18+).
@available(iOS 18.0, *)
struct AddExpenseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "CuotaAddControl") {
            ControlWidgetButton(action: OpenAddExpenseIntent()) {
                Label("Nuevo gasto", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Nuevo gasto")
        .description("Abre Cuota para registrar un gasto.")
    }
}

@main
struct CuotaWidgetBundle: WidgetBundle {
    var body: some Widget {
        SelectedWidgets().body
        NextChargeWidget()
        MonthSpendWidget()
        UpcomingFourWidget()
        SummaryWidget()
        MainWidget()
        LockScreenWidget()
        QuickAddWidget()
        if #available(iOS 18.0, *) {
            AddExpenseControl()
        }
    }
}
