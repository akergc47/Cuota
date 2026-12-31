import Foundation

// MARK: - Eventos de Google Calendar
//
// Cómo se arma cada evento del calendario «Cuota» en Google. La misma regla vive en la PC
// (desktop/ui/js/gcal.js); si cambias algo aquí, cámbialo allá también.
//
// Para que nunca se repitan, cada evento tiene un identificador fijo que sale del pago o encargo:
//   encargo → "cuotaj" + uuid sin guiones          (ej. cuotaj3f2a…)
//   cobro   → "cuotas" + uuid sin guiones + aaaammdd
// Google solo acepta un evento por identificador: si el iPhone y la PC mandan el mismo,
// el segundo solo lo actualiza.
//
// Cada evento guarda (extendedProperties.private) de qué registro sale y la fecha de su último
// cambio (`at`, la misma que usa la sincronización iPhone ↔ PC). Un equipo solo lo reescribe si
// tiene una versión más nueva; así, cuando los dos ya tienen el mismo dato, el segundo no lo vuelve a mandar.

enum GoogleEvents {
    /// Sube este número si cambia la forma de los eventos: obliga a reescribirlos todos una vez.
    static let format = 1
    static let calendarName = "Cuota"
    /// Marca en la descripción del calendario para reconocer el que creó Cuota.
    static let calendarMarker = "cuota-app"
    /// Cuántos días hacia adelante se ponen los cobros.
    static let horizonDays = 180
    static let maxChargesPerSub = 12

    static let colorDrawing = "3"   // Uva
    static let colorTattoo = "11"   // Tomate
    static let colorCharge = "5"    // Plátano

    static func hex(_ id: UUID) -> String { id.uuidString.lowercased().replacingOccurrences(of: "-", with: "") }
    static func jobEventID(_ id: UUID) -> String { "cuotaj" + hex(id) }
    static func chargeEventID(_ id: UUID, day: Date, calendar: Calendar) -> String {
        "cuotas" + hex(id) + compactDay(day, calendar: calendar)
    }
    static func jobRecord(_ id: UUID) -> String { "j:" + id.uuidString }
    static func subRecord(_ id: UUID) -> String { "s:" + id.uuidString }

    static func compactDay(_ d: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func isoDay(_ d: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func shortDay(_ d: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%02d/%02d/%04d", c.day ?? 0, c.month ?? 0, c.year ?? 0)
    }

    /// "$1,250" o "$1,250.50". No respeta el modo privado: el calendario es tuyo.
    static func money(_ v: Double) -> String {
        let neg = v < 0
        let cents = Int((abs(v) * 100).rounded())
        let whole = cents / 100
        let frac = cents % 100
        var digits = String(whole)
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits = String(digits.dropLast(3))
        }
        groups.insert(digits, at: 0)
        var out = "$" + groups.joined(separator: ",")
        if frac != 0 { out += String(format: ".%02d", frac) }
        return (neg ? "-" : "") + out
    }

    private static let wire: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func props(record: String, at: Date) -> [String: Any] {
        ["private": ["cuota": "1", "rec": record, "at": String(SyncEngine.ms(at)), "v": String(format)]]
    }

    // MARK: Encargos

    static func jobStatus(_ j: StudioJob) -> String {
        if j.fullyPaid { return "Pagado" }
        if j.received > 0 { return "Anticipo \(money(j.received))" }
        return "Sin anticipo"
    }

    static func jobSummary(_ j: StudioJob) -> String {
        let kind = j.kind == .tattoo ? "🖋️ Tatuaje" : "🎨 Dibujo"
        var parts = ["\(j.delivered ? "✅ " : "")\(kind)", j.clientName]
        if j.total > 0 { parts.append(money(j.total)) }
        parts.append(jobStatus(j))
        return parts.joined(separator: " · ")
    }

    static func jobDescription(_ j: StudioJob, calendar: Calendar) -> String {
        var l: [String] = []
        l.append("Cliente: \(j.clientName)")
        let handle = j.handle.trimmingCharacters(in: .whitespaces)
        l.append("Contacto: \(j.channel.label)\(handle.isEmpty ? "" : " · \(handle)")")
        let name = j.name.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { l.append("Pedido: \(name)") }
        l.append("")
        switch j.kind {
        case .drawing:
            l.append("Rostros: \(j.faces)")
            l.append("Color: \(j.color ? "A color" : "Blanco y negro")")
            l.append("Tamaño: \(j.frameSize.isEmpty ? "Sin cuadro" : "Cuadro \(j.frameSize)")")
            let extras = [(j.addSomething, "Agregar algo"), (j.removeSomething, "Quitar algo"), (j.improve, "Mejorar imagen")]
                .filter(\.0).map(\.1)
            if !extras.isEmpty { l.append("Extras: \(extras.joined(separator: ", "))") }
        case .tattoo:
            l.append("Tamaño: \(j.size.label)")
            l.append("Color: \(j.color ? "A color" : "Blanco y negro")")
            if !j.bodyPlace.trimmingCharacters(in: .whitespaces).isEmpty { l.append("Lugar: \(j.bodyPlace)") }
            l.append("Horas: \(j.hours)")
        }
        l.append("")
        l.append("Costo: \(money(j.total))")
        if j.fullyPaid {
            l.append("Pagado: \(money(j.received)) (completo)")
        } else if j.received > 0 {
            l.append("Anticipo: \(money(j.received)) (\(j.percent)%)")
            l.append("Falta: \(money(j.remaining))")
        } else {
            l.append("Anticipo: sin anticipo")
            if j.total > 0 { l.append("Falta: \(money(j.remaining))") }
        }
        let pays = j.payments.filter { abs($0.amount) > 0.004 }.sorted { $0.date < $1.date }
        if !pays.isEmpty {
            l.append("Pagos: " + pays.map { "\(shortDay($0.date, calendar: calendar)) \(money($0.amount))" }.joined(separator: ", "))
        }
        if let m = j.materials, m > 0 {
            l.append("Materiales: \(money(m))")
            l.append("Ganancia: \(money(j.total - m))")
        } else {
            l.append("Ganancia: \(money(j.total)) (sin costo de materiales)")
        }
        if j.delivered {
            l.append("Entregado: Sí\(j.deliveredDate.map { " (\(shortDay($0, calendar: calendar)))" } ?? "")")
        } else {
            l.append("Entregado: No")
        }
        let notes = j.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            l.append("")
            l.append("Notas: \(notes)")
        }
        l.append("")
        l.append("— Cuota")
        return l.joined(separator: "\n")
    }

