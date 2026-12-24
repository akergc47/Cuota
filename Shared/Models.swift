import Foundation

// MARK: - Decodificación tolerante
// Cada campo nuevo que se agregue en versiones futuras tiene un valor por defecto,
// así que un respaldo o archivo viejo nunca deja de abrir.

extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

// MARK: - Enumeraciones

enum CycleUnit: String, Codable, CaseIterable, Identifiable {
    case day, week, month, year
    var id: String { rawValue }

    func label(_ count: Int) -> String {
        switch self {
        case .day: return count == 1 ? "día" : "días"
        case .week: return count == 1 ? "semana" : "semanas"
        case .month: return count == 1 ? "mes" : "meses"
        case .year: return count == 1 ? "año" : "años"
        }
    }
}

/// Ciclos predefinidos que aparecen en el editor.
enum CyclePreset: String, CaseIterable, Identifiable {
    case weekly, biweekly, monthly, bimonthly, quarterly, semiannual, yearly, custom
    var id: String { rawValue }

    var label: String {
        switch self {
        case .weekly: return "Semanal"
        case .biweekly: return "Cada 2 semanas"
        case .monthly: return "Mensual"
        case .bimonthly: return "Bimestral"
        case .quarterly: return "Trimestral"
        case .semiannual: return "Semestral"
        case .yearly: return "Anual"
        case .custom: return "Personalizado"
        }
    }

    var unitAndCount: (CycleUnit, Int)? {
        switch self {
        case .weekly: return (.week, 1)
        case .biweekly: return (.week, 2)
        case .monthly: return (.month, 1)
        case .bimonthly: return (.month, 2)
        case .quarterly: return (.month, 3)
        case .semiannual: return (.month, 6)
        case .yearly: return (.year, 1)
        case .custom: return nil
        }
    }

    static func from(unit: CycleUnit, count: Int) -> CyclePreset {
        for p in CyclePreset.allCases {
            if let uc = p.unitAndCount, uc.0 == unit, uc.1 == count { return p }
        }
        return .custom
    }
}

enum SubStatus: String, Codable, CaseIterable {
    case active, paused, cancelled
    var label: String {
        switch self {
        case .active: return "Activa"
        case .paused: return "En pausa"
        case .cancelled: return "Cancelada"
        }
    }
}

enum SubKind: String, Codable, CaseIterable, Identifiable {
    case subscription, bill, oneTime
    var id: String { rawValue }
    var label: String {
        switch self {
        case .subscription: return "Suscripción"
        case .bill: return "Recibo del hogar"
        case .oneTime: return "Gasto único"
        }
    }
    var symbol: String {
        switch self {
        case .subscription: return "arrow.triangle.2.circlepath"
        case .bill: return "house.fill"
        case .oneTime: return "1.circle.fill"
        }
    }
}

enum UsageLevel: String, Codable, CaseIterable, Identifiable {
    case unknown, high, medium, low
    var id: String { rawValue }
    var label: String {
        switch self {
        case .unknown: return "Sin evaluar"
        case .high: return "La uso mucho"
        case .medium: return "A veces"
        case .low: return "Casi no la uso"
        }
    }
}

