import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Fila con el ícono en un cuadro de color, como en la app Configuración de iOS.
struct SettingsLabel: View {
    let title: String
    let symbol: String
    let color: Color

    init(_ title: String, _ symbol: String, _ color: Color) {
        self.title = title
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager
    var onClose: (() -> Void)? = nil

    @State private var showCurrency = false
    @State private var budgetText = ""
    @State private var alertMessage: String? = nil

    var body: some View {
        let st = store.data.settings
        NavigationStack {
            Form {
                Section("Dinero") {
                    Button { showCurrency = true } label: {
                        LabeledContent("Moneda principal") {
                            Text("\(Currencies.flagFor(currency: st.homeCurrency)) \(st.homeCurrency)").foregroundStyle(.secondary)
                        }
                    }
                    .tint(Color.primary)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tipos de cambio")
                            Text(ratesSubtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.isRefreshingRates {
                            ProgressView()
                        } else {
                            Button("Actualizar") { Task { await store.refreshRatesIfNeeded(force: true) } }
                        }
                    }
                    HStack {
                        Text("Presupuesto mensual")
                        Spacer()
                        TextField("Sin límite", text: $budgetText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 130)
                            .submitLabel(.done)
                            .onSubmit { saveBudget(); hideKeyboard() }
                            .onChange(of: budgetText) { saveBudget() }
                    }
                    Toggle("Sumar solo mi parte de lo compartido", isOn: $store.data.settings.countOnlyMyShare)
                }

                Section("Personalizar") {
                    NavigationLink { AppearanceSettingsView() } label: {
                        SettingsLabel("Apariencia, temas e ícono", "paintpalette.fill", .indigo)
                    }
                    NavigationLink { NotificationSettingsView() } label: {
                        SettingsLabel("Notificaciones", "bell.badge.fill", .red)
                    }
                    NavigationLink { CalendarSettingsView() } label: {
                        SettingsLabel("Calendario y Recordatorios", "calendar", .orange)
                    }
                    Picker(selection: $store.data.settings.sortMode) {
                        ForEach(SortMode.allCases) { m in Text(m.label).tag(m) }
                    } label: {
                        SettingsLabel("Ordenar por", "arrow.up.arrow.down", .blue)
                    }
                    Toggle(isOn: $store.data.settings.showCancelled) {
                        SettingsLabel("Mostrar canceladas", "xmark", .gray)
                    }
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { st.biometricLock },
                        set: { on in
                            Task {
                                if await Biometrics.authenticate() {
                                    store.data.settings.biometricLock = on
                                }
                            }
                        })) {
                        SettingsLabel("Bloquear con \(Biometrics.label)", "faceid", .green)
                    }
                } header: {
                    Text("Privacidad")
                } footer: {
                    Text("Tus datos se guardan solo en este iPhone. Cuota no se conecta a tu banco, no pide contraseñas, no mueve dinero y no tiene anuncios. Lo único que consulta en internet son los tipos de cambio del día.")
                }

                Section {
                    Toggle(isOn: $store.data.settings.hideAmounts) {
                        SettingsLabel("Ocultar montos", "eye.slash.fill", .gray)
                    }
                }

                UpdatesSection()

                Section("Cuota para PC") {
                    NavigationLink { PCLinkView() } label: {
                        SettingsLabel("Sincronizar con PC", "desktopcomputer", .teal)
                    }
                }

                Section("Datos") {
                    NavigationLink { DataSettingsView() } label: {
                        SettingsLabel("Respaldo, importar y exportar", "externaldrive.fill", .gray)
                    }
                }

                Section {
                    LabeledContent("Versión", value: appVersion)
                    LabeledContent("Suscripciones guardadas", value: "\(store.data.subscriptions.count)")
                    LabeledContent("Widget", value: SharedStore.isSharedWithWidget ? "Conectado" : "Requiere App Group")
                } header: {
                    Text("Acerca de")
                }
            }
            .tabBarSpace()
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(ThemeBackground(theme: st.background))
            .navigationTitle("Configuración")
            .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if let onClose { Button("Cerrar", action: onClose) }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { hideKeyboard() }
                    .font(.body.weight(.semibold))
            }
            }
            .sheet(isPresented: Binding(get: { store.pendingPCLink != nil }, set: { if !$0 { store.pendingPCLink = nil } })) {
                NavigationStack {
                    PCLinkView(initial: store.pendingPCLink)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { store.pendingPCLink = nil } } }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showCurrency) {
                CurrencyPickerView(selection: $store.data.settings.homeCurrency)
            }
            .onAppear {
                budgetText = st.monthlyBudget > 0 ? EditSubscriptionView.format(st.monthlyBudget) : ""
            }
        }
    }

    private var ratesSubtitle: String {
        guard let u = store.data.rates.updated else { return "Aún sin descargar" }
        return "Actualizados " + u.formatted(.relative(presentation: .named))
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func saveBudget() {
        let v = EditSubscriptionView.parse(budgetText)
        if store.data.settings.monthlyBudget != v { store.data.settings.monthlyBudget = v }
    }
}

