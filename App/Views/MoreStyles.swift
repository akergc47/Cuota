import SwiftUI

// MARK: - Baraja (carrusel de cartas con panel de detalle)

struct CarouselStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    @State private var current: UUID? = nil
    /// Cuánto se ha arrastrado, medido en tarjetas.
    @State private var drag: CGFloat = 0
    @State private var horizontal: Bool? = nil

    private var selected: Subscription? {
        subs.first { $0.id == current } ?? subs.first
    }

    private var index: Int { subs.firstIndex { $0.id == current } ?? 0 }

    /// Escalas según la distancia al centro, como el carrusel de AIO.
    private static let scales: [CGFloat] = [1.08, 0.88, 0.76, 0.66, 0.58]

    private func scale(_ distance: CGFloat) -> CGFloat {
        let table = CarouselStyleView.scales
        let i = min(Int(distance), table.count - 1)
        let j = min(i + 1, table.count - 1)
        return table[i] + (table[j] - table[i]) * min(1, max(0, distance - CGFloat(i)))
    }

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                let card = min(240, geo.size.width * 0.58)
                let height = card * 1.36
                let step = card * 0.44
                let position = CGFloat(index) - drag
                ZStack {
                    ForEach(Array(subs.enumerated()), id: \.element.id) { i, sub in
                        let k = CGFloat(i) - position
                        let distance = abs(k)
                        if distance <= 4.5 {
                            CarouselCard(sub: sub, live: i == index, focused: i == index)
                                .frame(width: card, height: height)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                                        .fill(Color.black.opacity(Double(min(0.55, distance * 0.24))))
                                        .allowsHitTesting(false)
                                )
                                .scaleEffect(scale(distance))
                                .rotation3DEffect(.degrees(Double(max(-1, min(1, k))) * -18), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                                .offset(x: k * step + max(-1, min(1, k)) * card * 0.14)
                                .zIndex(Double(10 - distance))
                                .onTapGesture {
                                    if i == index { onOpen(sub.id) } else { select(i) }
                                }
                                .contextMenu { SubMenuItems(sub: sub) }
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            // Solo reacciona a arrastres horizontales, para no frenar el desplazamiento de la pantalla.
                            if horizontal == nil {
                                horizontal = abs(value.translation.width) > abs(value.translation.height)
                            }
                            if horizontal == true { drag = value.translation.width / (step * 1.4) }
                        }
                        .onEnded { value in
                            defer { horizontal = nil }
                            guard horizontal == true else { return }
                            let moved = value.predictedEndTranslation.width / (step * 1.4)
                            let jump = Int((-moved).rounded())
                            select(index + max(-3, min(3, jump)))
                        }
                )
            }
            .frame(height: 360)
            .padding(.horizontal, -16)

            dots

            if let s = selected {
                CarouselDetailPanel(sub: s, onOpen: onOpen)
                    .id(s.id)
                    .transition(.opacity)
            }
        }
        .sensoryFeedback(.selection, trigger: current)
        .onAppear {
            if current == nil || !subs.contains(where: { $0.id == current }) { current = subs.first?.id }
        }
        .onChange(of: subs.map(\.id)) {
            if !subs.contains(where: { $0.id == current }) { current = subs.first?.id }
        }
    }

    private func select(_ i: Int) {
        guard !subs.isEmpty else { return }
        let clamped = max(0, min(subs.count - 1, i))
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            current = subs[clamped].id
            drag = 0
        }
    }

    private var dots: some View {
        let index = subs.firstIndex { $0.id == current } ?? 0
        let total = subs.count
        let window = 9
        let start = max(0, min(index - window / 2, total - window))
        let end = min(total, start + window)
        return HStack(spacing: 5) {
            ForEach(start..<end, id: \.self) { i in
                Capsule()
                    .fill(i == index ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: i == index ? 18 : 6, height: 6)
            }
        }
        .animation(.snappy, value: index)
    }
}

