import SwiftUI

/// Formas de ver las próximas citas.
enum StudioLayout: String, CaseIterable, Identifiable {
    case line = "Línea"
    case deck = "Baraja"
    case wallet = "Cartera"
    case list = "Lista"
    case compact = "Compacta"
    case grid = "Cuadrícula"
    case stack = "Mazo"
    var id: String { rawValue }
}

/// Qué pantalla del Estudio se abre encima.
enum StudioSheet: Identifiable {
    case job(UUID)
    case quote(StudioJob?)
    case prices
    case stock

    var id: String {
        switch self {
        case .job(let id): return "job-\(id.uuidString)"
        case .quote(let job): return "quote-\(job?.id.uuidString ?? "new")"
        case .prices: return "prices"
        case .stock: return "stock"
        }
    }
}

enum StudioStyle {
    /// Colores de las tarjetas de citas; la primera usa el color de acento.
    static func gradient(_ index: Int, accent: String) -> LinearGradient {
        let pairs = [("#C0266F", "#7C1650"), ("#C2410C", "#7C2408"), ("#0F766E", "#0B4A46"), ("#1D4ED8", "#152E7A")]
        let slot = index % (pairs.count + 1)
        if slot == 0 {
            return Palette.gradient(accent)
        }
        let pair = pairs[slot - 1]
        return LinearGradient(colors: [Color(hex: pair.0), Color(hex: pair.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func color(_ kind: StudioKind) -> Color { kind == .tattoo ? .accentColor : .blue }

    static func weekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated)).replacingOccurrences(of: ".", with: "").uppercased()
    }

    static func day(_ date: Date) -> String { "\(Billing.cal.component(.day, from: date))" }

    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    static func when(_ job: StudioJob) -> String {
        if job.delivered { return "Entregado" }
        let days = Billing.daysUntil(job.date)
        if days < 0 { return "Atrasado" }
        return Fmt.relativeDay(job.date)
    }
}

/// Barra de cuánto se ha pagado: amarilla con anticipo, verde al completar.
struct PayBar: View {
    let job: StudioJob
    var height: CGFloat = 6
    var onColor = false

    var body: some View {
        let done = job.fullyPaid
        let fill: Color = done ? (onColor ? Color(hex: "#4ADE80") : .green) : (onColor ? Color(hex: "#FFD60A") : .yellow)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(onColor ? Color.white.opacity(0.25) : Color.secondary.opacity(0.25))
                    Capsule().fill(fill).frame(width: geo.size.width * CGFloat(job.percent) / 100)
                }
            }
            .frame(height: height)
            Text(job.paymentLabel)
                .font(.caption2.weight(.bold))
                .foregroundStyle(onColor ? Color.white : (done ? Color.green : Color.secondary))
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pago \(job.paymentLabel)")
    }
}

/// Pestaña para el trabajo como artista (tatuajes y dibujos).
struct StudioView: View {
    @EnvironmentObject var store: AppStore

    @AppStorage("cuota.studio.layout") private var layoutRaw = StudioLayout.line.rawValue
    @State private var kindFilter: StudioKind? = nil
    @State private var sheet: StudioSheet? = nil
    @State private var centered: UUID? = nil
    @State private var stackTop = 0

    private var st: AppSettings { store.data.settings }
    private var layout: StudioLayout { StudioLayout(rawValue: layoutRaw) ?? .line }
    private func money(_ v: Double) -> String { Fmt.money(v, st.homeCurrency, cents: false) }