// MARK: - Apariencia

struct AppIconOption: Identifiable {
    let iconName: String?
    let label: String
    let preview: String
    var id: String { iconName ?? "default" }

    static let all: [AppIconOption] = [
        AppIconOption(iconName: nil, label: "Clásico", preview: "IconPreview-Clasico"),
        AppIconOption(iconName: "AppIcon-Noche", label: "Noche", preview: "IconPreview-Noche"),
        AppIconOption(iconName: "AppIcon-Aurora", label: "Aurora", preview: "IconPreview-Aurora"),
        AppIconOption(iconName: "AppIcon-Atardecer", label: "Atardecer", preview: "IconPreview-Atardecer"),
        AppIconOption(iconName: "AppIcon-Claro", label: "Claro", preview: "IconPreview-Claro"),
        AppIconOption(iconName: "AppIcon-Oro", label: "Oro", preview: "IconPreview-Oro"),
        AppIconOption(iconName: "AppIcon-Neon", label: "Neón", preview: "IconPreview-Neon"),
        AppIconOption(iconName: "AppIcon-Cristal", label: "Cristal", preview: "IconPreview-Cristal")
    ]
}

struct AppearanceSettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var currentIcon: String? = nil

    private var previewSub: Subscription {
        if let first = store.ledger.active.first { return first }
        var s = Subscription(name: "Netflix", amount: 299, currency: store.data.settings.homeCurrency,
                             firstChargeDate: Billing.cal.date(byAdding: .day, value: 3, to: Date()) ?? Date())
        s.colorHex = "#E50914"
        return s
    }

    var body: some View {
        let st = store.data.settings
        Form {
            Section {
                WalletCard(sub: previewSub)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    .listRowBackground(ThemeBackground(theme: st.background))
            }

            Section("Estilo de tarjetas") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(CardStyle.allCases) { style in
                        let on = st.cardStyle == style
                        Button {
                            withAnimation { store.data.settings.cardStyle = style }
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: style.symbol).font(.title3)
                                Text(style.label).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(on ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(on ? Color.accentColor : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                Picker("Superficie", selection: $store.data.settings.surface) {
                    ForEach(SurfaceStyle.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Superficie")
            } footer: {
                Text("Liquid Glass usa el vidrio de iOS 26. En versiones anteriores se muestra un vidrio esmerilado. Luce mejor con un fondo de color.")
            }

            Section("Fondo") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(BackgroundTheme.allCases) { theme in
                        let on = st.background == theme
                        Button {
                            withAnimation { store.data.settings.background = theme }
                        } label: {
                            VStack(spacing: 6) {
                                ThemeSwatch(theme: theme)
                                    .frame(height: 70)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(on ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: on ? 3 : 1))
                                Text(theme.label).font(.caption.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Color de acento") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 9), spacing: 10) {
                    ForEach(Palette.accents, id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(height: 30)
                            .overlay(Circle().strokeBorder(Color.primary, lineWidth: st.accentHex == hex ? 3 : 0))
                            .onTapGesture { store.data.settings.accentHex = hex }
                    }
                }
                ColorPicker("Personalizado", selection: Binding(
                    get: { Color(hex: st.accentHex) },
                    set: { store.data.settings.accentHex = $0.hexString }), supportsOpacity: false)
            }

            Section("Modo") {
                Picker("Modo", selection: $store.data.settings.scheme) {
                    ForEach(SchemePreference.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
                .disabled(st.background != .system)
                if st.background != .system {
                    Text("Con un fondo de color, el modo se ajusta al fondo.").font(.footnote).foregroundStyle(.secondary)
                }
                Toggle("Mostrar centavos", isOn: $store.data.settings.showCents)
            }

            Section("Ícono de la app") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                    ForEach(AppIconOption.all) { option in
                        let on = currentIcon == option.iconName
                        Button {
                            UIApplication.shared.setAlternateIconName(option.iconName) { error in
                                DispatchQueue.main.async {
                                    if error == nil { currentIcon = option.iconName }
                                }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Image(option.preview)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 60, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(on ? Color.accentColor : Color.clear, lineWidth: 3))
                                Text(option.label).font(.caption2.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .tabBarSpace()
        .navigationTitle("Apariencia")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { currentIcon = UIApplication.shared.alternateIconName }
    }
}

struct ThemeSwatch: View {
    let theme: BackgroundTheme
    var body: some View {
        if theme == .system {
            HStack(spacing: 0) {
                Color(white: 0.95)
                Color(white: 0.1)
            }
        } else {
            LinearGradient(colors: theme.hexes.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

// MARK: - Notificaciones

struct NotificationSettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var pendingCount = 0

    var body: some View {
        let st = store.data.settings
        Form {
            Section {
                switch status {
                case .denied:
                    Label("Las notificaciones están desactivadas para Cuota.", systemImage: "bell.slash.fill")
                        .foregroundStyle(.red)
                    Button("Abrir Ajustes del iPhone") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                case .notDetermined:
                    Button {
                        Task {
                            _ = await NotificationManager.requestPermission()
                            await refresh()
                            await NotificationManager.reschedule(store.data)
                        }
                    } label: { Label("Permitir notificaciones", systemImage: "bell.badge") }
                default:
                    Label("Notificaciones permitidas", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Toggle("Recordatorios de cobro", isOn: $store.data.settings.notificationsEnabled)
            } footer: {
                Text("Hay \(pendingCount) avisos programados. iOS permite hasta 64; Cuota siempre programa los más cercanos y los renueva al abrir la app.")
            }

            if st.notificationsEnabled {
                Section {
                    DayChips(choices: [30, 14, 7, 5, 3, 2, 1], selection: $store.data.settings.reminderDays)
                    Toggle("También el mismo día", isOn: $store.data.settings.remindOnDay)
                    DatePicker("Hora del aviso", selection: Binding(
                        get: {
                            Billing.cal.date(bySettingHour: st.reminderHour, minute: st.reminderMinute, second: 0, of: Date()) ?? Date()
                        },
                        set: { d in
                            let c = Billing.cal.dateComponents([.hour, .minute], from: d)
                            store.data.settings.reminderHour = c.hour ?? 9
                            store.data.settings.reminderMinute = c.minute ?? 0
                        }), displayedComponents: .hourAndMinute)
                } header: {
                    Text("Antes de cada cobro")
                } footer: {
                    Text("Por defecto: 7, 3 y 1 día antes, a las 9:00. Cada suscripción puede tener sus propios días.")
                }

                Section("Pruebas gratis") {
                    DayChips(choices: [7, 5, 3, 2, 1], selection: $store.data.settings.trialReminderDays)
                }

                Section("Seguimiento") {
                    Toggle("Insistir con pagos vencidos", isOn: $store.data.settings.overdueReminders)
                    Toggle("Resumen semanal (lunes)", isOn: $store.data.settings.weeklySummary)
                    Toggle("Globo en el ícono con cobros de hoy", isOn: $store.data.settings.badgeDueToday)
                }

                Section {
                    Button {
                        NotificationManager.sendTest(store.data)
                        store.showToast("Llegará en 5 segundos")
                    } label: { Label("Enviar notificación de prueba", systemImage: "paperplane") }
                }
            }
        }
        .tabBarSpace()
        .navigationTitle("Notificaciones")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: store.data.settings) {
            Task {
                try? await Task.sleep(nanoseconds: 900_000_000)
                await refresh()
            }
        }
    }

    private func refresh() async {
        status = await NotificationManager.authorizationStatus()
        pendingCount = await NotificationManager.center.pendingNotificationRequests().count
    }
}

// MARK: - Calendario y Recordatorios

struct CalendarSettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager
    @State private var alertMessage: String? = nil
    @State private var working = false

    var body: some View {
        let st = store.data.settings
        Form {
            Section {
                Toggle("Agregar cobros al Calendario", isOn: Binding(
                    get: { st.calendarSync && calendar.hasEventAccess },
                    set: { on in
                        if on {
                            Task {
                                if await calendar.requestEventAccess() {
                                    store.data.settings.calendarSync = true
                                    calendar.syncAll(store.data)
                                } else {
                                    alertMessage = CalendarError.noAccess.errorDescription
                                }
                            }
                        } else {
                            store.data.settings.calendarSync = false
                        }
                    }))
                Stepper(value: $store.data.settings.calendarAlarmDaysBefore, in: 0...14) {
                    Text(st.calendarAlarmDaysBefore == 0 ? "Alarma solo el mismo día" : "Alarma \(st.calendarAlarmDaysBefore) día(s) antes y el mismo día")
                }
                Toggle("Incluir fin de pruebas gratis", isOn: $store.data.settings.calendarIncludeTrials)
                if st.calendarSync && calendar.hasEventAccess {
                    Button {
                        calendar.removeAllEvents()
                        calendar.syncAll(store.data)
                        store.showToast("Calendario actualizado")
                    } label: { Label("Volver a sincronizar todo", systemImage: "arrow.clockwise") }
                    Button(role: .destructive) {
                        store.data.settings.calendarSync = false
                        calendar.removeAllEvents()
                    } label: { Label("Quitar todos los eventos de Cuota", systemImage: "calendar.badge.minus") }
                }
            } header: {
                Text("Calendario")
            } footer: {
                Text("Se crea un calendario “Cuota” (puedes ocultarlo o cambiarle el color en la app Calendario). Se agregan los cobros de los próximos 12 meses y se actualizan solos.")
            }

            Section {
                Button {
                    addAllReminders()
                } label: {
                    HStack {
                        Label("Agregar todas a Recordatorios", systemImage: "checklist")
                        if working { Spacer(); ProgressView() }
                    }
                }
                .disabled(working)
            } header: {
                Text("App Recordatorios")
            } footer: {
                Text("Crea un recordatorio repetitivo por cada suscripción activa en tu lista predeterminada. Al completarlo, aparece el del siguiente cobro.")
            }
        }
        .tabBarSpace()
        .navigationTitle("Calendario")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Aviso", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    private func addAllReminders() {
        working = true
        Task {
            defer { working = false }
            guard await calendar.requestReminderAccess() else {
                alertMessage = CalendarError.noAccess.errorDescription
                return
            }
            var count = 0
            for s in store.ledger.active {
                if (try? calendar.addReminder(for: s, settings: store.data.settings)) != nil { count += 1 }
            }
            store.showToast("\(count) recordatorios creados")
        }
    }
}

// MARK: - Datos

struct DataSettingsView: View {
    @EnvironmentObject var store: AppStore

    @State private var exportDoc: ExportDocument? = nil
    @State private var exportType: UTType = .json
    @State private var exportName = ""
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: AppData? = nil
    @State private var confirmErase = false
    @State private var alertMessage: String? = nil

    var body: some View {
        Form {
            Section {
                Button { export(.json) } label: { Label("Exportar respaldo (.json)", systemImage: "square.and.arrow.up") }
                Button { showImporter = true } label: { Label("Restaurar desde un respaldo", systemImage: "square.and.arrow.down") }
            } header: {
                Text("Respaldo")
            } footer: {
                Text("Guárdalo en iCloud Drive o envíalo a tu correo. Incluye suscripciones, pagos, personas y ajustes.")
            }

            Section {
                Button { export(.commaSeparatedText, payments: false) } label: { Label("Suscripciones (.csv)", systemImage: "tablecells") }
                Button { export(.commaSeparatedText, payments: true) } label: { Label("Historial de pagos (.csv)", systemImage: "list.bullet.rectangle") }
            } header: {
                Text("Exportar para Excel")
            } footer: {
                Text("Los archivos CSV se abren directo en Excel o Numbers, con acentos correctos.")
            }

            Section {
                let backups = Backup.autoBackups()
                if backups.isEmpty {
                    Text("Todavía no hay respaldos automáticos.").foregroundStyle(.secondary)
                } else {
                    ForEach(backups, id: \.self) { url in
                        Button {
                            if let raw = try? Data(contentsOf: url), let d = try? Backup.importJSON(raw) {
                                pendingImport = d
                            } else {
                                alertMessage = "No se pudo leer ese respaldo."
                            }
                        } label: {
                            Label(url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "cuota-", with: "Respaldo del "),
                                  systemImage: "clock.arrow.circlepath")
                        }
                    }
                }
            } header: {
                Text("Respaldos automáticos")
            } footer: {
                Text("Cuota guarda una copia al día (las últimas 10) en Archivos › En mi iPhone › Cuota › Respaldos.")
            }

            Section {
                Button { store.loadSamples() } label: { Label("Agregar datos de ejemplo", systemImage: "wand.and.stars") }
                Button(role: .destructive) { confirmErase = true } label: { Label("Borrar todas las suscripciones", systemImage: "trash") }
            }
        }
        .tabBarSpace()
        .navigationTitle("Datos")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: exportType, defaultFilename: exportName) { result in
            if case .success = result { store.showToast("Archivo guardado") }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let raw = try Data(contentsOf: url)
                    pendingImport = try Backup.importJSON(raw)
                } catch {
                    alertMessage = "Ese archivo no es un respaldo válido de Cuota."
                }
            case .failure:
                alertMessage = "No se pudo abrir el archivo."
            }
        }
        .confirmationDialog("¿Reemplazar tus datos?", isPresented: Binding(
            get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
            Button("Reemplazar con el respaldo (\(pendingImport?.subscriptions.count ?? 0) suscripciones)", role: .destructive) {
                if let d = pendingImport {
                    Backup.autoBackupIfNeeded(store.data)
                    store.replaceAll(with: d)
                    store.showToast("Respaldo restaurado")
                }
                pendingImport = nil
            }
            Button("Agregar sin borrar lo actual") {
                if let d = pendingImport {
                    let existing = Set(store.data.subscriptions.map(\.id))
                    store.addMany(d.subscriptions.filter { !existing.contains($0.id) })
                    let known = Set(store.data.savings.entries.map(\.id))
                    store.data.savings.entries += d.savings.entries.filter { !known.contains($0.id) }
                    let goals = Set(store.data.savings.goals.map(\.id))
                    store.data.savings.goals += d.savings.goals.filter { !goals.contains($0.id) }
                    store.showToast("Suscripciones y ahorro agregados")
                }
                pendingImport = nil
            }
            Button("Cancelar", role: .cancel) { pendingImport = nil }
        }
        .confirmationDialog("¿Borrar todo?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Borrar todas las suscripciones", role: .destructive) {
                Backup.autoBackupIfNeeded(store.data)
                store.eraseAll()
            }
        } message: {
            Text("Antes se guarda un respaldo automático por si te arrepientes.")
        }
        .alert("Aviso", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    private func export(_ type: UTType, payments: Bool = false) {
        exportType = type
        if type == .json {
            exportDoc = ExportDocument(data: Backup.exportJSON(store.data))
            exportName = "Cuota-respaldo-\(Backup.fileStamp)"
        } else if payments {
            exportDoc = ExportDocument(data: Backup.paymentsCSV(store.data))
            exportName = "Cuota-pagos-\(Backup.fileStamp)"
        } else {
            exportDoc = ExportDocument(data: Backup.subscriptionsCSV(store.data))
            exportName = "Cuota-suscripciones-\(Backup.fileStamp)"
        }
        showExporter = true
    }
}

// MARK: - Actualizaciones

struct UpdatesSection: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            LabeledContent("Versión instalada", value: "\(UpdateChecker.currentVersion) (\(UpdateChecker.currentBuild))")
            if let update = store.availableUpdate {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Disponible: \(update.version)", systemImage: "arrow.down.app.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    if !update.notes.isEmpty {
                        Text(update.notes).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                    }
                }
            }
            Button {
                Task { await store.checkForUpdates(force: true) }
            } label: {
                HStack {
                    Label("Buscar actualización", systemImage: "arrow.triangle.2.circlepath")
                    if store.isCheckingUpdate { Spacer(); ProgressView() }
                }
            }
            .disabled(store.isCheckingUpdate)
            Toggle("Revisar automáticamente", isOn: $store.data.settings.autoCheckUpdates)
            if let source = UpdateChecker.sourceURL {
                if let url = UpdateChecker.sideStoreURL(source) {
                    Button { openURL(url) } label: { Label("Agregar a SideStore", systemImage: "plus.app") }
                }
                if let url = UpdateChecker.altStoreURL(source) {
                    Button { openURL(url) } label: { Label("Agregar a AltStore", systemImage: "plus.app") }
                }
                Button {
                    UIPasteboard.general.string = source.absoluteString
                    store.showToast("Enlace de la fuente copiado")
                } label: { Label("Copiar enlace de la fuente", systemImage: "doc.on.doc") }
            }
        } header: {
            Text("Actualizaciones")
        } footer: {
            if UpdateChecker.repo == nil {
                Text("Esta compilación no trae el repositorio. Compílala con el workflow de GitHub para activar las actualizaciones.")
            } else {
                Text("Cada vez que subes cambios a GitHub se publica una versión nueva. Agrega la fuente una vez en SideStore o AltStore y desde ahí se actualiza con un toque, sin perder tus datos.")
            }
        }
    }
}