struct CarouselCard: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    var live = false
    var focused = false

    var body: some View {
        let st = store.data.settings
        let fg = cardForeground(sub.colorHex, st.surface)
        let due = Billing.due(sub)
        VStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: sub.isShared ? "person.2" : (due?.overdue == true ? "exclamationmark.triangle.fill" : "clock"))
                Text(pillText(due))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.black.opacity(0.8))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.92), in: Capsule())

            Spacer(minLength: 0)
            Icon3DView(sub: sub, size: 148, live: live)
                .shadow(color: .black.opacity(0.25), radius: 12, y: 10)
            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Text(sub.name)
                    .font(.title2.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(subtitle(st))
                    .font(.caption.weight(.semibold))
                    .opacity(0.85)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(fg)
        .surface(sub.colorHex, st.surface, radius: 30)
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(Color.primary.opacity(focused ? 0.9 : 0), lineWidth: 3)
                .padding(-6)
        )
        .shadow(color: Color(hex: sub.colorHex).opacity(0.35), radius: 16, y: 10)
    }

    private func pillText(_ due: Billing.Due?) -> String {
        guard let due else { return sub.status == .active ? "Pagado" : sub.status.label }
        if Billing.isPaid(sub, on: due.date) { return "Pagado" }
        if due.overdue { return "Vencido" }
        if sub.trialIsRunning { return "Prueba · " + Fmt.relativeDay(due.date) }
        return Fmt.relativeLong(due.date)
    }

    private func subtitle(_ st: AppSettings) -> String {
        var parts: [String] = []
        if sub.isShared && !sub.members.isEmpty { parts.append("Compartida entre \(sub.members.count + 1)") }
        else { parts.append(sub.cycleDescription) }
        if sub.currency != st.homeCurrency { parts.append("Se cobra en \(sub.currency)") }
        else if sub.isShared { parts.append(sub.currency) }
        return parts.joined(separator: " · ")
    }
}

struct CarouselDetailPanel: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    let onOpen: (UUID) -> Void

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let due = Billing.due(sub)
        let upcoming = Billing.upcoming(sub, count: 3)
        let chargeAmount = due.map { Billing.chargeAmount(sub, on: $0.date) } ?? Billing.typicalAmount(sub)
        let mine = sub.isShared ? max(0, chargeAmount - sub.othersShare) : chargeAmount

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(headerText(due))
                        .font(.caption2.weight(.semibold))
                        .kerning(1)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text((sub.isVariable ? "≈ " : "") + Fmt.money(mine, sub.currency, cents: st.showCents))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(sub.currency).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    if sub.kind != .oneTime {
                        Text("\(Fmt.money(ledger.monthly(sub), st.homeCurrency, cents: st.showCents)) al mes en promedio · \(sub.cycleDescription.lowercased())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Button { onOpen(sub.id) } label: {
                    HStack(spacing: 4) {
                        Text("Ver detalle")
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.systemBackground))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.primary, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if upcoming.count > 1 {
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        let step = geo.size.width / CGFloat(max(1, upcoming.count))
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 2)
                            ForEach(Array(upcoming.enumerated()), id: \.offset) { i, _ in
                                Circle()
                                    .fill(i == 0 ? Color.green : Color.secondary.opacity(0.4))
                                    .frame(width: 8, height: 8)
                                    .offset(x: CGFloat(i) * step)
                            }
                        }
                    }
                    .frame(height: 8)
                    HStack(spacing: 0) {
                        ForEach(upcoming, id: \.self) { d in
                            Text(d.formatted(.dateTime.day().month(.abbreviated).year()))
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }

            Divider()
            if sub.isShared && !sub.members.isEmpty {
                row("Compartida · \(sub.members.count) \(sub.members.count == 1 ? "persona" : "personas")",
                    value: "Te deben \(Fmt.money(owed, sub.currency, cents: st.showCents))")
                Divider()
            }
            row("Pagas con", value: sub.paymentLabel.isEmpty ? sub.paymentMethod.label : sub.paymentLabel)
            Divider()
            HStack(spacing: 8) {
                if let due, !Billing.isPaid(sub, on: due.date) {
                    Button {
                        if sub.isVariable {
                            onOpen(sub.id)
                        } else {
                            store.markPaid(sub.id, due: due.date)
                            store.showToast("Pago registrado")
                        }
                    } label: {
                        Label("Marcar pagado", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.green)
                }
                Menu {
                    Picker("¿Cuánto la usas?", selection: Binding(
                        get: { sub.usage },
                        set: { store.setUsage(sub.id, $0) })) {
                        ForEach(UsageLevel.allCases) { u in Text(u.label).tag(u) }
                    }
                } label: {
                    Label(sub.usage == .unknown ? "¿Cuánto la usas?" : sub.usage.label, systemImage: "gauge.with.dots.needle.33percent")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(18)
        .panel(st.surface, radius: 24)
    }

    private var owed: Double {
        guard let period = Billing.currentPeriod(sub) else { return 0 }
        let key = Billing.dayKey(period)
        return sub.members.filter { !$0.paidPeriods.contains(key) }.reduce(0) { $0 + $1.share }
    }

    private func headerText(_ due: Billing.Due?) -> String {
        let who = sub.isShared ? "PAGAS TÚ" : "PAGAS"
        guard let due else { return who }
        let date = due.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()).uppercased()
        return "\(due.overdue ? "VENCIDO" : who) · \(date)"
    }

    private func row(_ label: String, value: String) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline.weight(.semibold))
        }
    }
}