    var body: some View {
        let studio = store.data.studio
        let active = studio.active
        let tattoos = active.filter { $0.kind == .tattoo }
        let drawings = active.filter { $0.kind == .drawing }
        let done = studio.finished.filter { kindFilter == nil || $0.kind == kindFilter }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    hero(studio)
                    if studio.jobs.isEmpty {
                        empty
                    }
                    if kindFilter != .drawing && !studio.jobs.isEmpty {
                        appointments(tattoos)
                    }
                    if kindFilter != .tattoo && !studio.jobs.isEmpty {
                        deliveries(drawings)
                    }
                    if !done.isEmpty {
                        finishedList(done)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarSpace()
            .background(ThemeBackground(theme: st.background))
            .navigationTitle("Estudio")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Mostrar", selection: $kindFilter) {
                            Text("Todo").tag(StudioKind?.none)
                            Text("Solo tatuajes").tag(StudioKind?.some(.tattoo))
                            Text("Solo dibujos").tag(StudioKind?.some(.drawing))
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filtrar")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { sheet = .stock } label: { Image(systemName: "photo.artframe") }
                        .accessibilityLabel("Stock de cuadros")
                    Button { sheet = .prices } label: { Image(systemName: "dollarsign.circle") }
                        .accessibilityLabel("Mis precios")
                    Button { sheet = .quote(nil) } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Nuevo encargo")
                }
            }
            .sheet(item: $sheet) { item in
                Group {
                    switch item {
                    case .job(let id): StudioJobView(jobID: id)
                    case .quote(let job): StudioQuoteView(editing: job)
                    case .prices: StudioPricesView()
                    case .stock: StudioStockView()
                    }
                }
                .environmentObject(store)
                .environmentObject(CalendarManager.shared)
            }
        }
    }

    // MARK: - Resumen

    private func hero(_ studio: StudioData) -> some View {
        let now = Date()
        let month = now.formatted(.dateTime.month(.abbreviated))
        let drawings = studio.pending(.drawing, inMonthOf: now, calendar: Billing.cal)
        let tattoos = studio.pending(.tattoo, inMonthOf: now, calendar: Billing.cal)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ganado este mes").font(.subheadline.weight(.semibold))
                    Text(money(studio.earned(inMonthOf: now, calendar: Billing.cal)))
                        .font(.system(size: 32, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    Text("Pendientes en \(month)").font(.caption2.weight(.semibold))
                    HStack(spacing: 5) {
                        pill("\(drawings) \(drawings == 1 ? "dibujo" : "dibujos")")
                        pill("\(tattoos) \(tattoos == 1 ? "tatuaje" : "tatuajes")")
                    }
                }
            }
            HStack(spacing: 8) {
                box("Por cobrar", money(studio.toCollect))
                box("Sin anticipo", "\(studio.withoutDeposit)")
                box("Activos", "\(studio.active.count)")
            }
        }
        .foregroundStyle(Palette.textColor(on: st.accentHex))
        .padding(18)
        .background(Palette.gradient(st.accentHex), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.16), in: Capsule())
    }

    private func box(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.weight(.semibold))
            Text(value).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "paintbrush.pointed.fill").font(.system(size: 40)).foregroundStyle(.tint)
            Text("Aún no tienes encargos").font(.headline)
            Text("Cotiza el primero y aquí verás tus citas, entregas y anticipos. Revisa antes tus precios con el botón $.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Nueva cotización") { sheet = .quote(nil) }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .panel(st.surface)
    }

    // MARK: - Citas

    private func open(_ job: StudioJob) { sheet = .job(job.id) }

    @ViewBuilder private func appointments(_ jobs: [StudioJob]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Próximas citas").font(.headline)
            Spacer()
            Text("\(jobs.count) \(jobs.count == 1 ? "agendada" : "agendadas")")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(StudioLayout.allCases) { option in
                    let on = option == layout
                    Button {
                        withAnimation(.snappy) { layoutRaw = option.rawValue }
                    } label: {
                        Text(option.rawValue)
                            .font(.footnote.weight(.bold))
                            .padding(.horizontal, 15)
                            .frame(height: 40)
                            .background(on ? Color.accentColor : Color.secondary.opacity(0.16), in: Capsule())
                            .foregroundStyle(on ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if jobs.isEmpty {
            Text("Sin tatuajes agendados.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            switch layout {
            case .line: lineLayout(jobs)
            case .deck: deckLayout(jobs)
            case .wallet: walletLayout(jobs)
            case .list: listLayout(jobs)
            case .compact: compactLayout(jobs)
            case .grid: gridLayout(jobs)
            case .stack: stackLayout(jobs)
            }
        }
    }

    private func lineLayout(_ jobs: [StudioJob]) -> some View {
        VStack(spacing: 0) {
            ForEach(jobs) { job in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(StudioStyle.weekday(job.date)) \(StudioStyle.day(job.date))").font(.caption.weight(.bold))
                        Text(StudioStyle.time(job.date)).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(width: 60, alignment: .trailing)
                    .padding(.top, 14)
                    ZStack(alignment: .top) {
                        Rectangle().fill(Color.secondary.opacity(0.3)).frame(width: 2)
                        Circle().fill(Color.accentColor).frame(width: 12, height: 12).padding(.top, 17)
                    }
                    .frame(width: 14)
                    Button { open(job) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(job.title).font(.subheadline.weight(.bold))
                            Text("\(job.clientName) · \(job.hours) h").font(.caption).foregroundStyle(.secondary)
                            PayBar(job: job)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .panel(st.surface)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func deckLayout(_ jobs: [StudioJob]) -> some View {
        let current = jobs.first { $0.id == centered } ?? jobs[0]
        return VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) {
                    ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                        Button { open(job) } label: {
                            VStack {
                                Text(StudioStyle.when(job))
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.white, in: Capsule())
                                    .foregroundStyle(Color.black)
                                Spacer()
                                Text(StudioStyle.weekday(job.date)).font(.footnote.weight(.bold))
                                Text(StudioStyle.day(job.date)).font(.system(size: 56, weight: .heavy))
                                Spacer()
                                Text(job.title).font(.subheadline.weight(.heavy)).lineLimit(1)
                            }
                            .foregroundStyle(Color.white)
                            .padding(14)
                            .frame(width: 170, height: 204)
                            .background(StudioStyle.gradient(index, accent: st.accentHex),
                                        in: RoundedRectangle(cornerRadius: 34, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .scrollTransition(axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.82)
                                .opacity(phase.isIdentity ? 1 : 0.55)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .frame(height: 210)
            .contentMargins(.horizontal, 92, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $centered)

            Button { open(current) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(current.title).font(.subheadline.weight(.heavy))
                    Text("\(current.clientName) · \(StudioStyle.time(current.date)) · \(current.hours) h")
                        .font(.caption).foregroundStyle(.secondary)
                    PayBar(job: current)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .panel(st.surface)
            }
            .buttonStyle(.plain)
        }
    }

    private func walletLayout(_ jobs: [StudioJob]) -> some View {
        VStack(spacing: -12) {
            ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                Button { open(job) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(job.title).lineLimit(1)
                            Spacer()
                            Text("\(StudioStyle.weekday(job.date)) \(StudioStyle.day(job.date))")
                        }
                        .font(.subheadline.weight(.heavy))
                        Text("\(job.clientName) · \(StudioStyle.time(job.date))").font(.caption.weight(.semibold))
                        PayBar(job: job, onColor: true)
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 16)
                    .padding(.top, 13)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(StudioStyle.gradient(index, accent: st.accentHex),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: -3)
                }
                .buttonStyle(.plain)
                .zIndex(Double(index))
            }
        }
    }

    private func listLayout(_ jobs: [StudioJob]) -> some View {
        VStack(spacing: 10) {
            ForEach(jobs) { job in
                Button { open(job) } label: {
                    HStack(spacing: 10) {
                        VStack(spacing: 0) {
                            Text(StudioStyle.weekday(job.date)).font(.caption2.weight(.bold)).foregroundStyle(.tint)
                            Text(StudioStyle.day(job.date)).font(.title2.weight(.heavy))
                        }
                        .frame(width: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(job.title).font(.subheadline.weight(.bold)).lineLimit(1)
                            Text("\(job.clientName) · \(StudioStyle.time(job.date))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        PayBar(job: job).frame(width: 74)
                    }
                    .padding(14)
                    .panel(st.surface)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func compactLayout(_ jobs: [StudioJob]) -> some View {
        VStack(spacing: 0) {
            ForEach(jobs) { job in
                Button { open(job) } label: {
                    HStack(spacing: 8) {
                        Text("\(StudioStyle.weekday(job.date)) \(StudioStyle.day(job.date))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tint)
                            .frame(width: 56, alignment: .leading)
                        Text(job.title).font(.footnote.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Text(StudioStyle.time(job.date)).font(.caption).foregroundStyle(.secondary)
                        Text(job.fullyPaid ? "✓" : "\(job.percent)%")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(job.fullyPaid ? Color.green : Color.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if job.id != jobs.last?.id { Divider() }
            }
        }
        .padding(.horizontal, 14)
        .panel(st.surface)
    }

    private func gridLayout(_ jobs: [StudioJob]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                Button { open(job) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top) {
                            Text(StudioStyle.day(job.date)).font(.system(size: 30, weight: .heavy))
                            Spacer()
                            Text(StudioStyle.weekday(job.date)).font(.caption.weight(.bold))
                        }
                        Spacer(minLength: 0)
                        Text(job.title).font(.footnote.weight(.heavy)).lineLimit(1)
                        Text("\(job.clientName) · \(StudioStyle.time(job.date))").font(.caption2.weight(.semibold)).lineLimit(1)
                        PayBar(job: job, height: 5, onColor: true)
                    }
                    .foregroundStyle(Color.white)
                    .padding(12)
                    .frame(height: 150)
                    .background(StudioStyle.gradient(index, accent: st.accentHex),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stackLayout(_ jobs: [StudioJob]) -> some View {
        let count = jobs.count
        let top = stackTop % count
        return VStack(spacing: 10) {
            ZStack(alignment: .top) {
                ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                    let depth = (index - top + count) % count
                    let level = CGFloat(min(depth, 3))
                    stackCard(job, index: index)
                        .padding(.horizontal, level * 10)
                        .offset(y: 36 - level * 12)
                        .opacity(depth > 3 ? 0 : 1)
                        .zIndex(Double(count - depth))
                }
            }
            .frame(height: 236, alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { stackTop = top + 1 } }
            HStack {
                Text("Toca la tarjeta para pasar").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Ver detalle") { open(jobs[top]) }.font(.footnote.weight(.bold))
            }
        }
    }

    private func stackCard(_ job: StudioJob, index: Int) -> some View {
        VStack(alignment: .leading) {
            Text(StudioStyle.when(job)).font(.footnote.weight(.bold))
            Spacer()
            Text("\(StudioStyle.weekday(job.date)) \(StudioStyle.day(job.date))").font(.system(size: 42, weight: .heavy))
            Spacer()
            Text(job.title).font(.headline.weight(.heavy)).lineLimit(1)
            Text("\(job.clientName) · \(StudioStyle.time(job.date))").font(.footnote.weight(.semibold))
            PayBar(job: job, onColor: true)
        }
        .foregroundStyle(Color.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 196)
        .background(StudioStyle.gradient(index, accent: st.accentHex),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 9, y: 6)
    }

    // MARK: - Dibujos y terminados

    @ViewBuilder private func deliveries(_ jobs: [StudioJob]) -> some View {
        Text("Dibujos por entregar").font(.headline)
        if jobs.isEmpty {
            Text("Sin dibujos pendientes.").font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(jobs) { job in
            Button { open(job) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(job.title).font(.subheadline.weight(.bold)).lineLimit(1)
                        Spacer()
                        deadline(job)
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(job.clientName) · \(job.color ? "color" : "blanco y negro")")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text("Resta").font(.caption).foregroundStyle(.secondary)
                        Text(money(job.remaining)).font(.subheadline.weight(.bold)).foregroundStyle(.green)
                    }
                    PayBar(job: job)
                }
                .padding(14)
                .panel(st.surface)
            }
            .buttonStyle(.plain)
        }
    }

    private func deadline(_ job: StudioJob) -> some View {
        let days = Billing.daysUntil(job.date)
        let color: Color = job.delivered ? .green : (days <= 3 ? .red : .secondary)
        return Text(StudioStyle.when(job)).font(.footnote.weight(.bold)).foregroundStyle(color)
    }

    private func finishedList(_ jobs: [StudioJob]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Entregados y pagados").font(.headline)
            VStack(spacing: 0) {
                ForEach(jobs.prefix(20)) { job in
                    Button { open(job) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(job.title).font(.footnote.weight(.semibold)).lineLimit(1)
                                Text(job.clientName).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(money(job.total)).font(.footnote.weight(.bold)).monospacedDigit()
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .panel(st.surface)
        }
    }
}
