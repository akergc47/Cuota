import Foundation

// Trabajo como artista: encargos de dibujo y tatuaje, precios y cotizador.

enum StudioKind: String, Codable, CaseIterable {
    case drawing, tattoo
    var label: String { self == .drawing ? "Dibujo" : "Tatuaje" }
}

enum ContactChannel: String, Codable, CaseIterable, Identifiable {
    case whatsapp, messenger, instagram
    var id: String { rawValue }
    var label: String {
        switch self {
        case .whatsapp: return "WhatsApp"
        case .messenger: return "Messenger"
        case .instagram: return "Instagram"
        }
    }
}

struct StudioPrices: Codable, Equatable {
    var faceBW: Double = 350
    var faceColor: Double = 500
    var addSomething: Double = 150
    var removeSomething: Double = 100
    var improve: Double = 100
    /// Recargos en porcentaje por poco tiempo.
    var rush1to3: Double = 30
    var rush4to6: Double = 15
    var small: Double = 400
    var medium: Double = 800
    var large: Double = 1800
    var hour: Double = 250
    var tattooColor: Double = 30

    init() {}

    enum CodingKeys: String, CodingKey {
        case faceBW, faceColor, addSomething, removeSomething, improve, rush1to3, rush4to6, small, medium, large, hour, tattooColor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        faceBW = c.value(.faceBW, faceBW)
        faceColor = c.value(.faceColor, faceColor)
        addSomething = c.value(.addSomething, addSomething)
        removeSomething = c.value(.removeSomething, removeSomething)
        improve = c.value(.improve, improve)
        rush1to3 = c.value(.rush1to3, rush1to3)
        rush4to6 = c.value(.rush4to6, rush4to6)
        small = c.value(.small, small)
        medium = c.value(.medium, medium)
        large = c.value(.large, large)
        hour = c.value(.hour, hour)
        tattooColor = c.value(.tattooColor, tattooColor)
    }
}

enum TattooSize: Int, Codable, CaseIterable {
    case small, medium, large
    var label: String {
        switch self {
        case .small: return "Chico 5 cm"
        case .medium: return "Mediano 10 cm"
        case .large: return "Grande 20 cm"
        }
    }
}

/// Dinero recibido de un encargo (anticipo o liquidación). Negativo = corrección.
struct StudioPayment: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var amount: Double = 0

    init(date: Date, amount: Double) {
        self.date = date
        self.amount = amount
    }

    enum CodingKeys: String, CodingKey { case id, date, amount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        date = c.value(.date, date)
        amount = c.value(.amount, amount)
    }
}

struct QuoteLine: Codable, Equatable {
    var label: String
    /// `nil` = dato informativo, sin costo.
    var amount: Double?
    /// Recargo o extra: se muestra con “+”.
    var extra: Bool = false
}

struct StudioJob: Codable, Identifiable, Equatable {
    var id = UUID()
    var created = Date()
    var kind: StudioKind = .drawing
    var client = ""
    var channel: ContactChannel = .whatsapp
    var handle = ""
    var name = ""
    /// Cita del tatuaje o fecha de entrega del dibujo.
    var date = Date()

    // Dibujo
    var faces = 1
    var addSomething = false
    var removeSomething = false
    var improve = false

    // Tatuaje
    var size: TattooSize = .medium
    var bodyPlace = ""
    var hours = 2