enum PaymentMethodKind: String, Codable, CaseIterable, Identifiable {
    case credit, debit, paypal, applePay, mercadoPago, transfer, cash, storeCredit, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .credit: return "Tarjeta de crédito"
        case .debit: return "Tarjeta de débito"
        case .paypal: return "PayPal"
        case .applePay: return "Apple Pay"
        case .mercadoPago: return "Mercado Pago"
        case .transfer: return "Transferencia"
        case .cash: return "Efectivo"
        case .storeCredit: return "Saldo / tarjeta de regalo"
        case .other: return "Otro"
        }
    }
    var symbol: String {
        switch self {
        case .credit: return "creditcard.fill"
        case .debit: return "creditcard"
        case .paypal: return "p.circle.fill"
        case .applePay: return "apple.logo"
        case .mercadoPago: return "m.circle.fill"
        case .transfer: return "arrow.left.arrow.right.circle.fill"
        case .cash: return "banknote.fill"
        case .storeCredit: return "giftcard.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }
}

enum SubCategory: String, Codable, CaseIterable, Identifiable {
    case streaming, music, gaming, software, ai, cloud, news, fitness, education
    case home, utilities, phone, transport, food, shopping, finance, insurance, health, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .streaming: return "Streaming"
        case .music: return "Música"
        case .gaming: return "Videojuegos"
        case .software: return "Software"
        case .ai: return "Inteligencia artificial"
        case .cloud: return "Nube y almacenamiento"
        case .news: return "Noticias y lectura"
        case .fitness: return "Gimnasio y deporte"
        case .education: return "Educación"
        case .home: return "Hogar"
        case .utilities: return "Servicios (luz, agua, gas)"
        case .phone: return "Telefonía e internet"
        case .transport: return "Transporte"
        case .food: return "Comida y delivery"
        case .shopping: return "Compras"
        case .finance: return "Finanzas"
        case .insurance: return "Seguros"
        case .health: return "Salud"
        case .other: return "Otros"
        }
    }

    var symbol: String {
        switch self {
        case .streaming: return "play.tv.fill"
        case .music: return "music.note"
        case .gaming: return "gamecontroller.fill"
        case .software: return "app.badge.fill"
        case .ai: return "sparkles"
        case .cloud: return "icloud.fill"
        case .news: return "newspaper.fill"
        case .fitness: return "dumbbell.fill"
        case .education: return "graduationcap.fill"
        case .home: return "house.fill"
        case .utilities: return "bolt.fill"
        case .phone: return "antenna.radiowaves.left.and.right"
        case .transport: return "car.fill"
        case .food: return "fork.knife"
        case .shopping: return "bag.fill"
        case .finance: return "building.columns.fill"
        case .insurance: return "shield.lefthalf.filled"
        case .health: return "cross.case.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .streaming: return "#E5484D"
        case .music: return "#30A46C"
        case .gaming: return "#6E56CF"
        case .software: return "#0091FF"
        case .ai: return "#D6409F"
        case .cloud: return "#05A2C2"
        case .news: return "#F76808"
        case .fitness: return "#E54D2E"
        case .education: return "#3E63DD"
        case .home: return "#AD7F58"
        case .utilities: return "#F5D90A"
        case .phone: return "#12A594"
        case .transport: return "#5B5BD6"
        case .food: return "#FFB224"
        case .shopping: return "#E93D82"
        case .finance: return "#29A383"
        case .insurance: return "#8E4EC6"
        case .health: return "#DC3E42"
        case .other: return "#8B8D98"
        }
    }
}

// MARK: - Personas que comparten un plan

struct Member: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String = ""
    /// Lo que esta persona te debe por cada cobro, en la moneda de la suscripción.
    var share: Double = 0
    /// Periodos (clave "yyyy-MM-dd" del cobro) en los que ya te pagó.
    var paidPeriods: [String] = []
    var phone: String = ""

    init(name: String = "", share: Double = 0) {
        self.name = name
        self.share = share
    }

    enum CodingKeys: String, CodingKey { case id, name, share, paidPeriods, phone }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        name = c.value(.name, name)
        share = c.value(.share, share)
        paidPeriods = c.value(.paidPeriods, paidPeriods)
        phone = c.value(.phone, phone)
    }
}

// MARK: - Historial

struct PaymentRecord: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Cuándo marcaste el pago.
    var date: Date = Date()
    /// El cobro al que corresponde.
    var dueDate: Date = Date()
    var amount: Double = 0
    var currency: String = "MXN"
    var note: String = ""

    init(date: Date = Date(), dueDate: Date, amount: Double, currency: String, note: String = "") {
        self.date = date
        self.dueDate = dueDate
        self.amount = amount
        self.currency = currency
        self.note = note
    }

    enum CodingKeys: String, CodingKey { case id, date, dueDate, amount, currency, note }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        date = c.value(.date, date)
        dueDate = c.value(.dueDate, dueDate)
        amount = c.value(.amount, amount)
        currency = c.value(.currency, currency)
        note = c.value(.note, note)
    }
}

