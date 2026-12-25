import SwiftUI

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Monto en su moneda y, si es otra, el equivalente en tu moneda principal.
struct AmountStack: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    var alignment: HorizontalAlignment = .trailing
    var big = false

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let amount = Billing.due(sub).map { Billing.chargeAmount(sub, on: $0.date) } ?? Billing.typicalAmount(sub)
        VStack(alignment: alignment, spacing: 1) {
            Text((sub.isVariable ? "≈ " : "") + Fmt.money(amount, sub.currency, cents: st.showCents))
                .font(big ? .title2.weight(.bold) : .headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if sub.currency != st.homeCurrency {
                Text("≈ " + Fmt.money(ledger.toHome(amount, sub.currency), st.homeCurrency, cents: st.showCents))
                    .font(.caption2.weight(.medium))
                    .opacity(0.75)
                    .lineLimit(1)
            }
        }
    }
}

/// Acciones rápidas al mantener presionada una tarjeta.
struct SubMenuItems: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    var allowPay = true

    var body: some View {
        if allowPay, let due = Billing.due(sub), !Billing.isPaid(sub, on: due.date) {
            Button {
                store.markPaid(sub.id, due: due.date)
                store.showToast("\(sub.name): pago registrado")
            } label: { Label("Marcar como pagado", systemImage: "checkmark.circle") }
        }
        if !sub.payments.isEmpty {
            Button { store.undoLastPayment(sub.id) } label: { Label("Deshacer último pago", systemImage: "arrow.uturn.backward") }
        }
        Divider()
        if sub.status == .active {
            Button { store.setStatus(sub.id, .paused) } label: { Label("Pausar", systemImage: "pause.circle") }
            Button(role: .destructive) { store.setStatus(sub.id, .cancelled) } label: { Label("Marcar como cancelada", systemImage: "xmark.circle") }
        } else {
            Button { store.setStatus(sub.id, .active) } label: { Label("Reactivar", systemImage: "play.circle") }
        }
        UsageMenu(sub: sub)
        Button { store.duplicate(sub.id) } label: { Label("Duplicar", systemImage: "plus.square.on.square") }
    }
}

/// Submenú “¿Cuánto la usas?” (alimenta el cálculo de “Podrías ahorrar”).
struct UsageMenu: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription

    var body: some View {
        Menu {
            Picker("¿Cuánto la usas?", selection: Binding(
                get: { sub.usage },
                set: { store.setUsage(sub.id, $0) })) {
                ForEach(UsageLevel.allCases) { u in Text(u.label).tag(u) }
            }
        } label: {
            Label("¿Cuánto la usas? · \(sub.usage.label)", systemImage: "gauge.with.dots.needle.33percent")
        }
    }
}

// MARK: - Contenedor según el estilo elegido

struct SubscriptionCollection: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        switch store.data.settings.cardStyle {
        case .carousel: CarouselStyleView(subs: subs, onOpen: onOpen)
        case .wallet: WalletStackView(subs: subs, onOpen: onOpen)
        case .list: ListStyleView(subs: subs, onOpen: onOpen)
        case .compact: CompactStyleView(subs: subs, onOpen: onOpen)
        case .grid: GridStyleView(subs: subs, onOpen: onOpen)
        case .bars: BarsStyleView(subs: subs, onOpen: onOpen)
        case .mosaic: MosaicStyleView(subs: subs, onOpen: onOpen)
        case .timeline: TimelineStyleView(subs: subs, onOpen: onOpen)
        case .deck: DeckStyleView(subs: subs, onOpen: onOpen)
        }
    }
}

// MARK: - Cartera (tarjetas apiladas)

