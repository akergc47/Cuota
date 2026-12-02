import AppIntents
import WidgetKit
import Foundation

// MARK: - Acciones de los widgets (botones interactivos)

struct MarkPaidIntent: AppIntent {
    static var title: LocalizedStringResource = "Marcar como pagado"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Suscripción") var subID: String
    @Parameter(title: "Fecha del cobro") var due: String

    init() {}

    init(subID: String, due: String) {
        self.subID = subID
        self.due = due
    }

    func perform() async throws -> some IntentResult {
        let id = subID
        let key = due
        await DataBridge.mutate { data in
            guard let i = data.subscriptions.firstIndex(where: { $0.id.uuidString == id }),
                  let date = Billing.date(fromKey: key) else { return }
            let s = data.subscriptions[i]
            if let k = s.payments.firstIndex(where: { Billing.sameDay($0.dueDate, date) }) {
                // Tocar otra vez deshace el pago.
                data.subscriptions[i].payments.remove(at: k)
            } else {
                let amount = Billing.chargeAmount(s, on: date)
                data.subscriptions[i].payments.append(PaymentRecord(dueDate: date, amount: amount, currency: s.currency))
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ChangePageIntent: AppIntent {
    static var title: LocalizedStringResource = "Cambiar de cobro"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Paso") var step: Int

    init() {}

    init(step: Int) {
        self.step = step
    }

    func perform() async throws -> some IntentResult {
        let defaults = SharedStore.sharedDefaults
        defaults.set(defaults.integer(forKey: "cuota.widgetPage") + step, forKey: "cuota.widgetPage")
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ToggleMemberPaidIntent: AppIntent {
    static var title: LocalizedStringResource = "Marcar pago de una persona"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Suscripción") var subID: String
    @Parameter(title: "Persona") var memberID: String
    @Parameter(title: "Periodo") var period: String

    init() {}

    init(subID: String, memberID: String, period: String) {
        self.subID = subID
        self.memberID = memberID
        self.period = period
    }

    func perform() async throws -> some IntentResult {
        let sid = subID
        let mid = memberID
        let key = period
        await DataBridge.mutate { data in
            guard let i = data.subscriptions.firstIndex(where: { $0.id.uuidString == sid }),
                  let m = data.subscriptions[i].members.firstIndex(where: { $0.id.uuidString == mid }) else { return }
            if let k = data.subscriptions[i].members[m].paidPeriods.firstIndex(of: key) {
                data.subscriptions[i].members[m].paidPeriods.remove(at: k)
            } else {
                data.subscriptions[i].members[m].paidPeriods.append(key)
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Abrir la app para agregar un gasto (widget, control, Siri)

struct OpenAddExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Nuevo gasto en Cuota"
    static var description = IntentDescription("Abre Cuota directamente en la pantalla para agregar un gasto.")
    static var openAppWhenRun: Bool = true

    init() {}

    func perform() async throws -> some IntentResult {
        SharedStore.sharedDefaults.set("add", forKey: SharedStore.pendingActionKey)
        if let handler = DataBridge.pendingActionHandler { await handler() }
        return .result()
    }
}

// MARK: - Agregar un gasto sin abrir la app (Siri, Atajos, botón de Acción)

enum FrequencyOption: String, AppEnum {
    case weekly, monthly, bimonthly, quarterly, yearly, once

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Frecuencia"
    static var caseDisplayRepresentations: [FrequencyOption: DisplayRepresentation] = [
        .weekly: "Semanal",
        .monthly: "Mensual",
        .bimonthly: "Bimestral",
        .quarterly: "Trimestral",
        .yearly: "Anual",
        .once: "Pago único"
    ]
}

struct QuickAddIntent: AppIntent {
    static var title: LocalizedStringResource = "Agregar gasto"
    static var description = IntentDescription("Registra una suscripción, recibo o gasto en Cuota.")

    @Parameter(title: "Nombre") var name: String
    @Parameter(title: "Monto") var amount: Double
    @Parameter(title: "Frecuencia", default: .monthly) var frequency: FrequencyOption
    @Parameter(title: "Próximo cobro") var nextDate: Date?

    init() {}

    func perform() async throws -> some IntentResult {
        let n = name.trimmingCharacters(in: .whitespaces)
        let value = max(0, amount)
        let freq = frequency
        let date = Calendar.current.startOfDay(for: nextDate ?? Date())
        await DataBridge.mutate { data in
            var s = Subscription(name: n.isEmpty ? "Gasto" : n, amount: value,
                                 currency: data.settings.homeCurrency, firstChargeDate: date)
            s.colorHex = data.settings.accentHex
            switch freq {
            case .weekly: s.cycleUnit = .week; s.cycleCount = 1
            case .monthly: s.cycleUnit = .month; s.cycleCount = 1
            case .bimonthly: s.cycleUnit = .month; s.cycleCount = 2
            case .quarterly: s.cycleUnit = .month; s.cycleCount = 3
            case .yearly: s.cycleUnit = .year; s.cycleCount = 1
            case .once: s.kind = .oneTime
            }
            s.sortIndex = (data.subscriptions.map(\.sortIndex).max() ?? 0) + 1
            data.subscriptions.append(s)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Configuración del widget (mantén presionado › Editar widget)

enum WidgetContent: String, AppEnum {
    case next, overdue, shared, month

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Contenido"
    static var caseDisplayRepresentations: [WidgetContent: DisplayRepresentation] = [
        .next: "Próximos cobros",
        .overdue: "Pendientes y vencidos",
        .shared: "Quién me debe",
        .month: "Gasto del mes"
    ]
}

enum WidgetTheme: String, AppEnum {
    case color, accent, light, dark

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Estilo"
    static var caseDisplayRepresentations: [WidgetTheme: DisplayRepresentation] = [
        .color: "Color del servicio",
        .accent: "Color de acento",
        .light: "Claro",
        .dark: "Oscuro"
    ]
}

struct CuotaWidgetConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget de Cuota"
    static var description = IntentDescription("Elige qué mostrar y cómo se ve.")

    @Parameter(title: "Mostrar", default: .next) var content: WidgetContent
    @Parameter(title: "Estilo", default: .color) var theme: WidgetTheme
    @Parameter(title: "Mostrar botones", default: true) var showButtons: Bool

    init() {}
}
