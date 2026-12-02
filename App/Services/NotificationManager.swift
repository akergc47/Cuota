import Foundation
import UserNotifications

enum NotificationIDs {
    static let chargeCategory = "CUOTA_CHARGE"
    static let trialCategory = "CUOTA_TRIAL"
    static let summaryCategory = "CUOTA_SUMMARY"
    static let markPaid = "CUOTA_MARK_PAID"
    static let snooze = "CUOTA_SNOOZE"
    static let howToCancel = "CUOTA_HOW_TO_CANCEL"
    static let snoozePrefix = "snooze-"
    static let testPrefix = "test-"
}

/// Recordatorios locales (no necesitan servidor ni cuenta).
/// iOS permite 64 pendientes por app, así que se programan siempre los 60 más cercanos
/// y se vuelven a calcular cada vez que abres la app o cambias algo.
enum NotificationManager {
    static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    static func registerCategories() {
        let paid = UNNotificationAction(identifier: NotificationIDs.markPaid, title: "Marcar como pagado", options: [])
        let snooze = UNNotificationAction(identifier: NotificationIDs.snooze, title: "Recordarme mañana", options: [])
        let cancel = UNNotificationAction(identifier: NotificationIDs.howToCancel, title: "Abrir para cancelar", options: [.foreground])
        let charge = UNNotificationCategory(identifier: NotificationIDs.chargeCategory, actions: [paid, snooze], intentIdentifiers: [], options: [])
        let trial = UNNotificationCategory(identifier: NotificationIDs.trialCategory, actions: [cancel, snooze], intentIdentifiers: [], options: [])
        let summary = UNNotificationCategory(identifier: NotificationIDs.summaryCategory, actions: [], intentIdentifiers: [], options: [])
        center.setNotificationCategories([charge, trial, summary])
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    static func isAllowed(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    static func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func reschedule(_ data: AppData) async {
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter {
            !$0.hasPrefix(NotificationIDs.snoozePrefix) && !$0.hasPrefix(NotificationIDs.testPrefix)
        }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard data.settings.notificationsEnabled else { return }
        guard isAllowed(await authorizationStatus()) else { return }
        for request in buildRequests(data) {
            try? await center.add(request)
        }
    }

    static func updateBadge(_ data: AppData) async {
        let ledger = Ledger(data: data)
        let today = Billing.cal.startOfDay(for: Date())
        let count = data.settings.badgeDueToday
            ? ledger.nextCharges.filter { $0.date <= today && !Billing.isPaid($0.sub, on: $0.date) }.count
            : 0
        try? await center.setBadgeCount(count)
    }

    // MARK: - Construcción

    static func buildRequests(_ data: AppData, now: Date = Date()) -> [UNNotificationRequest] {
        let cal = Billing.cal
        let st = data.settings
        let ledger = Ledger(data: data, now: now)
        let today = cal.startOfDay(for: now)
        let horizon = cal.date(byAdding: .day, value: 120, to: today) ?? today
        var items: [(Date, UNNotificationRequest)] = []

        func fireDate(_ day: Date, daysBefore: Int) -> Date? {
            guard let d = cal.date(byAdding: .day, value: -daysBefore, to: day) else { return nil }
            return cal.date(bySettingHour: st.reminderHour, minute: st.reminderMinute, second: 0, of: d)
        }

        func add(_ id: String, _ fire: Date, _ content: UNMutableNotificationContent) {
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            items.append((fire, UNNotificationRequest(identifier: id, content: content, trigger: trigger)))
        }

        for s in data.subscriptions where s.status == .active && s.remindersEnabled {
            var offsets = s.customReminderDays ?? st.reminderDays
            if st.remindOnDay { offsets.append(0) }
            offsets = Array(Set(offsets.filter { $0 >= 0 })).sorted(by: >)
            let trialEnd = s.trialIsRunning ? s.trialEndDate : nil

            // Cobros próximos
            for due in Billing.occurrences(s, from: today, to: horizon).prefix(4) {
                if let t = trialEnd, Billing.sameDay(t, due) { continue } // lo cubre el aviso de prueba
                if Billing.isPaid(s, on: due) { continue }
                let amount = Billing.chargeAmount(s, on: due)
                var money = Fmt.money(amount, s.currency, cents: st.showCents)
                if s.isVariable { money = "≈ " + money }
                for off in offsets {
                    guard let fire = fireDate(due, daysBefore: off), fire > now else { continue }
                    let c = UNMutableNotificationContent()
                    let verb = s.autoPay ? "se cobra" : "vence el pago de"
                    switch off {
                    case 0:
                        c.title = "Hoy \(verb) \(s.name)"
                        c.body = s.autoPay ? "Cargo de \(money)." : "Paga \(money) hoy para no atrasarte."
                    case 1:
                        c.title = "Mañana \(verb) \(s.name)"
                        c.body = "\(money) · \(Fmt.longDate(due))."
                    default:
                        c.title = "\(s.name) en \(off) días"
                        c.body = "\(money) el \(Fmt.shortDate(due))."
                    }
                    if !s.paymentLabel.isEmpty { c.body += " Con \(s.paymentLabel)." }
                    if s.isShared && s.othersShare > 0 {
                        c.body += " Te corresponden \(Fmt.money(s.othersShare, s.currency, cents: st.showCents)) de otras personas."
                    }
                    if s.usage == .low && off > 0 { c.body += " Casi no la usas: ¿la cancelas?" }
                    c.sound = .default
                    c.categoryIdentifier = NotificationIDs.chargeCategory
                    c.threadIdentifier = s.id.uuidString
                    c.userInfo = ["subID": s.id.uuidString, "due": Billing.dayKey(due)]
                    add("\(s.id.uuidString)-\(Billing.dayKey(due))-\(off)", fire, c)
                }
            }

            // Fin de prueba gratis
            if let end = trialEnd {
                let endDay = cal.startOfDay(for: end)
                let money = Fmt.money(s.amount, s.currency, cents: st.showCents)
                let days = Array(Set(st.trialReminderDays.filter { $0 >= 0 } + [0])).sorted(by: >)
                for off in days {
                    guard let fire = fireDate(endDay, daysBefore: off), fire > now else { continue }
                    let c = UNMutableNotificationContent()
                    let when = off == 0 ? "hoy" : (off == 1 ? "mañana" : "en \(off) días")
                    c.title = "Tu prueba de \(s.name) termina \(when)"
                    c.body = "Después se cobrarán \(money). Si no la quieres, cancélala antes."
                    c.sound = .default
                    c.categoryIdentifier = NotificationIDs.trialCategory
                    c.threadIdentifier = s.id.uuidString
                    c.userInfo = ["subID": s.id.uuidString, "due": Billing.dayKey(endDay)]
                    add("\(s.id.uuidString)-trial-\(off)", fire, c)
                }
            }

            // Pagos vencidos (recibos manuales)
            if st.overdueReminders, let due = Billing.due(s, now: now), due.overdue {
                for i in 0..<3 {
                    guard let day = cal.date(byAdding: .day, value: i, to: today),
                          let fire = cal.date(bySettingHour: st.reminderHour, minute: st.reminderMinute, second: 0, of: day),
                          fire > now else { continue }
                    let c = UNMutableNotificationContent()
                    let late = Billing.daysUntil(due.date, from: day)
                    c.title = "Pago vencido: \(s.name)"
                    c.body = "Venció hace \(-late) días (\(Fmt.money(Billing.chargeAmount(s, on: due.date), s.currency, cents: st.showCents))). Márcalo como pagado cuando lo cubras."
                    c.sound = .default
                    c.categoryIdentifier = NotificationIDs.chargeCategory
                    c.threadIdentifier = s.id.uuidString
                    c.userInfo = ["subID": s.id.uuidString, "due": Billing.dayKey(due.date)]
                    add("\(s.id.uuidString)-overdue-\(i)", fire, c)
                }
            }
        }

        // Resumen semanal (lunes)
        if st.weeklySummary {
            var cursor = now
            for i in 0..<4 {
                let match = DateComponents(hour: st.reminderHour, minute: st.reminderMinute, weekday: 2)
                guard let monday = cal.nextDate(after: cursor, matching: match, matchingPolicy: .nextTime) else { break }
                cursor = monday
                let start = cal.startOfDay(for: monday)
                guard let end = cal.date(byAdding: .day, value: 7, to: start) else { break }
                let charges = ledger.charges(from: start, to: end)
                let total = charges.reduce(0) { $0 + $1.homeAmount }
                let c = UNMutableNotificationContent()
                c.title = "Tu semana de pagos"
                if charges.isEmpty {
                    c.body = "Esta semana no tienes cobros. 🎉"
                } else {
                    let names = charges.prefix(4).map { "\($0.sub.name) (\($0.date.formatted(.dateTime.weekday(.abbreviated))))" }
                    let extra = charges.count > 4 ? " y \(charges.count - 4) más" : ""
                    c.body = "\(charges.count) cobros por \(Fmt.money(total, ledger.home, cents: st.showCents)): " + names.joined(separator: ", ") + extra + "."
                }
                c.sound = .default
                c.categoryIdentifier = NotificationIDs.summaryCategory
                add("weekly-\(i)-\(Billing.dayKey(start))", monday, c)
            }
        }

        return items.sorted { $0.0 < $1.0 }.prefix(60).map { $0.1 }
    }

    // MARK: - Acciones

    static func snooze(_ content: UNNotificationContent) {
        let c = (content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 24 * 3600, repeats: false)
        let req = UNNotificationRequest(identifier: NotificationIDs.snoozePrefix + UUID().uuidString, content: c, trigger: trigger)
        center.add(req, withCompletionHandler: nil)
    }

    static func sendTest(_ data: AppData) {
        let ledger = Ledger(data: data)
        let c = UNMutableNotificationContent()
        if let next = ledger.nextCharges.first {
            c.title = "\(next.sub.name) · \(Fmt.relativeDay(next.date))"
            c.body = "Así se verán tus recordatorios: \(Fmt.money(next.amount, next.sub.currency)) el \(Fmt.shortDate(next.date))."
            c.userInfo = ["subID": next.sub.id.uuidString, "due": Billing.dayKey(next.date)]
            c.categoryIdentifier = NotificationIDs.chargeCategory
        } else {
            c.title = "Cuota"
            c.body = "Las notificaciones funcionan. Agrega una suscripción para recibir avisos."
        }
        c.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        center.add(UNNotificationRequest(identifier: NotificationIDs.testPrefix + UUID().uuidString, content: c, trigger: trigger),
                   withCompletionHandler: nil)
    }
}
