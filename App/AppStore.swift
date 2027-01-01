import SwiftUI
import WidgetKit

/// Estado central de la app. Guarda en disco, reprograma notificaciones,
/// actualiza el widget y sincroniza el Calendario cada vez que algo cambia.
@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published var data: AppData {
        didSet {
            Fmt.hideAmounts = data.settings.hideAmounts
            if !suppressSave { scheduleSave() }
        }
    }
    @Published var isRefreshingRates = false
    @Published var toast: String? = nil
    @Published var pendingOpenSubID: UUID? = nil
    @Published var pendingAdd = false
    @Published var pendingShared = false
    /// Código QR de Cuota para PC abierto desde la cámara.
    @Published var pendingPCLink: URL? = nil
    /// Pestaña a la que alguna pantalla pide saltar.
    @Published var requestedTab: Int? = nil
    /// Día que el calendario debe mostrar al abrirse desde Estudio.
    @Published var calendarFocus: Date? = nil
    @Published var availableUpdate: UpdateInfo? = nil
    @Published var isCheckingUpdate = false

    private var saveTask: Task<Void, Never>? = nil
    private var suppressSave = false
    private var lastDiskStamp: Date? = nil
    private var lastUpdateCheck: Date? = nil

    init() {
        SharedStore.migrateIfNeeded()
        data = SharedStore.load()
        // Aspecto nativo (una sola vez): el morado que venía de fábrica pasa al azul del sistema.
        // Si elegiste otro color, se respeta; el morado sigue disponible en Apariencia.
        let nativeLookKey = "cuota.nativeLook.v1"
        if !UserDefaults.standard.bool(forKey: nativeLookKey) {
            if data.settings.accentHex.uppercased() == "#7C5CFF" {
                data.settings.accentHex = "#007AFF"
                SharedStore.save(data)
            }
            UserDefaults.standard.set(true, forKey: nativeLookKey)
        }
        lastDiskStamp = SharedStore.modificationDate()
        Fmt.hideAmounts = data.settings.hideAmounts
    }

    /// Cambios que llegan desde Siri/Atajos mientras la app vive en memoria.
    func applyExternal(_ change: (inout AppData) -> Void) {
        var d = data
        change(&d)
        suppressSave = true
        data = d
        suppressSave = false
        SharedStore.save(d)
        lastDiskStamp = SharedStore.modificationDate()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await NotificationManager.reschedule(d) }
    }

    /// Si un widget cambió el archivo (por ejemplo, “Marcar pagado”), se recarga.
    func reloadIfChangedOnDisk() {
        guard saveTask == nil, let stamp = SharedStore.modificationDate() else { return }
        if let last = lastDiskStamp, stamp.timeIntervalSince(last) < 0.5 { return }
        suppressSave = true
        data = SharedStore.load()
        suppressSave = false
        lastDiskStamp = stamp
    }

    /// Acción pendiente pedida por un widget o control (por ahora: agregar gasto).
    func consumePendingAction() {
        let defaults = SharedStore.sharedDefaults
        if defaults.string(forKey: SharedStore.pendingActionKey) == "add" {
            defaults.removeObject(forKey: SharedStore.pendingActionKey)
            pendingAdd = true
        }
    }

    func checkForUpdates(force: Bool = false) async {
        if !force {
            guard data.settings.autoCheckUpdates else { return }
            if let last = lastUpdateCheck, Date().timeIntervalSince(last) < 6 * 3600 { return }
        }
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }
        lastUpdateCheck = Date()
        do {
            availableUpdate = try await UpdateChecker.latest()
            if force && availableUpdate == nil { showToast("Ya tienes la versión más reciente") }
        } catch {
            if force { showToast(UpdateChecker.repo == nil ? "Esta copia no sabe de qué repositorio viene" : "No se pudo revisar: \(error.localizedDescription)") }
        }
    }

    func setUsage(_ id: UUID, _ usage: UsageLevel) {
        update(id) { s in s.usage = usage }
    }

    var settings: AppSettings {
        get { data.settings }
        set { data.settings = newValue }
    }

    var ledger: Ledger { Ledger(data: data) }

    func subscription(_ id: UUID) -> Subscription? {
        data.subscriptions.first { $0.id == id }
    }

    // MARK: - Guardado

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.persistNow()
        }
    }

    func persistNow() async {
        saveTask = nil
        let snapshot = data
        SharedStore.save(snapshot)
        lastDiskStamp = SharedStore.modificationDate()
        WidgetIcons.export(snapshot.subscriptions)
        WidgetCenter.shared.reloadAllTimelines()
        await NotificationManager.reschedule(snapshot)
        await NotificationManager.updateBadge(snapshot)
        CalendarManager.shared.syncAll(snapshot)
        PCSync.shared.noteLocalChange(snapshot)
    }

    /// Cambios que llegaron de Cuota para PC: se guardan y se actualizan widget, avisos y calendario.
    func applySynced(_ newData: AppData) {
        suppressSave = true
        data = newData
        suppressSave = false
        SharedStore.save(newData)
        lastDiskStamp = SharedStore.modificationDate()
        WidgetIcons.export(newData.subscriptions)
        WidgetCenter.shared.reloadAllTimelines()
        CalendarManager.shared.syncAll(newData)
        Task {
            await NotificationManager.reschedule(newData)
            await NotificationManager.updateBadge(newData)
        }
    }

    /// Al volver a la app: tasas del día, notificaciones al día y respaldo automático.
    func onForeground() async {
        reloadIfChangedOnDisk()
        consumePendingAction()
        await refreshRatesIfNeeded()
        WidgetIcons.export(data.subscriptions)
        WidgetCenter.shared.reloadAllTimelines()
        CalendarManager.shared.refreshStatus()
        await NotificationManager.reschedule(data)
        await NotificationManager.updateBadge(data)
        CalendarManager.shared.syncAll(data)
        Backup.autoBackupIfNeeded(data)
        PCSync.shared.start()
        await checkForUpdates()
    }

    func showToast(_ text: String) {
        toast = text
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self?.toast == text { self?.toast = nil }
        }
    }

    // MARK: - Tipos de cambio

    func refreshRatesIfNeeded(force: Bool = false) async {
        if !force, let u = data.rates.updated, Date().timeIntervalSince(u) < 6 * 3600 { return }
        isRefreshingRates = true
        defer { isRefreshingRates = false }
        do {
            data.rates = try await ExchangeRateService.fetchBest()
            if force { showToast("Tipos de cambio actualizados") }
        } catch {
            if force { showToast("Sin conexión: se usan las últimas tasas guardadas") }
        }
    }

    // MARK: - Altas, cambios y bajas

    func upsert(_ sub: Subscription) {
        var s = sub
        if let i = data.subscriptions.firstIndex(where: { $0.id == s.id }) {
            let old = data.subscriptions[i]
            if old.amount != s.amount, old.amount > 0, !s.isVariable {
                s.priceHistory.append(PriceChange(oldAmount: old.amount, newAmount: s.amount))
            }
            data.subscriptions[i] = s
        } else {
            s.sortIndex = (data.subscriptions.map(\.sortIndex).max() ?? 0) + 1
            s.createdAt = Date()
            data.subscriptions.append(s)
        }
    }

    func addMany(_ subs: [Subscription]) {
        var next = (data.subscriptions.map(\.sortIndex).max() ?? 0) + 1
        var list = data.subscriptions
        for var s in subs {
            s.sortIndex = next
            next += 1
            list.append(s)
        }
        data.subscriptions = list
    }

    func update(_ id: UUID, _ change: (inout Subscription) -> Void) {
        guard let i = data.subscriptions.firstIndex(where: { $0.id == id }) else { return }
        var s = data.subscriptions[i]
        change(&s)
        data.subscriptions[i] = s
    }

    func delete(_ id: UUID) {
        data.subscriptions.removeAll { $0.id == id }
        CalendarManager.shared.removeEvents(for: id)
        CalendarManager.shared.removeReminder(for: id)
    }

    func duplicate(_ id: UUID) {
        guard var dup = subscription(id) else { return }
        dup.id = UUID()
        dup.name += " (copia)"
        dup.payments = []
        dup.priceHistory = []
        dup.changes = []
        dup.pauses = []
        dup.averageSince = nil
        upsert(dup)
    }

    func setStatus(_ id: UUID, _ status: SubStatus) {
        update(id) { s in
            if s.status == .paused, status != .paused, let start = s.pausedDate {
                s.pauses.append(PauseSpan(start: start, end: Date()))
            }
            s.status = status
            s.cancelledDate = status == .cancelled ? Date() : nil
            s.pausedDate = status == .paused ? Date() : nil
        }
        if status != .active {
            CalendarManager.shared.removeEvents(for: id)
            CalendarManager.shared.removeReminder(for: id)
        }
    }

    // MARK: - Estudio

    func job(_ id: UUID) -> StudioJob? { data.studio.jobs.first { $0.id == id } }

    func saveJob(_ job: StudioJob) {
        data.studio.save(job)
    }

    func updateJob(_ id: UUID, _ change: (inout StudioJob) -> Void) {
        guard var j = job(id) else { return }
        change(&j)
        data.studio.save(j)
    }

    func deleteJob(_ id: UUID) {
        if let j = job(id) { StudioPhotos.delete(j.photos) }
        data.studio.jobs.removeAll { $0.id == id }
        CalendarManager.shared.removeJobEvent(id)
    }

    // MARK: - Pagos

    func markPaid(_ id: UUID, due: Date, amount: Double? = nil, note: String = "") {
        update(id) { s in
            guard !Billing.isPaid(s, on: due) else { return }
            let value = amount ?? Billing.chargeAmount(s, on: due)
            s.payments.append(PaymentRecord(dueDate: Billing.cal.startOfDay(for: due), amount: value, currency: s.currency, note: note))
        }
    }

    func undoLastPayment(_ id: UUID) {
        update(id) { s in
            guard let last = s.payments.max(by: { $0.date < $1.date }) else { return }
            s.payments.removeAll { $0.id == last.id }
        }
    }

    func removePayment(_ id: UUID, paymentID: UUID) {
        update(id) { s in s.payments.removeAll { $0.id == paymentID } }
    }

    func toggleMemberPaid(subID: UUID, memberID: UUID, period: Date) {
        let key = Billing.dayKey(period)
        update(subID) { s in
            guard let m = s.members.firstIndex(where: { $0.id == memberID }) else { return }
            if let k = s.members[m].paidPeriods.firstIndex(of: key) {
                s.members[m].paidPeriods.remove(at: k)
            } else {
                s.members[m].paidPeriods.append(key)
            }
        }
    }

    // MARK: - Orden

    func applyManualOrder(_ ids: [UUID]) {
        var list = data.subscriptions
        for (i, id) in ids.enumerated() {
            if let k = list.firstIndex(where: { $0.id == id }) { list[k].sortIndex = i }
        }
        data.subscriptions = list
    }

    func sorted(_ subs: [Subscription]) -> [Subscription] {
        let ledger = self.ledger
        switch data.settings.sortMode {
        case .date:
            return subs.sorted {
                let a = Billing.due($0)?.date ?? .distantFuture
                let b = Billing.due($1)?.date ?? .distantFuture
                return a == b ? $0.name < $1.name : a < b
            }
        case .manual:
            return subs.sorted { $0.sortIndex < $1.sortIndex }
        case .alphabetical:
            return subs.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .category:
            let order = SubCategory.allCases
            return subs.sorted {
                let a = order.firstIndex(of: $0.category) ?? 0
                let b = order.firstIndex(of: $1.category) ?? 0
                return a == b ? $0.name < $1.name : a < b
            }
        case .price:
            return subs.sorted { ledger.monthly($0) > ledger.monthly($1) }
        }
    }

    // MARK: - Notificaciones

    func handleNotification(action: String, userInfo: [AnyHashable: Any]) {
        guard let idString = userInfo["subID"] as? String, let id = UUID(uuidString: idString) else { return }
        let due = (userInfo["due"] as? String).flatMap { Billing.date(fromKey: $0) }
        switch action {
        case NotificationIDs.markPaid:
            if let due, let s = subscription(id) {
                if s.isVariable {
                    pendingOpenSubID = id
                } else {
                    markPaid(id, due: due)
                }
            }
        default:
            pendingOpenSubID = id
        }
    }

    // MARK: - Datos

    func replaceAll(with newData: AppData) {
        var d = newData
        d.settings.hasOnboarded = true
        data = d
    }

    func eraseAll() {
        // Borrar el iPhone no debe borrar también la PC.
        PCSync.shared.forget()
        CalendarManager.shared.removeAllEvents()
        for s in data.subscriptions { CalendarManager.shared.removeReminder(for: s.id) }
        for j in data.studio.jobs { StudioPhotos.delete(j.photos) }
        var fresh = AppData()
        fresh.settings = data.settings
        fresh.rates = data.rates
        data = fresh
    }

    func loadSamples() {
        let cal = Billing.cal
        let today = cal.startOfDay(for: Date())
        let home = data.settings.homeCurrency
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: today) ?? today }
        func make(_ id: String, _ amount: Double, _ currency: String? = nil, _ first: Date) -> Subscription {
            var s = (Catalog.item(id: id)?.makeSubscription(currency: currency ?? home))
                ?? Subscription(name: id, amount: amount, currency: currency ?? home, firstChargeDate: first)
            s.amount = amount
            s.firstChargeDate = first
            s.createdAt = day(-90)
            return s
        }
        var netflix = make("netflix", 299, nil, day(-26))
        netflix.isShared = true
        netflix.members = [Member(name: "Ana", share: 100), Member(name: "Luis", share: 100)]
        netflix.paymentLabel = "Visa •••• 1234"
        var spotify = make("spotify", 129, nil, day(-12))
        spotify.usage = .high
        var chatgpt = make("chatgpt", 20, "USD", day(-3))
        chatgpt.paymentMethod = .credit
        var icloud = make("icloud", 49, nil, day(-29))
        icloud.paymentMethod = .applePay
        var cfe = make("cfe", 650, nil, day(-50))
        cfe.payments = [PaymentRecord(dueDate: day(-50), amount: 612, currency: home)]
        var internet = make("totalplay", 599, nil, day(-20))
        internet.autoPay = false
        var gym = make("smartfit", 499, nil, day(9))
        gym.isTrial = true
        gym.trialEndDate = day(9)
        var hbo = make("max", 149, nil, day(-40))
        hbo.status = .cancelled
        hbo.cancelledDate = day(-30)
        var gamepass = make("gamepass", 299, nil, day(-5))
        gamepass.usage = .low
        var concert = Subscription(name: "Boletos de concierto", amount: 1800, currency: home, firstChargeDate: day(18))
        concert.kind = .oneTime
        concert.category = .other
        concert.iconEmoji = "🎸"
        concert.colorHex = "#E93D82"
        addMany([netflix, spotify, chatgpt, icloud, cfe, internet, gym, hbo, gamepass, concert])
        showToast("Ejemplos cargados")
    }
}