struct PriceChange: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date = Date()
    var oldAmount: Double = 0
    var newAmount: Double = 0

    init(date: Date = Date(), oldAmount: Double, newAmount: Double) {
        self.date = date
        self.oldAmount = oldAmount
        self.newAmount = newAmount
    }

    enum CodingKeys: String, CodingKey { case id, date, oldAmount, newAmount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        date = c.value(.date, date)
        oldAmount = c.value(.oldAmount, oldAmount)
        newAmount = c.value(.newAmount, newAmount)
    }
}

// MARK: - Suscripción / recibo / gasto

struct Subscription: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String = ""
    var catalogID: String? = nil
    var kind: SubKind = .subscription
    var category: SubCategory = .other

    var amount: Double = 0
    var currency: String = "MXN"
    /// El monto cambia cada periodo (luz, agua...). Al pagar se pide el monto real.
    var isVariable: Bool = false

    var cycleUnit: CycleUnit = .month
    var cycleCount: Int = 1
    /// Fecha de referencia del ciclo: el primer cobro (o el próximo, si no recuerdas el primero).
    var firstChargeDate: Date = Date()
    /// Fin de contrato o plan con fecha límite.
    var endDate: Date? = nil
    /// Se cobra solo (tarjeta domiciliada). Si es falso, el pago es manual y puede quedar vencido.
    var autoPay: Bool = true

    var isTrial: Bool = false
    var trialEndDate: Date? = nil

    var status: SubStatus = .active
    var cancelledDate: Date? = nil
    var pausedDate: Date? = nil

    // Apariencia
    var iconSymbol: String = ""
    var iconEmoji: String = ""
    var iconImageData: Data? = nil
    var colorHex: String = "#7C5CFF"
    /// Figura 3D de la tarjeta (ver `Model3DKind`). "auto" la elige por el nombre.
    var model3D: String = "auto"

    var paymentMethod: PaymentMethodKind = .credit
    var paymentLabel: String = ""
    var notes: String = ""
    var url: String = ""
    var usage: UsageLevel = .unknown

    var remindersEnabled: Bool = true
    /// Si es nil se usan los días configurados en Ajustes.
    var customReminderDays: [Int]? = nil

    var isShared: Bool = false
    var members: [Member] = []

    var payments: [PaymentRecord] = []
    var priceHistory: [PriceChange] = []
    /// Cambios hechos para ahorrar (ver `ChangeSavings`).
    var changes: [ExpenseChange] = []
    var pauses: [PauseSpan] = []
    /// Recibos variables: el promedio solo usa pagos hechos desde esta fecha.
    var averageSince: Date? = nil

    var sortIndex: Int = 0
    var createdAt: Date = Date()

    init(name: String, amount: Double, currency: String, firstChargeDate: Date) {
        self.name = name
        self.amount = amount
        self.currency = currency
        self.firstChargeDate = firstChargeDate
    }

    enum CodingKeys: String, CodingKey {
        case id, name, catalogID, kind, category, amount, currency, isVariable
        case cycleUnit, cycleCount, firstChargeDate, endDate, autoPay
        case isTrial, trialEndDate, status, cancelledDate, pausedDate
        case iconSymbol, iconEmoji, iconImageData, colorHex, model3D
        case paymentMethod, paymentLabel, notes, url, usage
        case remindersEnabled, customReminderDays, isShared, members
        case payments, priceHistory, changes, pauses, averageSince, sortIndex, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, id)
        name = c.value(.name, name)
        catalogID = c.value(.catalogID, catalogID)
        kind = c.value(.kind, kind)
        category = c.value(.category, category)
        amount = c.value(.amount, amount)
        currency = c.value(.currency, currency)
        isVariable = c.value(.isVariable, isVariable)
        cycleUnit = c.value(.cycleUnit, cycleUnit)
        cycleCount = max(1, c.value(.cycleCount, cycleCount))
        firstChargeDate = c.value(.firstChargeDate, firstChargeDate)
        endDate = c.value(.endDate, endDate)
        autoPay = c.value(.autoPay, autoPay)
        isTrial = c.value(.isTrial, isTrial)
        trialEndDate = c.value(.trialEndDate, trialEndDate)
        status = c.value(.status, status)
        cancelledDate = c.value(.cancelledDate, cancelledDate)
        pausedDate = c.value(.pausedDate, pausedDate)
        iconSymbol = c.value(.iconSymbol, iconSymbol)
        iconEmoji = c.value(.iconEmoji, iconEmoji)
        iconImageData = c.value(.iconImageData, iconImageData)
        colorHex = c.value(.colorHex, colorHex)
        model3D = c.value(.model3D, model3D)
        paymentMethod = c.value(.paymentMethod, paymentMethod)
        paymentLabel = c.value(.paymentLabel, paymentLabel)
        notes = c.value(.notes, notes)
        url = c.value(.url, url)
        usage = c.value(.usage, usage)
        remindersEnabled = c.value(.remindersEnabled, remindersEnabled)
        customReminderDays = c.value(.customReminderDays, customReminderDays)
        isShared = c.value(.isShared, isShared)
        members = c.value(.members, members)
        payments = c.value(.payments, payments)
        priceHistory = c.value(.priceHistory, priceHistory)
        changes = c.value(.changes, changes)
        pauses = c.value(.pauses, pauses)
        averageSince = c.value(.averageSince, averageSince)
        sortIndex = c.value(.sortIndex, sortIndex)
        createdAt = c.value(.createdAt, createdAt)
    }

    // Ayudas
    var isActive: Bool { status == .active }

    var trialIsRunning: Bool {
        guard isTrial, let end = trialEndDate else { return false }
        return end > Date()
    }

    /// Lo que otros te pagan por cada cobro.
    var othersShare: Double {
        guard isShared else { return 0 }
        return members.reduce(0) { $0 + $1.share }
    }

    /// Lo que realmente sale de tu bolsillo por cobro.
    var myShare: Double { max(0, amount - othersShare) }

    var cycleDescription: String {
        if kind == .oneTime { return "Pago único" }
        let preset = CyclePreset.from(unit: cycleUnit, count: cycleCount)
        if preset != .custom { return preset.label }
        return "Cada \(cycleCount) \(cycleUnit.label(cycleCount))"
    }
}