struct WalletCard: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    var height: CGFloat = 156

    var body: some View {
        let style = store.data.settings.surface
        let fg = cardForeground(sub.colorHex, style)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                ServiceIconView(sub: sub, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sub.name).font(.headline).lineLimit(1)
                    Text(sub.cycleDescription).font(.caption.weight(.medium)).opacity(0.8)
                }
                Spacer(minLength: 8)
                AmountStack(sub: sub)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if let due = Billing.due(sub) {
                    Label(due.overdue ? "Vencido · \(Fmt.shortDate(due.date))" : "\(Fmt.relativeDay(due.date)) · \(Fmt.shortDate(due.date))",
                          systemImage: due.overdue ? "exclamationmark.triangle.fill" : "calendar")
                } else {
                    Label(sub.status.label, systemImage: "pause.circle")
                }
                Spacer()
                if sub.trialIsRunning {
                    Text("PRUEBA").font(.caption2.weight(.heavy)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(fg.opacity(0.2), in: Capsule())
                }
                if sub.isShared { Image(systemName: "person.2.fill") }
                Image(systemName: sub.paymentMethod.symbol)
                if !sub.paymentLabel.isEmpty { Text(sub.paymentLabel).lineLimit(1) }
            }
            .font(.caption.weight(.semibold))
            .opacity(0.9)
        }
        .padding(16)
        .frame(height: height)
        .foregroundStyle(fg)
        .surface(sub.colorHex, style)
        .shadow(color: Color(hex: sub.colorHex).opacity(style == .glass ? 0.1 : 0.3), radius: 10, y: 6)
    }
}

struct WalletStackView: View {
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        VStack(spacing: -96) {
            ForEach(Array(subs.enumerated()), id: \.element.id) { index, sub in
                Button { onOpen(sub.id) } label: { WalletCard(sub: sub) }
                    .buttonStyle(PressableStyle())
                    .contextMenu { SubMenuItems(sub: sub) }
                    .zIndex(Double(index))
            }
        }
        .padding(.bottom, subs.isEmpty ? 0 : 96)
    }
}

// MARK: - Lista

struct ListRow: View {
    let sub: Subscription

    var body: some View {
        HStack(spacing: 12) {
            ServiceIconView(sub: sub, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sub.name).font(.body.weight(.semibold)).lineLimit(1)
                    if sub.isShared { Image(systemName: "person.2.fill").font(.caption2).foregroundStyle(.secondary) }
                }
                DueBadge(sub: sub)
            }
            Spacer(minLength: 8)
            AmountStack(sub: sub)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
    }
}

struct ListStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(subs) { sub in
                Button { onOpen(sub.id) } label: { ListRow(sub: sub) }
                    .buttonStyle(.plain)
                    .contextMenu { SubMenuItems(sub: sub) }
                if sub.id != subs.last?.id {
                    Divider().padding(.leading, 68)
                }
            }
        }
        .panel(store.data.settings.surface)
    }
}

// MARK: - Cuadrícula

struct GridTile: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription

    var body: some View {
        let style = store.data.settings.surface
        let fg = cardForeground(sub.colorHex, style)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                ServiceIconView(sub: sub, size: 38)
                Spacer()
                if let due = Billing.due(sub) {
                    let d = Billing.daysUntil(due.date)
                    VStack(spacing: 0) {
                        Text(due.overdue ? "!" : "\(max(0, d))").font(.title3.weight(.heavy)).monospacedDigit()
                        Text(due.overdue ? "vencido" : (d == 1 ? "día" : "días")).font(.caption2.weight(.semibold))
                    }
                    .opacity(0.9)
                }
            }
            Spacer(minLength: 0)
            Text(sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            AmountStack(sub: sub, alignment: .leading)
            Text(sub.cycleDescription).font(.caption2.weight(.medium)).opacity(0.75)
        }
        .padding(14)
        .frame(height: 170)
        .foregroundStyle(fg)
        .surface(sub.colorHex, style, radius: 20)
    }
}

struct GridStyleView: View {
    let subs: [Subscription]
    let onOpen: (UUID) -> Void
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(subs) { sub in
                Button { onOpen(sub.id) } label: { GridTile(sub: sub) }
                    .buttonStyle(PressableStyle())
                    .contextMenu { SubMenuItems(sub: sub) }
            }
        }
    }
}

// MARK: - Barras (proporcionales al gasto)

struct BarsStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    var body: some View {
        let ledger = store.ledger
        let total = max(ledger.monthlyTotal, 0.01)
        let maxValue = max(subs.map { ledger.monthly($0) }.max() ?? 1, 0.01)
        VStack(spacing: 10) {
            ForEach(subs) { sub in
                let monthly = ledger.monthly(sub)
                let fraction = sub.kind == .oneTime ? 0.08 : max(0.06, monthly / maxValue)
                Button { onOpen(sub.id) } label: {
                    BarRow(sub: sub, fraction: fraction, percent: monthly / total)
                }
                .buttonStyle(PressableStyle())
                .contextMenu { SubMenuItems(sub: sub) }
            }
        }
    }
}

