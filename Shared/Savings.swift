import Foundation

// MARK: - Ahorro (independiente de los cobros: no aparece en el Calendario)

enum SavingsAccount: String, Codable, CaseIterable, Identifiable {
    case work, personal
    var id: String { rawValue }
    var label: String { self == .work ? "Trabajo" : "Personal" }
    var symbol: String { self == .work ? "briefcase.fill" : "person.fill" }
    var colorHex: String { self == .work ? "#0091FF" : "#30A46C" }
}

struct SavingsEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    /// Positivo: ingreso. Negativo: retiro.
    var amount: Double = 0
    var account: SavingsAccount = .personal
    var note: String = ""

    init(date: Date = Date(), amount: Double, account: SavingsAccount, note: String = "") {
        self.date = date
        self.amount = amount
        self.account = account
        self.note = note
    }

    enum CodingKeys: String, CodingKey { case id, date, amount, account, note }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? id
        date = (try? c.decode(Date.self, forKey: .date)) ?? date
        amount = (try? c.decode(Double.self, forKey: .amount)) ?? amount
        account = (try? c.decode(SavingsAccount.self, forKey: .account)) ?? account
        note = (try? c.decode(String.self, forKey: .note)) ?? note
    }
}

struct SavingsGoal: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String = ""
    var target: Double = 0
    var deadline = Date()

    init(name: String, target: Double, deadline: Date) {
        self.name = name
        self.target = target
        self.deadline = deadline
    }

    enum CodingKeys: String, CodingKey { case id, name, target, deadline }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? id
        name = (try? c.decode(String.self, forKey: .name)) ?? name
        target = (try? c.decode(Double.self, forKey: .target)) ?? target
        deadline = (try? c.decode(Date.self, forKey: .deadline)) ?? deadline
    }
}

/// Cuánto apartar cada cierto tiempo para llegar a una meta.
struct SavingsPlanStep: Identifiable, Equatable {
    var id: String { title }
    let title: String
    let amount: Double
    let times: Int
}

struct SavingsData: Codable, Hashable {
    var entries: [SavingsEntry] = []
    var goals: [SavingsGoal] = []
    /// Ahorro fijo semanal del trabajo (0 = sin definir).
    var weeklyWork: Double = 0

    init() {}

    enum CodingKeys: String, CodingKey { case entries, goals, weeklyWork }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = (try? c.decode([SavingsEntry].self, forKey: .entries)) ?? []
        goals = (try? c.decode([SavingsGoal].self, forKey: .goals)) ?? []
        weeklyWork = (try? c.decode(Double.self, forKey: .weeklyWork)) ?? 0
    }

    func balance(_ account: SavingsAccount? = nil) -> Double {
        entries.filter { account == nil || $0.account == account }.reduce(0) { $0 + $1.amount }
    }

    /// Ahorro neto por semana según los movimientos de las últimas 12 semanas.
    func averageWeekly(_ account: SavingsAccount, now: Date = Date()) -> Double {
        let mine = entries.filter { $0.account == account && $0.date <= now }
        guard let first = mine.map(\.date).min() else { return 0 }
        let window: Double = 12 * 7 * 86_400
        let start = max(first, now.addingTimeInterval(-window))
        let net = mine.filter { $0.date >= start }.reduce(0) { $0 + $1.amount }
        // El primer movimiento cuenta como una semana completa.
        let weeks = max(1, (now.timeIntervalSince(start) / (7 * 86_400)).rounded(.down) + 1)
        return net / weeks
    }

    /// Ritmo semanal para proyectar: el fijo del trabajo (si existe) más el promedio personal.
    func weeklyPace(now: Date = Date()) -> Double {
        let work = weeklyWork > 0 ? weeklyWork : averageWeekly(.work, now: now)
        return work + averageWeekly(.personal, now: now)
    }

    func projected(at date: Date, now: Date = Date()) -> Double {
        let weeks = max(0, date.timeIntervalSince(now)) / (7 * 86_400)
        return balance() + weeklyPace(now: now) * weeks
    }

    /// Fecha en la que se llega a `target` al ritmo actual (nil si no se avanza).
    func arrival(_ target: Double, now: Date = Date()) -> Date? {
        let left = target - balance()
        if left <= 0 { return now }
        let pace = weeklyPace(now: now)
        guard pace > 0, left / pace < 5_200 else { return nil }
        return now.addingTimeInterval(left / pace * 7 * 86_400)
    }

    /// Plan para juntar lo que falta antes de la fecha límite.
    func plan(for goal: SavingsGoal, now: Date = Date()) -> [SavingsPlanStep] {
        let left = goal.target - balance()
        guard left > 0 else { return [] }
        let days = max(1, Int((goal.deadline.timeIntervalSince(now) / 86_400).rounded(.up)))
        let periods: [(String, Double)] = [
            ("Por día", 1), ("Por semana", 7), ("Por quincena", 15.22), ("Por mes", 30.44),
            ("Por bimestre", 60.88), ("Por trimestre", 91.31)
        ]
        return periods.compactMap { title, length in
            // Solo los periodos que caben en el tiempo que queda.
            guard Double(days) >= length.rounded(.down) else { return nil }
            let times = max(1, Int(Double(days) / length))
            return SavingsPlanStep(title: title, amount: left / Double(times), times: times)
        }
    }

    /// El primer 30 de junio y 31 de diciembre que estén al menos a 30 días.
    static func milestones(now: Date = Date(), calendar: Calendar = .current) -> (mid: Date, end: Date) {
        let limit = now.addingTimeInterval(30 * 86_400)
        let year = calendar.component(.year, from: now)
        func next(_ month: Int, _ day: Int) -> Date {
            for y in year...(year + 2) {
                if let d = calendar.date(from: DateComponents(year: y, month: month, day: day, hour: 12)), d >= limit {
                    return d
                }
            }
            return limit
        }
        return (next(6, 30), next(12, 31))
    }
}