// MARK: - Ajustes

enum SortMode: String, Codable, CaseIterable, Identifiable {
    case date, manual, alphabetical, category, price
    var id: String { rawValue }
    var label: String {
        switch self {
        case .date: return "Fecha de cobro"
        case .manual: return "Manual"
        case .alphabetical: return "A–Z"
        case .category: return "Categoría"
        case .price: return "Precio"
        }
    }
    var symbol: String {
        switch self {
        case .date: return "calendar"
        case .manual: return "hand.draw"
        case .alphabetical: return "textformat"
        case .category: return "square.grid.2x2"
        case .price: return "dollarsign.circle"
        }
    }
}

enum CardStyle: String, Codable, CaseIterable, Identifiable {
    case carousel, wallet, list, compact, grid, bars, mosaic, timeline, deck
    var id: String { rawValue }
    var label: String {
        switch self {
        case .carousel: return "Baraja"
        case .wallet: return "Cartera"
        case .list: return "Lista"
        case .compact: return "Compacta"
        case .grid: return "Cuadrícula"
        case .bars: return "Barras"
        case .mosaic: return "Mosaico"
        case .timeline: return "Línea de tiempo"
        case .deck: return "Mazo"
        }
    }
    var symbol: String {
        switch self {
        case .carousel: return "rectangle.on.rectangle.angled"
        case .wallet: return "wallet.pass.fill"
        case .list: return "list.bullet"
        case .compact: return "list.dash"
        case .grid: return "square.grid.2x2.fill"
        case .bars: return "chart.bar.doc.horizontal.fill"
        case .mosaic: return "square.grid.3x1.below.line.grid.1x2.fill"
        case .timeline: return "calendar.day.timeline.left"
        case .deck: return "rectangle.stack.fill"
        }
    }
}

