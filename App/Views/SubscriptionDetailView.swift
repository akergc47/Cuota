import SwiftUI

struct SubscriptionDetailView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let subID: UUID

    @State private var editing: Subscription? = nil
    @State private var confirmDelete = false
    @State private var askAmountFor: Date? = nil
    @State private var amountText = ""
    @State private var alertMessage: String? = nil

    var body: some View {
        Group {
            if let s = store.subscription(subID) {
                content(s)
            } else {
                ContentUnavailableView("Ya no existe", systemImage: "questionmark.folder",
                                       description: Text("Esta suscripción fue eliminada."))
            }
        }
        .background(ThemeBackground(theme: store.data.settings.background))
        .sheet(item: $editing) { draft in
            NavigationStack {
                EditSubscriptionView(draft: draft, isNew: false, onFinish: { editing = nil })
            }
        }
        .alert("¿Cuánto pagaste?", isPresented: Binding(
            get: { askAmountFor != nil },
            set: { if !$0 { askAmountFor = nil } })) {
            TextField("Monto", text: $amountText).keyboardType(.decimalPad)
            Button("Guardar") {
                if let due = askAmountFor {
                    store.markPaid(subID, due: due, amount: EditSubscriptionView.parse(amountText))
                    store.showToast("Pago registrado")
                }
                askAmountFor = nil
            }
            Button("Cancelar", role: .cancel) { askAmountFor = nil }
        } message: {
            Text("Este recibo cambia cada vez. Escribe el monto real de este periodo.")
        }
        .alert("Aviso", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
        .confirmationDialog("¿Eliminar definitivamente?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                store.delete(subID)
                dismiss()
            }
        } message: {
            Text("Se borran también su historial de pagos y sus eventos de Calendario. Si solo la dejaste de pagar, mejor márcala como cancelada para ver cuánto ahorras.")
        }
    }

    // MARK: - Contenido

    private func content(_ s: Subscription) -> some View {
        let st = store.data.settings
        return ScrollView {
            VStack(spacing: 16) {
                hero(s, st)
                actions(s)
                infoPanel(s, st)
                if s.status == .active && s.kind != .oneTime { upcomingPanel(s, st) }
                if s.isShared && !s.members.isEmpty { sharedPanel(s, st) }
                paymentsPanel(s, st)
                if !s.priceHistory.isEmpty { pricePanel(s, st) }
                if !s.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notas").font(.headline)
                        Text(s.notes).font(.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .panel(st.surface)
                }
                statusPanel(s)
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .tabBarSpace()
        .navigationTitle(s.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Editar") { editing = s }
            }
        }
    }

    // MARK: Tarjeta principal

    private func hero(_ s: Subscription, _ st: AppSettings) -> some View {
        let fg = cardForeground(s.colorHex, st.surface)
        let due = Billing.due(s)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                ServiceIconView(sub: s, size: 64)
                Spacer()
                if let due {
                    CountdownRing(sub: s, due: due, fg: fg)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(s.name).font(.title.weight(.bold)).lineLimit(2)
                Text("\(s.kind.label) · \(s.cycleDescription)").font(.subheadline.weight(.medium)).opacity(0.85)
            }
            HStack(alignment: .bottom) {
                AmountStack(sub: s, alignment: .leading, big: true)
                Spacer()
                if let due {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(due.overdue ? "Venció" : (s.trialIsRunning ? "Fin de la prueba" : "Próximo cobro"))
                            .font(.caption.weight(.semibold)).opacity(0.8)
                        Text(Fmt.shortDate(due.date)).font(.headline)
                    }
                } else {
                    Text(s.status == .active ? "Pagado" : s.status.label).font(.headline)
                }
            }
        }
        .padding(20)
        .foregroundStyle(fg)
        .surface(s.colorHex, st.surface, radius: 28)
    }

    // MARK: Acciones

    private func actions(_ s: Subscription) -> some View {
        let due = Billing.due(s)
        let paid = due.map { Billing.isPaid(s, on: $0.date) } ?? true
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return LazyVGrid(columns: columns, spacing: 10) {
            if let due, !paid {
                ActionTile(title: "Marcar pagado", symbol: "checkmark.circle.fill", tint: .green) {
                    if s.isVariable {
                        amountText = EditSubscriptionView.format(Billing.typicalAmount(s))
                        askAmountFor = due.date
                    } else {
                        store.markPaid(s.id, due: due.date)
                        store.showToast("Pago registrado")
                    }
                }
            } else if !s.payments.isEmpty {
                ActionTile(title: "Deshacer pago", symbol: "arrow.uturn.backward.circle.fill", tint: .orange) {
                    store.undoLastPayment(s.id)
                    store.showToast("Último pago deshecho")
                }
            }
            ActionTile(title: calendar.isInCalendar(s.id) ? "Actualizar Calendario" : "Añadir a Calendario",
                       symbol: "calendar.badge.plus", tint: .red) { addToCalendar(s) }
            ActionTile(title: calendar.isInReminders(s.id) ? "Actualizar Recordatorio" : "Añadir a Recordatorios",
                       symbol: "checklist", tint: .blue) { addToReminders(s) }
            if let url = URL(string: s.url), !s.url.isEmpty {
                ActionTile(title: "Abrir sitio", symbol: "safari.fill", tint: .teal) { openURL(url) }
            }
            if s.paymentMethod == .applePay || s.category == .cloud || (s.catalogID ?? "").hasPrefix("apple") || s.catalogID == "icloud" {
                ActionTile(title: "Suscripciones de Apple", symbol: "apple.logo", tint: .gray) {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") { openURL(url) }
                }
            }
            Menu {
                Picker("¿Cuánto la usas?", selection: Binding(
                    get: { s.usage },
                    set: { store.setUsage(s.id, $0) })) {
                    ForEach(UsageLevel.allCases) { u in Text(u.label).tag(u) }
                }
            } label: {
                ActionTileLabel(title: s.usage == .unknown ? "¿Cuánto la usas?" : s.usage.label,
                                symbol: "gauge.with.dots.needle.33percent",
                                tint: s.usage == .low ? Color.orange : (s.usage == .medium ? Color.yellow : Color.purple))
            }
            .buttonStyle(PressableStyle())
            ShareLink(item: shareText(s)) {
                ActionTileLabel(title: "Compartir", symbol: "square.and.arrow.up.fill", tint: .indigo)
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func shareText(_ s: Subscription) -> String {
        var t = "\(s.name): \(Fmt.money(s.amount, s.currency)) \(s.cycleDescription.lowercased())"
        if let due = Billing.due(s) { t += ". Próximo cobro: \(Fmt.longDate(due.date))" }
        if s.isShared, !s.members.isEmpty {
            t += ".\nDividida con " + s.members.map { "\($0.name) (\(Fmt.money($0.share, s.currency)))" }.joined(separator: ", ")
        }
        return t + "."
    }

    private func addToCalendar(_ s: Subscription) {
        Task {
            guard await calendar.requestEventAccess() else {
                alertMessage = CalendarError.noAccess.errorDescription
                return
            }
            do {
                let n = try calendar.addEvents(for: s, settings: store.data.settings)
                store.showToast(n > 0 ? "\(n) cobros en tu Calendario (calendario “Cuota”)" : "No hay cobros próximos")
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

    private func addToReminders(_ s: Subscription) {
        Task {
            guard await calendar.requestReminderAccess() else {
                alertMessage = CalendarError.noAccess.errorDescription
                return
            }
            do {
                try calendar.addReminder(for: s, settings: store.data.settings)
                store.showToast("Agregado a Recordatorios")
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

    // MARK: Información

    private func infoPanel(_ s: Subscription, _ st: AppSettings) -> some View {
        let ledger = store.ledger
        let monthly = ledger.monthly(s)
        let since = Billing.cal.startOfDay(for: s.firstChargeDate)
        let tomorrow = Billing.cal.date(byAdding: .day, value: 1, to: Billing.cal.startOfDay(for: Date())) ?? Date()
        let past = Billing.occurrences(s, from: since, to: tomorrow)
        let spent = past.reduce(0) { $0 + ledger.toHome(Billing.chargeAmount(s, on: $1), s.currency) }
        let money: (Double) -> String = { Fmt.money($0, st.homeCurrency, cents: st.showCents) }

        return VStack(spacing: 0) {
            if s.kind != .oneTime {
                InfoRow(label: "Al mes", value: money(monthly), symbol: "calendar")
                Divider().padding(.leading, 44)
                InfoRow(label: "Al año", value: money(monthly * 12), symbol: "calendar.circle")
                Divider().padding(.leading, 44)
                if ledger.monthlyTotal > 0 {
                    InfoRow(label: "De tu gasto mensual", value: (monthly / ledger.monthlyTotal).formatted(.percent.precision(.fractionLength(0))), symbol: "chart.pie")
                    Divider().padding(.leading, 44)
                }
            }
            Group {
                InfoRow(label: "Pagado hasta hoy (estimado)", value: "\(money(spent)) · \(past.count) cobros", symbol: "sum")
                Divider().padding(.leading, 44)
                InfoRow(label: "Método", value: s.paymentLabel.isEmpty ? s.paymentMethod.label : "\(s.paymentMethod.label) · \(s.paymentLabel)", symbol: s.paymentMethod.symbol)
                Divider().padding(.leading, 44)
                InfoRow(label: "Categoría", value: s.category.label, symbol: s.category.symbol)
                Divider().padding(.leading, 44)
                InfoRow(label: "Cobro", value: s.autoPay ? "Automático" : "Pago manual", symbol: s.autoPay ? "bolt.circle" : "hand.tap")
            }
            if s.usage != .unknown {
                Divider().padding(.leading, 44)
                InfoRow(label: "Uso", value: s.usage.label, symbol: "gauge.with.dots.needle.33percent")
            }
            if let end = s.endDate {
                Divider().padding(.leading, 44)
                InfoRow(label: "Termina", value: Fmt.longDate(end), symbol: "flag.checkered")
            }
            if s.status == .cancelled, let c = s.cancelledDate {
                Divider().padding(.leading, 44)
                InfoRow(label: "Cancelada el", value: Fmt.shortDate(c), symbol: "xmark.circle")
                Divider().padding(.leading, 44)
                InfoRow(label: "Ahorro al año", value: money(ledger.toHome(Billing.monthlyCost(s, onlyMine: st.countOnlyMyShare), s.currency) * 12), symbol: "leaf")
            }
        }
        .panel(st.surface)
    }

    private func upcomingPanel(_ s: Subscription, _ st: AppSettings) -> some View {
        let dates = Billing.upcoming(s, count: 6)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Próximos cobros").font(.headline)
            if dates.isEmpty {
                Text("Sin cobros programados.").foregroundStyle(.secondary)
            }
            ForEach(dates, id: \.self) { d in
                HStack {
                    Text(Fmt.longDate(d)).font(.subheadline)
                    Spacer()
                    Text(Fmt.relativeDay(d)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text((s.isVariable ? "≈ " : "") + Fmt.money(Billing.chargeAmount(s, on: d), s.currency, cents: st.showCents))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func sharedPanel(_ s: Subscription, _ st: AppSettings) -> some View {
        let periods = Billing.recentPeriods(s, count: 3)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Compartida").font(.headline)
                Spacer()
                Text("Tu parte: \(Fmt.money(s.myShare, s.currency, cents: st.showCents))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(s.members) { m in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(m.name.isEmpty ? "Sin nombre" : m.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(Fmt.money(m.share, s.currency, cents: st.showCents)).font(.subheadline).monospacedDigit()
                    }
                    HStack(spacing: 6) {
                        ForEach(periods, id: \.self) { p in
                            let key = Billing.dayKey(p)
                            let paid = m.paidPeriods.contains(key)
                            Button {
                                store.toggleMemberPaid(subID: s.id, memberID: m.id, period: p)
                            } label: {
                                Label(Fmt.shortDate(p), systemImage: paid ? "checkmark.circle.fill" : "circle")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background((paid ? Color.green : Color.orange).opacity(0.15), in: Capsule())
                                    .foregroundStyle(paid ? Color.green : Color.orange)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func paymentsPanel(_ s: Subscription, _ st: AppSettings) -> some View {
        let records = s.payments.sorted { $0.dueDate > $1.dueDate }
        let total = records.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Pagos registrados").font(.headline)
                Spacer()
                if !records.isEmpty {
                    Text(Fmt.money(total, s.currency, cents: st.showCents)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            if records.isEmpty {
                Text(s.autoPay
                     ? "Se cobra automáticamente. Si quieres llevar control exacto, usa “Marcar pagado” en cada cobro."
                     : "Aún no registras pagos. Usa “Marcar pagado” cuando lo cubras.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(records.prefix(24)) { p in
                HStack {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Cobro del \(Fmt.shortDate(p.dueDate))").font(.subheadline)
                        Text("Marcado el \(Fmt.shortDate(p.date))").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Fmt.money(p.amount, p.currency, cents: st.showCents)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .contextMenu {
                    Button(role: .destructive) { store.removePayment(s.id, paymentID: p.id) } label: {
                        Label("Borrar este pago", systemImage: "trash")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func pricePanel(_ s: Subscription, _ st: AppSettings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cambios de precio").font(.headline)
            ForEach(s.priceHistory.sorted { $0.date > $1.date }) { ch in
                let up = ch.newAmount > ch.oldAmount
                HStack {
                    Image(systemName: up ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                        .foregroundStyle(up ? Color.red : Color.green)
                    Text(Fmt.shortDate(ch.date)).font(.subheadline)
                    Spacer()
                    Text("\(Fmt.money(ch.oldAmount, s.currency)) → \(Fmt.money(ch.newAmount, s.currency))")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func statusPanel(_ s: Subscription) -> some View {
        VStack(spacing: 10) {
            if s.status == .active {
                HStack(spacing: 10) {
                    Button { store.setStatus(s.id, .paused) } label: {
                        Label("Pausar", systemImage: "pause.circle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Button { store.setStatus(s.id, .cancelled); store.showToast("Marcada como cancelada") } label: {
                        Label("Ya la cancelé", systemImage: "xmark.circle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                }
            } else {
                Button { store.setStatus(s.id, .active) } label: {
                    Label("Reactivar", systemImage: "play.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Eliminar", systemImage: "trash").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
    }
}

// MARK: - Piezas

struct InfoRow: View {
    let label: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.tint)
                .frame(width: 24)
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 10)
            Text(value).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct ActionTileLabel: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        // Botones neutros con el color de acento, como las acciones de una ficha de Contactos.
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3)
            Text(title)
                .font(.caption)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.tint)
        .frame(maxWidth: .infinity, minHeight: 72)
        .padding(.horizontal, 4)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ActionTile: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionTileLabel(title: title, symbol: symbol, tint: tint)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Anillo con los días que faltan para el cobro (cuenta regresiva).
struct CountdownRing: View {
    let sub: Subscription
    let due: Billing.Due
    let fg: Color

    var body: some View {
        let days = Billing.daysUntil(due.date)
        let cycle = max(1, Billing.approxDays(sub))
        let progress = due.overdue ? 1 : max(0, min(1, 1 - Double(days) / cycle))
        ZStack {
            Circle().stroke(fg.opacity(0.2), lineWidth: 6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(due.overdue ? Color.red : fg, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text(due.overdue ? "!" : "\(max(0, days))").font(.title3.weight(.bold)).monospacedDigit()
                Text(due.overdue ? "vencido" : (days == 1 ? "día" : "días")).font(.system(size: 9, weight: .bold))
            }
        }
        .frame(width: 62, height: 62)
    }
}