struct BarRow: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription
    let fraction: Double
    let percent: Double

    var body: some View {
        let style = store.data.settings.surface
        let color = Color(hex: sub.colorHex)
        HStack(spacing: 12) {
            ServiceIconView(sub: sub, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(sub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                DueBadge(sub: sub, compact: true)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                AmountStack(sub: sub)
                if sub.kind != .oneTime {
                    Text(percent.formatted(.percent.precision(.fractionLength(0))) + " del mes")
                        .font(.caption2.weight(.semibold))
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
                    .frame(width: max(44, geo.size.width * min(1, fraction)))
            }
        }
        .panel(style, radius: 16)
    }
}

// MARK: - Mazo (desliza las tarjetas)

struct DeckStyleView: View {
    @EnvironmentObject var store: AppStore
    let subs: [Subscription]
    let onOpen: (UUID) -> Void

    @State private var order: [UUID] = []
    @State private var drag: CGSize = .zero

    private var visible: [Subscription] {
        order.compactMap { id in subs.first { $0.id == id } }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                let cards = Array(visible.prefix(4).enumerated())
                ForEach(cards.reversed(), id: \.element.id) { index, sub in
                    DeckCard(sub: sub)
                        .scaleEffect(1 - CGFloat(index) * 0.05)
                        .offset(y: CGFloat(index) * 16)
                        .offset(x: index == 0 ? drag.width : 0, y: index == 0 ? drag.height * 0.2 : 0)
                        .rotationEffect(.degrees(index == 0 ? Double(drag.width / 18) : 0))
                        .opacity(index > 2 ? 0 : 1)
                        .zIndex(Double(10 - index))
                        .allowsHitTesting(index == 0)
                        .onTapGesture { onOpen(sub.id) }
                        .contextMenu { SubMenuItems(sub: sub) }
                        .gesture(
                            DragGesture()
                                .onChanged { drag = $0.translation }
                                .onEnded { value in
                                    if abs(value.translation.width) > 110 {
                                        advance(forward: value.translation.width < 0)
                                    } else {
                                        withAnimation(.spring()) { drag = .zero }
                                    }
                                }
                        )
                }
            }
            .frame(height: 270)
            .padding(.top, 4)

            HStack {
                Button { advance(forward: false) } label: { Image(systemName: "chevron.left.circle.fill").font(.title) }
                Spacer()
                if let first = visible.first, let pos = subs.firstIndex(where: { $0.id == first.id }) {
                    Text("\(pos + 1) de \(subs.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                Button { advance(forward: true) } label: { Image(systemName: "chevron.right.circle.fill").font(.title) }
            }
            .padding(.horizontal, 24)
            .disabled(subs.count < 2)
        }
        .onAppear(perform: syncOrder)
        .onChange(of: subs.map(\.id)) { syncOrder() }
    }

    private func syncOrder() {
        let ids = subs.map(\.id)
        var kept = order.filter { ids.contains($0) }
        for id in ids where !kept.contains(id) { kept.append(id) }
        if kept != order { order = kept }
    }

    private func advance(forward: Bool) {
        guard order.count > 1 else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            if forward {
                let first = order.removeFirst()
                order.append(first)
            } else {
                let last = order.removeLast()
                order.insert(last, at: 0)
            }
            drag = .zero
        }
    }
}

struct DeckCard: View {
    @EnvironmentObject var store: AppStore
    let sub: Subscription

    var body: some View {
        let style = store.data.settings.surface
        let fg = cardForeground(sub.colorHex, style)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Icon3DView(sub: sub, size: 62)
                Spacer()
                Image(systemName: sub.kind.symbol).font(.title3)
            }
            Spacer(minLength: 0)
            Text(sub.name).font(.title2.weight(.bold)).lineLimit(1)
            AmountStack(sub: sub, alignment: .leading, big: true)
            HStack {
                if let due = Billing.due(sub) {
                    Label(due.overdue ? "Vencido" : Fmt.relativeDay(due.date), systemImage: "calendar")
                    Text("· \(Fmt.shortDate(due.date))")
                }
                Spacer()
                Text(sub.cycleDescription)
            }
            .font(.subheadline.weight(.semibold))
            .opacity(0.9)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .frame(height: 230)
        .foregroundStyle(fg)
        .surface(sub.colorHex, style, radius: 28)
        .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        .padding(.horizontal, 8)
    }
}