/// Filtros rápidos de la pantalla de inicio.
enum HomeFilter: String, CaseIterable, Identifiable {
    case all, foreign, trials, shared, bills, oneTime, lowUse, overdue
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Todas"
        case .foreign: return "Otra moneda"
        case .trials: return "Pruebas"
        case .shared: return "Compartidas"
        case .bills: return "Hogar"
        case .oneTime: return "Únicos"
        case .lowUse: return "Poco uso"
        case .overdue: return "Vencidos"
        }
    }
    var symbol: String {
        switch self {
        case .all: return "square.stack.fill"
        case .foreign: return "globe"
        case .trials: return "hourglass"
        case .shared: return "person.2"
        case .bills: return "house"
        case .oneTime: return "1.circle"
        case .lowUse: return "zzz"
        case .overdue: return "exclamationmark.triangle"
        }
    }
}

enum SurfaceStyle: String, Codable, CaseIterable, Identifiable {
    case solid, gradient, glass
    var id: String { rawValue }
    var label: String {
        switch self {
        case .solid: return "Sólido"
        case .gradient: return "Degradado"
        case .glass: return "Liquid Glass"
        }
    }
}

enum BackgroundTheme: String, Codable, CaseIterable, Identifiable {
    case system, midnight, aurora, sunset, ocean, forest, graphite, candy, mesh
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Sistema"
        case .midnight: return "Medianoche"
        case .aurora: return "Aurora"
        case .sunset: return "Atardecer"
        case .ocean: return "Océano"
        case .forest: return "Bosque"
        case .graphite: return "Grafito"
        case .candy: return "Caramelo"
        case .mesh: return "Malla viva"
        }
    }
    /// Colores del degradado (de arriba a abajo).
    var hexes: [String] {
        switch self {
        case .system: return []
        case .midnight: return ["#0B1026", "#1B1F4B", "#2A1B3D"]
        case .aurora: return ["#0F2027", "#1D5C63", "#3FA796"]
        case .sunset: return ["#3A1C71", "#D76D77", "#FFAF7B"]
        case .ocean: return ["#0F2B46", "#1565C0", "#4FC3F7"]
        case .forest: return ["#0B1F14", "#1E4D2B", "#4C8C4A"]
        case .graphite: return ["#141414", "#232526", "#414345"]
        case .candy: return ["#FBC2EB", "#E0C3FC", "#A6C1EE"]
        case .mesh: return ["#5B2A86", "#1B98E0", "#F45B69"]
        }
    }
    var isDark: Bool { self != .system && self != .candy }
}

enum SchemePreference: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Automático"
        case .light: return "Claro"
        case .dark: return "Oscuro"
        }
    }
}

struct AppSettings: Codable, Hashable {
    var homeCurrency: String = Locale.current.currency?.identifier ?? "MXN"
    var countryCode: String = Locale.current.region?.identifier ?? "MX"

    // Recordatorios
    var notificationsEnabled: Bool = true
    var reminderDays: [Int] = [7, 3, 1]
    var remindOnDay: Bool = true
    var reminderHour: Int = 9
    var reminderMinute: Int = 0
    var trialReminderDays: [Int] = [3, 1]
    var weeklySummary: Bool = false
    var overdueReminders: Bool = true
    var badgeDueToday: Bool = true

    // Calendario del teléfono
    var calendarSync: Bool = false
    var calendarAlarmDaysBefore: Int = 1
    var calendarIncludeTrials: Bool = true

    // Lista
    var sortMode: SortMode = .date
    var showCancelled: Bool = true

    // Apariencia
    var cardStyle: CardStyle = .carousel
    var surface: SurfaceStyle = .gradient
    var background: BackgroundTheme = .system
    var accentHex: String = "#7C5CFF"
    var scheme: SchemePreference = .system
    var showCents: Bool = true

    // Dinero
    var monthlyBudget: Double = 0
    var countOnlyMyShare: Bool = false