// MARK: - Compacta (muchas a la vista)

struct CompactStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        let st = store.data.settings
        VStack(spacing: 0) {
            ForEach(subs) { sub in
                Button { onOpen(sub.id) } label: {
                    HStack(spacing: 10) {
                        ServiceIconView(sub: sub, size: 26)
                        Text(sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 6)
                        if let due = Billing.due(sub) {
                            Text(due.overdue ? "Vencido" : Fmt.shortDate(due.date))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(due.overdue ? Color.red : Color.secondary)
                        }
                        Text(Fmt.money(Billing.due(sub).map { Billing.chargeAmount(sub, on: $0.date) } ?? sub.amount,
                                       sub.currency, cents: st.showCents))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .frame(minWidth: 80, alignment: .trailing)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { SubMenuItems(sub: sub) }
                if sub.id != subs.last?.id { Divider().padding(.leading, 48) }
            }
        }
        .padding(.vertical, 4)
        .panel(st.surface, radius: 18)
    }
}

// MARK: - Línea de tiempo (cobros agrupados por semana y mes)

struct TimelineStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    struct TimelineSection: Identifiable {
        var id: String { title }
        let title: String
        var charges: [Charge]
    }

    private func sections(_ ledger: Ledger) -> [TimelineSection] {
        let cal = Billing.cal
        let today = cal.startOfDay(for: Date())
        let horizon = cal.date(byAdding: .day, value: 120, to: today) ?? today
        let ids = Set(subs.map(\.id))
        let charges = ledger.charges(from: today, to: horizon).filter { ids.contains($0.sub.id) }
        let thisWeekEnd = cal.dateInterval(of: .weekOfYear, for: today)?.end ?? today
        let nextWeekEnd = cal.date(byAdding: .day, value: 7, to: thisWeekEnd) ?? thisWeekEnd
        var result: [TimelineSection] = []
        var shown = Set<UUID>()
        for c in charges {
            let title: String
            if c.date < thisWeekEnd { title = "Esta semana" }
            else if c.date < nextWeekEnd { title = "La próxima semana" }
            else { title = Fmt.monthTitle(c.date) }
            if let last = result.indices.last, result[last].title == title {
                result[last].charges.append(c)
            } else {
                result.append(TimelineSection(title: title, charges: [c]))
            }
            shown.insert(c.sub.id)
        }
        // Lo que se cobra más adelante (anuales, por ejemplo).
        var later: [Charge] = []
        for s in subs where !shown.contains(s.id) {
            if let d = Billing.due(s)?.date {
                let amt = Billing.chargeAmount(s, on: d)
                later.append(Charge(sub: s, date: d, amount: amt, homeAmount: ledger.toHome(amt, s.currency)))
            }
        }
        if !later.isEmpty { result.append(TimelineSection(title: "Más adelante", charges: later.sorted { $0.date < $1.date })) }
        return result
    }

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        VStack(alignment: .leading, spacing: 18) {
            ForEach(sections(ledger)) { section in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(section.title).font(.headline)
                        Spacer()
                        Text(Fmt.money(section.charges.reduce(0) { $0 + $1.homeAmount }, st.homeCurrency, cents: st.showCents))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    VStack(spacing: 0) {
                        ForEach(section.charges) { c in
                            Button { onOpen(c.sub.id) } label: {
                                HStack(spacing: 12) {
                                    VStack(spacing: 0) {
                                        Text("\(Billing.cal.component(.day, from: c.date))").font(.title3.weight(.bold)).monospacedDigit()
                                        Text(c.date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                    }
                                    .frame(width: 40)
                                    Rectangle().fill(Color(hex: c.sub.colorHex)).frame(width: 3).clipShape(Capsule())
                                    ServiceIconView(sub: c.sub, size: 32)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text(Billing.isPaid(c.sub, on: c.date) ? "Pagado" : c.sub.cycleDescription)
                                            .font(.caption)
                                            .foregroundStyle(Billing.isPaid(c.sub, on: c.date) ? Color.green : Color.secondary)
                                    }
                                    Spacer(minLength: 6)
                                    Text(Fmt.money(c.amount, c.sub.currency, cents: st.showCents))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu { SubMenuItems(sub: c.sub) }
                        }
                    }
                    .padding(.vertical, 4)
                    .panel(st.surface, radius: 18)
                }
            }
        }
    }
}

