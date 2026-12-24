import Foundation
import EventKit
import UIKit

enum CalendarError: LocalizedError {
    case noAccess
    case noReminderList
    case nothingToAdd

    var errorDescription: String? {
        switch self {
        case .noAccess: return "Cuota no tiene permiso. Actívalo en Ajustes › Privacidad › Calendarios / Recordatorios."
        case .noReminderList: return "No encontré una lista de Recordatorios donde guardar."
        case .nothingToAdd: return "Esta suscripción no tiene cobros próximos."
        }
    }
}

/// Agrega los cobros al Calendario y a Recordatorios del iPhone.
/// Los identificadores de eventos se guardan en el teléfono (no en el respaldo),
/// porque son distintos en cada dispositivo.
@MainActor
final class CalendarManager: ObservableObject {
    static let shared = CalendarManager()

    let store = EKEventStore()
    @Published private(set) var eventStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var reminderStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .reminder)

    private let eventMapKey = "cuota.calendar.events"
    private let reminderMapKey = "cuota.calendar.reminders"
    private let calendarIDKey = "cuota.calendar.id"
    private let jobMapKey = "cuota.calendar.jobs"

    struct Entry: Codable {
        var ids: [String]
        var signature: String
        var last: Date?
    }

    var hasEventAccess: Bool { eventStatus == .fullAccess }
    var hasReminderAccess: Bool { reminderStatus == .fullAccess }

    func refreshStatus() {
        eventStatus = EKEventStore.authorizationStatus(for: .event)
        reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
    }

    func requestEventAccess() async -> Bool {
        if hasEventAccess { return true }
        let ok = (try? await store.requestFullAccessToEvents()) ?? false
        refreshStatus()
        return ok
    }

    func requestReminderAccess() async -> Bool {
        if hasReminderAccess { return true }
        let ok = (try? await store.requestFullAccessToReminders()) ?? false
        refreshStatus()
        return ok
    }

    // MARK: - Mapas guardados

    private func loadMap(_ key: String) -> [String: Entry] {
        guard let raw = UserDefaults.standard.data(forKey: key),
              let map = try? JSONDecoder().decode([String: Entry].self, from: raw) else { return [:] }
        return map
    }

    private func saveMap(_ map: [String: Entry], _ key: String) {
        if let raw = try? JSONEncoder().encode(map) { UserDefaults.standard.set(raw, forKey: key) }
    }

    func isInCalendar(_ id: UUID) -> Bool { !(loadMap(eventMapKey)[id.uuidString]?.ids.isEmpty ?? true) }
    func isInReminders(_ id: UUID) -> Bool { !(loadMap(reminderMapKey)[id.uuidString]?.ids.isEmpty ?? true) }

    // MARK: - Calendario "Cuota"

    func cuotaCalendar() -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: calendarIDKey),
           let cal = store.calendar(withIdentifier: id), cal.allowsContentModifications {
            return cal
        }
        if let existing = store.calendars(for: .event).first(where: { $0.title == "Cuota" && $0.allowsContentModifications }) {
            UserDefaults.standard.set(existing.calendarIdentifier, forKey: calendarIDKey)
            return existing
        }
        let cal = EKCalendar(for: .event, eventStore: store)
        cal.title = "Cuota"
        cal.cgColor = UIColor(red: 0.486, green: 0.361, blue: 1.0, alpha: 1).cgColor
        let sources = store.sources
        if let src = store.defaultCalendarForNewEvents?.source {
            cal.source = src
        } else if let local = sources.first(where: { $0.sourceType == .local }) {
            cal.source = local
        } else if let remote = sources.first(where: { $0.sourceType == .calDAV }) {
            cal.source = remote
        }
        do {
            try store.saveCalendar(cal, commit: true)
            UserDefaults.standard.set(cal.calendarIdentifier, forKey: calendarIDKey)
            return cal
        } catch {
            // Algunas cuentas no permiten crear calendarios: se usa el predeterminado.
            return store.defaultCalendarForNewEvents
        }
    }

    // MARK: - Eventos

    private func signature(_ s: Subscription, _ st: AppSettings) -> String {
        let parts: [String] = [s.name, String(s.amount), s.currency, s.cycleUnit.rawValue, String(s.cycleCount),
         String(s.firstChargeDate.timeIntervalSince1970), String(s.endDate?.timeIntervalSince1970 ?? 0),
         s.status.rawValue, String(s.isTrial), String(s.trialEndDate?.timeIntervalSince1970 ?? 0),
         s.kind.rawValue, String(s.autoPay), s.paymentLabel,
         String(st.calendarAlarmDaysBefore), String(st.reminderHour), String(st.reminderMinute),
         String(st.calendarIncludeTrials), String(s.payments.count)]
        return parts.joined(separator: "|")
    }

    private func alarmOffset(daysBefore: Int, _ st: AppSettings) -> TimeInterval {
        // En eventos de todo el día la alarma es relativa a las 00:00 del día del cobro.
        TimeInterval(-daysBefore * 86_400 + st.reminderHour * 3_600 + st.reminderMinute * 60)
    }

    /// Crea (o recrea) los eventos de los próximos cobros. Devuelve cuántos agregó.
    @discardableResult
    func addEvents(for s: Subscription, settings st: AppSettings) throws -> Int {
        guard hasEventAccess else { throw CalendarError.noAccess }
        removeEvents(for: s.id, commit: false)
        guard s.status == .active, let calendar = cuotaCalendar() else {
            try? store.commit()
            return 0
        }
        let today = Billing.cal.startOfDay(for: Date())
        let maxCount = s.cycleUnit == .day || s.cycleUnit == .week ? 16 : 24
        let horizon = Billing.cal.date(byAdding: .month, value: 13, to: today) ?? today
        var dates = Billing.occurrences(s, from: today, to: horizon)
        if let due = Billing.due(s), due.overdue { dates.insert(due.date, at: 0) }
        dates = Array(dates.prefix(maxCount))

        var ids: [String] = []
        for d in dates where !Billing.isPaid(s, on: d) {
            let ev = EKEvent(eventStore: store)
            let amount = Billing.chargeAmount(s, on: d)
            let money = (s.isVariable ? "≈ " : "") + Fmt.money(amount, s.currency, cents: true)
            ev.title = "\(s.autoPay ? "💳" : "🧾") \(s.name) · \(money)"
            ev.isAllDay = true
            ev.startDate = d
            ev.endDate = d
            ev.calendar = calendar
            var notes = "\(s.cycleDescription) · \(s.paymentMethod.label)"
            if !s.paymentLabel.isEmpty { notes += " (\(s.paymentLabel))" }
            if s.isShared, s.othersShare > 0 { notes += "\nCompartida: te pagan \(Fmt.money(s.othersShare, s.currency))" }
            if !s.notes.isEmpty { notes += "\n\(s.notes)" }
            notes += "\n— Agregado por Cuota"
            ev.notes = notes
            if let url = URL(string: s.url), !s.url.isEmpty { ev.url = url }
            if st.calendarAlarmDaysBefore > 0 {
                ev.addAlarm(EKAlarm(relativeOffset: alarmOffset(daysBefore: st.calendarAlarmDaysBefore, st)))
            }
            ev.addAlarm(EKAlarm(relativeOffset: alarmOffset(daysBefore: 0, st)))
            try store.save(ev, span: .thisEvent, commit: false)
            if let id = ev.eventIdentifier { ids.append(id) }
        }

        if st.calendarIncludeTrials, s.trialIsRunning, let end = s.trialEndDate {
            let ev = EKEvent(eventStore: store)
            ev.title = "⏳ Termina la prueba de \(s.name)"
            ev.isAllDay = true
            ev.startDate = Billing.cal.startOfDay(for: end)
            ev.endDate = ev.startDate
            ev.calendar = calendar
            ev.notes = "Si no la quieres, cancélala antes de hoy.\n— Agregado por Cuota"
            ev.addAlarm(EKAlarm(relativeOffset: alarmOffset(daysBefore: 1, st)))
            try store.save(ev, span: .thisEvent, commit: false)
            if let id = ev.eventIdentifier { ids.append(id) }
        }

        try store.commit()
        var map = loadMap(eventMapKey)
        map[s.id.uuidString] = Entry(ids: ids, signature: signature(s, st), last: dates.last)
        saveMap(map, eventMapKey)
        return ids.count
    }

    func removeEvents(for id: UUID, commit: Bool = true) {
        var map = loadMap(eventMapKey)
        guard let entry = map[id.uuidString] else { return }
        if hasEventAccess {
            for eid in entry.ids {
                if let ev = store.event(withIdentifier: eid) {
                    try? store.remove(ev, span: .thisEvent, commit: false)
                }
            }
            if commit { try? store.commit() }
        }
        map[id.uuidString] = nil
        saveMap(map, eventMapKey)
    }

    func removeAllEvents() {
        let map = loadMap(eventMapKey)
        for key in map.keys {
            if let id = UUID(uuidString: key) { removeEvents(for: id, commit: false) }
        }
        for key in loadMap(jobMapKey).keys {
            if let id = UUID(uuidString: key) { removeJobEvent(id, commit: false) }
        }
        try? store.commit()
    }

    // MARK: - Encargos del Estudio

    func removeJobEvent(_ id: UUID, commit: Bool = true) {
        var map = loadMap(jobMapKey)
        guard let entry = map[id.uuidString] else { return }
        if hasEventAccess {
            for eid in entry.ids {
                if let ev = store.event(withIdentifier: eid) {
                    try? store.remove(ev, span: .thisEvent, commit: false)
                }
            }
            if commit { try? store.commit() }
        }
        map[id.uuidString] = nil
        saveMap(map, jobMapKey)
    }

    /// Un evento por encargo sin entregar: cita del tatuaje u hora de entrega del dibujo.
    private func syncJobs(_ data: AppData) {
        let st = data.settings
        let live = Set(data.studio.jobs.filter { !$0.delivered }.map { $0.id.uuidString })
        for key in loadMap(jobMapKey).keys where !live.contains(key) {
            if let id = UUID(uuidString: key) { removeJobEvent(id, commit: false) }
        }
        for job in data.studio.jobs where !job.delivered {
            let signature = [job.title, job.clientName, job.kind.rawValue, String(job.date.timeIntervalSince1970),
                             String(job.hours), job.bodyPlace, String(st.calendarAlarmDaysBefore)].joined(separator: "|")
            if loadMap(jobMapKey)[job.id.uuidString]?.signature == signature { continue }
            removeJobEvent(job.id, commit: false)
            guard let calendar = cuotaCalendar() else { continue }
            let ev = EKEvent(eventStore: store)
            let tattoo = job.kind == .tattoo
            ev.title = "\(tattoo ? "🖋️ Tatuaje" : "🎨 Entrega") · \(job.title) · \(job.clientName)"
            ev.startDate = job.date
            ev.endDate = job.date.addingTimeInterval(TimeInterval((tattoo ? max(1, job.hours) : 1) * 3_600))
            ev.calendar = calendar
            var notes = "\(job.channel.label) \(job.handle)"
            if tattoo, !job.bodyPlace.isEmpty { notes += "\nLugar: \(job.bodyPlace)" }
            ev.notes = notes + "\n— Agregado por Cuota"
            if st.calendarAlarmDaysBefore > 0 {
                ev.addAlarm(EKAlarm(relativeOffset: TimeInterval(-st.calendarAlarmDaysBefore * 86_400)))
            }
            ev.addAlarm(EKAlarm(relativeOffset: -3_600))
            guard (try? store.save(ev, span: .thisEvent, commit: true)) != nil, let id = ev.eventIdentifier else { continue }
            var map = loadMap(jobMapKey)
            map[job.id.uuidString] = Entry(ids: [id], signature: signature, last: job.date)
            saveMap(map, jobMapKey)
        }
    }

    /// Sincronización automática: solo toca lo que cambió o se está quedando sin eventos futuros.
    func syncAll(_ data: AppData) {
        guard data.settings.calendarSync, hasEventAccess else { return }
        let map = loadMap(eventMapKey)
        let st = data.settings
        let soon = Billing.cal.date(byAdding: .day, value: 60, to: Date()) ?? Date()
        let liveIDs = Set(data.subscriptions.map { $0.id.uuidString })

        for key in map.keys where !liveIDs.contains(key) {
            if let id = UUID(uuidString: key) { removeEvents(for: id, commit: false) }
        }
        for s in data.subscriptions {
            if s.status != .active {
                if map[s.id.uuidString] != nil { removeEvents(for: s.id, commit: false) }
                continue
            }
            let entry = map[s.id.uuidString]
            let stale = entry == nil || entry?.signature != signature(s, st) || (entry?.last ?? .distantPast) < soon
            if stale { _ = try? addEvents(for: s, settings: st) }
        }
        syncJobs(data)
        try? store.commit()
    }

    // MARK: - Recordatorios (app Recordatorios)

    func addReminder(for s: Subscription, settings st: AppSettings) throws {
        guard hasReminderAccess else { throw CalendarError.noAccess }
        guard let list = store.defaultCalendarForNewReminders() else { throw CalendarError.noReminderList }
        guard let due = Billing.due(s) else { throw CalendarError.nothingToAdd }
        removeReminder(for: s.id)

        let r = EKReminder(eventStore: store)
        let money = (s.isVariable ? "≈ " : "") + Fmt.money(Billing.chargeAmount(s, on: due.date), s.currency)
        r.title = s.autoPay ? "Revisar cobro de \(s.name) (\(money))" : "Pagar \(s.name) (\(money))"
        r.calendar = list
        let fire = Billing.cal.date(bySettingHour: st.reminderHour, minute: st.reminderMinute, second: 0, of: due.date) ?? due.date
        r.dueDateComponents = Billing.cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        r.addAlarm(EKAlarm(absoluteDate: fire))
        if let before = Billing.cal.date(byAdding: .day, value: -1, to: fire), before > Date() {
            r.addAlarm(EKAlarm(absoluteDate: before))
        }
        if s.kind != .oneTime {
            let freq: EKRecurrenceFrequency
            switch s.cycleUnit {
            case .day: freq = .daily
            case .week: freq = .weekly
            case .month: freq = .monthly
            case .year: freq = .yearly
            }
            var end: EKRecurrenceEnd? = nil
            if let e = s.endDate { end = EKRecurrenceEnd(end: e) }
            r.recurrenceRules = [EKRecurrenceRule(recurrenceWith: freq, interval: max(1, s.cycleCount), end: end)]
        }
        var notes = "\(s.cycleDescription) · \(s.paymentMethod.label)"
        if !s.notes.isEmpty { notes += "\n\(s.notes)" }
        r.notes = notes + "\n— Agregado por Cuota"
        if let url = URL(string: s.url), !s.url.isEmpty { r.url = url }
        try store.save(r, commit: true)

        var map = loadMap(reminderMapKey)
        map[s.id.uuidString] = Entry(ids: [r.calendarItemIdentifier], signature: "", last: due.date)
        saveMap(map, reminderMapKey)
    }

    func removeReminder(for id: UUID) {
        var map = loadMap(reminderMapKey)
        guard let entry = map[id.uuidString] else { return }
        if hasReminderAccess {
            for rid in entry.ids {
                if let item = store.calendarItem(withIdentifier: rid) as? EKReminder {
                    try? store.remove(item, commit: true)
                }
            }
        }
        map[id.uuidString] = nil
        saveMap(map, reminderMapKey)
    }
}