    // Seguridad
    var biometricLock: Bool = false
    var hideAmounts: Bool = false

    // Actualizaciones
    var autoCheckUpdates: Bool = true

    var hasOnboarded: Bool = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case homeCurrency, countryCode, notificationsEnabled, reminderDays, remindOnDay
        case reminderHour, reminderMinute, trialReminderDays, weeklySummary, overdueReminders, badgeDueToday
        case calendarSync, calendarAlarmDaysBefore, calendarIncludeTrials
        case sortMode, showCancelled, cardStyle, surface, background, accentHex, scheme, showCents
        case monthlyBudget, countOnlyMyShare, biometricLock, hasOnboarded, hideAmounts, autoCheckUpdates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        homeCurrency = c.value(.homeCurrency, homeCurrency)
        countryCode = c.value(.countryCode, countryCode)
        notificationsEnabled = c.value(.notificationsEnabled, notificationsEnabled)
        reminderDays = c.value(.reminderDays, reminderDays)
        remindOnDay = c.value(.remindOnDay, remindOnDay)
        reminderHour = c.value(.reminderHour, reminderHour)
        reminderMinute = c.value(.reminderMinute, reminderMinute)
        trialReminderDays = c.value(.trialReminderDays, trialReminderDays)
        weeklySummary = c.value(.weeklySummary, weeklySummary)
        overdueReminders = c.value(.overdueReminders, overdueReminders)
        badgeDueToday = c.value(.badgeDueToday, badgeDueToday)
        calendarSync = c.value(.calendarSync, calendarSync)
        calendarAlarmDaysBefore = c.value(.calendarAlarmDaysBefore, calendarAlarmDaysBefore)
        calendarIncludeTrials = c.value(.calendarIncludeTrials, calendarIncludeTrials)
        sortMode = c.value(.sortMode, sortMode)
        showCancelled = c.value(.showCancelled, showCancelled)
        cardStyle = c.value(.cardStyle, cardStyle)
        surface = c.value(.surface, surface)
        background = c.value(.background, background)
        accentHex = c.value(.accentHex, accentHex)
        scheme = c.value(.scheme, scheme)
        showCents = c.value(.showCents, showCents)
        monthlyBudget = c.value(.monthlyBudget, monthlyBudget)
        countOnlyMyShare = c.value(.countOnlyMyShare, countOnlyMyShare)
        biometricLock = c.value(.biometricLock, biometricLock)
        hasOnboarded = c.value(.hasOnboarded, hasOnboarded)
        hideAmounts = c.value(.hideAmounts, hideAmounts)
        autoCheckUpdates = c.value(.autoCheckUpdates, autoCheckUpdates)
    }
}

// MARK: - Tipos de cambio

struct ExchangeRates: Codable, Hashable {
    /// Unidades de cada moneda por 1 USD.
    var rates: [String: Double] = [:]
    var updated: Date? = nil

    init() {}

    enum CodingKeys: String, CodingKey { case rates, updated }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rates = c.value(.rates, rates)
        updated = c.value(.updated, updated)
    }

    /// Convierte un monto entre monedas. Devuelve nil si falta alguna tasa.
    func convert(_ amount: Double, from: String, to: String) -> Double? {
        if from == to { return amount }
        guard let rFrom = rates[from], let rTo = rates[to], rFrom > 0 else { return nil }
        return amount / rFrom * rTo
    }
}

// MARK: - Raíz del archivo

struct AppData: Codable {
    var version: Int = 1
    var subscriptions: [Subscription] = []
    var settings: AppSettings = AppSettings()
    var rates: ExchangeRates = ExchangeRates()
    var savings: SavingsData = SavingsData()
    var studio: StudioData = StudioData()

    init() {}

    enum CodingKeys: String, CodingKey { case version, subscriptions, settings, rates, savings, studio }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.value(.version, version)
        subscriptions = c.value(.subscriptions, subscriptions)
        settings = c.value(.settings, settings)
        rates = c.value(.rates, rates)
        savings = c.value(.savings, savings)
        studio = c.value(.studio, studio)
    }
}