    var color = true
    var total: Double = 0
    var lines: [QuoteLine] = []
    var payments: [StudioPayment] = []
    var delivered = false
    var deliveredDate: Date? = nil
    var notes = ""
    /// Nombres de archivo de las fotos de referencia.
    var photos: [String] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, created, kind, client, channel, handle, name, date, faces, addSomething, removeSomething, improve
        case size, bodyPlace, hours, color, total, lines, payments, delivered, deliveredDate, notes, photos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        created = c.value(.created, created)
        kind = c.value(.kind, kind)
        client = c.value(.client, client)
        channel = c.value(.channel, channel)
        handle = c.value(.handle, handle)
        name = c.value(.name, name)
        date = c.value(.date, date)
        faces = c.value(.faces, faces)
        addSomething = c.value(.addSomething, addSomething)
        removeSomething = c.value(.removeSomething, removeSomething)
        improve = c.value(.improve, improve)
        size = c.value(.size, size)
        bodyPlace = c.value(.bodyPlace, bodyPlace)
        hours = c.value(.hours, hours)
        color = c.value(.color, color)
        total = c.value(.total, total)
        lines = c.value(.lines, lines)
        payments = c.value(.payments, payments)
        delivered = c.value(.delivered, delivered)
        deliveredDate = try? c.decodeIfPresent(Date.self, forKey: .deliveredDate)
        notes = c.value(.notes, notes)
        photos = c.value(.photos, photos)
    }

    var title: String {
        if !name.trimmingCharacters(in: .whitespaces).isEmpty { return name }
        switch kind {
        case .drawing: return "Retrato · \(faces) \(faces == 1 ? "rostro" : "rostros")"
        case .tattoo: return "Tatuaje \(size.label.lowercased())"
        }
    }

    var clientName: String { client.trimmingCharacters(in: .whitespaces).isEmpty ? "Cliente" : client }

    var received: Double { max(0, payments.reduce(0) { $0 + $1.amount }) }
    var remaining: Double { max(0, total - received) }
    var fullyPaid: Bool { total > 0 && received >= total - 0.005 }
    var finished: Bool { delivered && fullyPaid }

    /// Porcentaje pagado. Solo llega a 100 cuando de verdad está todo.
    var percent: Int {
        if fullyPaid { return 100 }
        guard total > 0 else { return 0 }
        return min(99, max(0, Int((received / total * 100).rounded())))
    }

    var paymentLabel: String {
        if finished { return "Entregado y pagado" }
        if fullyPaid { return "Pagado" }
        return "\(percent)%"
    }

    /// Deja `value` como total recibido, guardando cuándo entró la diferencia.
    mutating func setReceived(_ value: Double, on date: Date) {
        var delta = max(0, value) - received
        if delta > 0.005 {
            payments.append(StudioPayment(date: date, amount: delta))
            return
        }
        while delta < -0.005, let last = payments.last {
            if last.amount + delta > 0.005 {
                payments[payments.count - 1].amount += delta
                delta = 0
            } else {
                delta += last.amount
                payments.removeLast()
            }
        }
    }

    /// Recargo por poco tiempo, en porcentaje.
    static func rushPercent(daysLeft: Int, _ p: StudioPrices) -> Double {
        if daysLeft <= 3 { return p.rush1to3 }
        if daysLeft <= 6 { return p.rush4to6 }
        return 0
    }

    /// Cotización del encargo con los precios dados. `withDate` = ya se eligió la fecha.
    func quote(prices p: StudioPrices, today: Date, calendar: Calendar, withDate: Bool = true) -> (lines: [QuoteLine], total: Double) {
        var out: [QuoteLine] = []
        var sum: Double = 0
        switch kind {
        case .drawing:
            var sub = Double(faces) * (color ? p.faceColor : p.faceBW)
            out.append(QuoteLine(label: "\(faces) \(faces == 1 ? "rostro" : "rostros") \(color ? "a color" : "blanco y negro")", amount: sub))
            for (on, label, price) in [(addSomething, "Agregar algo", p.addSomething),
                                       (removeSomething, "Quitar algo", p.removeSomething),
                                       (improve, "Mejorar imagen", p.improve)] where on {
                sub += price
                out.append(QuoteLine(label: label, amount: price, extra: true))
            }
            sum = sub
            if withDate {
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: date)).day ?? 0
                let rush = (sub * StudioJob.rushPercent(daysLeft: days, p) / 100).rounded()
                if rush > 0 {
                    let label = days <= 0 ? "Urgente (hoy)" : "Urgente (\(days) \(days == 1 ? "día" : "días"))"
                    out.append(QuoteLine(label: label, amount: rush, extra: true))
                    sum += rush
                }
            }
        case .tattoo:
            let base: Double
            switch size {
            case .small: base = p.small
            case .medium: base = p.medium
            case .large: base = p.large
            }
            out.append(QuoteLine(label: size.label, amount: base))
            out.append(QuoteLine(label: "\(hours) h de trabajo", amount: Double(hours) * p.hour))
            sum = base + Double(hours) * p.hour
            if color {
                let extra = (sum * p.tattooColor / 100).rounded()
                if extra > 0 {
                    out.append(QuoteLine(label: "A color (+\(Int(p.tattooColor))%)", amount: extra, extra: true))
                    sum += extra
                }
            }
            if !bodyPlace.isEmpty { out.append(QuoteLine(label: bodyPlace, amount: nil)) }
        }
        return (out, sum.rounded())
    }
}

struct StudioData: Codable, Equatable {
    var jobs: [StudioJob] = []
    var prices = StudioPrices()

    init() {}

    enum CodingKeys: String, CodingKey { case jobs, prices }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        jobs = c.value(.jobs, jobs)
        prices = c.value(.prices, prices)
    }

    /// Sin terminar (falta entregar o cobrar), por fecha.
    var active: [StudioJob] { jobs.filter { !$0.finished }.sorted { $0.date < $1.date } }
    var finished: [StudioJob] { jobs.filter { $0.finished }.sorted { $0.date > $1.date } }

    /// Dinero que entró en el mes de `date`.
    func earned(inMonthOf date: Date, calendar: Calendar) -> Double {
        jobs.flatMap(\.payments)
            .filter { calendar.isDate($0.date, equalTo: date, toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }
    }

    var toCollect: Double { jobs.reduce(0) { $0 + $1.remaining } }
    var withoutDeposit: Int { active.filter { $0.received <= 0 }.count }

    /// Encargos por entregar con fecha dentro del mes (o atrasados).
    func pending(_ kind: StudioKind, inMonthOf date: Date, calendar: Calendar) -> Int {
        guard let next = calendar.dateInterval(of: .month, for: date)?.end else { return 0 }
        return jobs.filter { $0.kind == kind && !$0.delivered && $0.date < next }.count
    }

    func scheduled(from start: Date, to end: Date) -> [StudioJob] {
        jobs.filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }
    }
}