    static func jobEvent(_ j: StudioJob, at: Date, calendar: Calendar) -> [String: Any] {
        let hours = j.kind == .tattoo ? max(1, j.hours) : 1
        let end = j.date.addingTimeInterval(TimeInterval(hours * 3_600))
        let tz = calendar.timeZone.identifier
        return [
            "id": jobEventID(j.id),
            "summary": jobSummary(j),
            "description": jobDescription(j, calendar: calendar),
            "start": ["dateTime": wire.string(from: j.date), "timeZone": tz],
            "end": ["dateTime": wire.string(from: end), "timeZone": tz],
            "colorId": j.kind == .tattoo ? colorTattoo : colorDrawing,
            "reminders": ["useDefault": false, "overrides": [["method": "popup", "minutes": 1_440], ["method": "popup", "minutes": 60]]],
            "extendedProperties": props(record: jobRecord(j.id), at: at),
            "status": "confirmed"
        ]
    }

    // MARK: Cobros de gastos

    /// Fechas de cobro que deben estar en el calendario: las de los próximos meses y un vencido sin pagar.
    static func chargeDates(_ s: Subscription, now: Date) -> [Date] {
        guard s.status == .active else { return [] }
        let cal = Billing.cal
        let today = cal.startOfDay(for: now)
        let horizon = cal.date(byAdding: .day, value: horizonDays, to: today) ?? today
        var dates = Array(Billing.occurrences(s, from: today, to: horizon).prefix(maxChargesPerSub))
        if let due = Billing.due(s, now: now), due.overdue, !dates.contains(where: { Billing.sameDay($0, due.date) }) {
            dates.insert(due.date, at: 0)
        }
        return dates
    }

    static func chargeSummary(_ s: Subscription, on d: Date) -> String {
        let paid = Billing.isPaid(s, on: d)
        let amount = Billing.chargeAmount(s, on: d)
        var t = "\(paid ? "✅ " : "")\(s.autoPay ? "💳" : "🧾") \(s.name) · \(s.isVariable && !paid ? "≈ " : "")\(money(amount))"
        if s.currency != "MXN" { t += " \(s.currency)" }
        if paid { t += " · Pagado" }
        return t
    }

    static func chargeDescription(_ s: Subscription, on d: Date) -> String {
        var l: [String] = []
        l.append("Cobro: \(s.cycleDescription)")
        var method = s.paymentMethod.label
        if !s.paymentLabel.isEmpty { method += " (\(s.paymentLabel))" }
        l.append("Método: \(method)\(s.autoPay ? " · automático" : " · lo pagas tú")")
        if s.isShared, s.othersShare > 0 { l.append("Compartida: te pagan \(money(s.othersShare))") }
        if Billing.isPaid(s, on: d) { l.append("Estado: Pagado") }
        let notes = s.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { l.append("Notas: \(notes)") }
        l.append("")
        l.append("— Cuota")
        return l.joined(separator: "\n")
    }

    /// Los cobros van en su fecha de 10:00 a 12:00 (no de todo el día), como pidió Nestor.
    static let chargeStartHour = 10
    static let chargeEndHour = 12

    static func chargeEvent(_ s: Subscription, on d: Date, at: Date) -> [String: Any] {
        let cal = Billing.cal
        let start = cal.date(bySettingHour: chargeStartHour, minute: 0, second: 0, of: d) ?? d
        let end = cal.date(bySettingHour: chargeEndHour, minute: 0, second: 0, of: d) ?? start.addingTimeInterval(7_200)
        let tz = cal.timeZone.identifier
        var ev: [String: Any] = [
            "id": chargeEventID(s.id, day: d, calendar: cal),
            "summary": chargeSummary(s, on: d),
            "description": chargeDescription(s, on: d),
            "start": ["dateTime": wire.string(from: start), "timeZone": tz],
            "end": ["dateTime": wire.string(from: end), "timeZone": tz],
            "colorId": colorCharge,
            "transparency": "transparent",
            // Aviso un día antes, a la misma hora del cobro.
            "reminders": ["useDefault": false, "overrides": [["method": "popup", "minutes": 1_440]]],
            "extendedProperties": props(record: subRecord(s.id), at: at),
            "status": "confirmed"
        ]
        if let url = URL(string: s.url), !s.url.isEmpty, url.scheme?.hasPrefix("http") == true {
            ev["source"] = ["title": s.name, "url": s.url]
        }
        return ev
    }
}