// MARK: - Mosaico (cada cuadro mide lo que pesa en tu gasto)

enum Treemap {
    static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        var result = Array(repeating: CGRect.zero, count: values.count)
        func split(_ idx: [Int], _ r: CGRect) {
            guard !idx.isEmpty else { return }
            if idx.count == 1 { result[idx[0]] = r; return }
            let total = idx.reduce(0.0) { $0 + values[$1] }
            var acc = 0.0
            var cut = 1
            for (k, i) in idx.enumerated() {
                acc += values[i]
                if acc >= total / 2 {
                    cut = max(1, min(idx.count - 1, k + 1))
                    break
                }
            }
            let a = Array(idx[..<cut])
            let b = Array(idx[cut...])
            let fa = a.reduce(0.0) { $0 + values[$1] } / max(total, 0.0001)
            if r.width >= r.height {
                let w = r.width * CGFloat(fa)
                split(a, CGRect(x: r.minX, y: r.minY, width: w, height: r.height))
                split(b, CGRect(x: r.minX + w, y: r.minY, width: r.width - w, height: r.height))
            } else {
                let h = r.height * CGFloat(fa)
                split(a, CGRect(x: r.minX, y: r.minY, width: r.width, height: h))
                split(b, CGRect(x: r.minX, y: r.minY + h, width: r.width, height: r.height - h))
            }
        }
        split(Array(values.indices), rect)
        return result
    }
}

struct MosaicStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let items = subs.map { s -> (Subscription, Double) in
            let m = s.kind == .oneTime ? ledger.toHome(s.amount, s.currency) / 12 : ledger.monthly(s)
            return (s, max(m, 0.0001))
        }
        .sorted { $0.1 > $1.1 }
        let total = max(items.reduce(0) { $0 + $1.1 }, 0.0001)
        let height = min(620, max(280, CGFloat(items.count) * 52))

        GeometryReader { geo in
            let minimum = total * 0.025
            let rects = Treemap.layout(items.map { max($0.1, minimum) }, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(items.enumerated()), id: \.element.0.id) { i, item in
                    let r = rects[i]
                    MosaicTile(sub: item.0, monthly: item.1, share: item.1 / total, size: r.size)
                        .frame(width: max(0, r.width - 5), height: max(0, r.height - 5))
                        .offset(x: r.minX + 2.5, y: r.minY + 2.5)
                        .onTapGesture { onOpen(item.0.id) }
                        .contextMenu { SubMenuItems(sub: item.0) }
                }
            }
        }
        .frame(height: height)
        .overlay(alignment: .bottomTrailing) {
            Text("Tamaño = gasto mensual (\(Fmt.money(total, st.homeCurrency, cents: false)))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .offset(y: 18)
        }
        .padding(.bottom, 18)
    }
}

struct MosaicTile: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    let monthly: Double
    let share: Double
    let size: CGSize

    var body: some View {
        let st = store.data.settings
        let fg = cardForeground(sub.colorHex, st.surface)
        let big = size.width > 140 && size.height > 110
        let tiny = size.width < 70 || size.height < 56
        VStack(alignment: .leading, spacing: 4) {
            if !tiny {
                ServiceIconView(sub: sub, size: big ? 38 : 24)
            }
            Spacer(minLength: 0)
            Text(tiny ? Palette.monogram(sub.name) : sub.name)
                .font(big ? .headline : .caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !tiny {
                Text(Fmt.money(monthly, st.homeCurrency, cents: false) + "/mes")
                    .font(big ? .subheadline.weight(.semibold) : .caption2.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if big {
                    Text(share.formatted(.percent.precision(.fractionLength(0))) + " de tu gasto")
                        .font(.caption2.weight(.medium))
                        .opacity(0.8)
                }
            }
        }
        .padding(tiny ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(fg)
        .surface(sub.colorHex, st.surface, radius: 14)
    }
}
