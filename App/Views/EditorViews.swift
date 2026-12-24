import SwiftUI
import PhotosUI

// MARK: - Catálogo

struct CatalogPickerView: View {
    @EnvironmentObject var store: AppStore
    let onFinish: () -> Void
    @State private var query = ""

    private var existingIDs: Set<String> {
        Set(store.data.subscriptions.filter { $0.status != .cancelled }.compactMap(\.catalogID))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink(value: CustomDraftRequest(name: query.trimmingCharacters(in: .whitespaces))) {
                        Label(query.isEmpty ? "Crear una personalizada" : "Crear “\(query)”", systemImage: "plus.app.fill")
                            .font(.body.weight(.semibold))
                    }
                }
                if query.isEmpty {
                    ForEach(Catalog.grouped) { group in
                        Section(group.category.label) {
                            ForEach(group.items) { item in row(item) }
                        }
                    }
                } else {
                    Section("Resultados") {
                        ForEach(Catalog.search(query)) { item in row(item) }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Netflix, Spotify, luz, renta…")
            .navigationTitle("Catálogo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", action: onFinish) }
            }
            .navigationDestination(for: CatalogItem.self) { item in
                EditSubscriptionView(draft: item.makeSubscription(currency: store.data.settings.homeCurrency),
                                     isNew: true, onFinish: onFinish)
            }
            .navigationDestination(for: CustomDraftRequest.self) { req in
                EditSubscriptionView(draft: customDraft(req.name), isNew: true, onFinish: onFinish)
            }
        }
    }

    private func row(_ item: CatalogItem) -> some View {
        NavigationLink(value: item) {
            HStack(spacing: 12) {
                ServiceIconView(sub: item.makeSubscription(currency: "USD"), size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                    Text(item.kind == .bill ? "Recibo · \(item.cycle.label)" : item.cycle.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if existingIDs.contains(item.id) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
        }
    }

    private func customDraft(_ name: String) -> Subscription {
        let st = store.data.settings
        var s = Subscription(name: name, amount: 0, currency: st.homeCurrency, firstChargeDate: Billing.cal.startOfDay(for: Date()))
        s.colorHex = st.accentHex
        if let match = Catalog.match(in: name) {
            s = match.makeSubscription(currency: st.homeCurrency)
            s.name = name
        }
        return s
    }
}

struct CustomDraftRequest: Hashable {
    let name: String
}

// MARK: - Editor

struct EditSubscriptionView: View {
    @EnvironmentObject var store: AppStore
    @State private var s: Subscription
    let isNew: Bool
    let onFinish: () -> Void

    @State private var preset: CyclePreset
    @State private var amountText: String
    @State private var hasEndDate: Bool
    @State private var useCustomReminders: Bool
    @State private var showIconPicker = false
    @State private var showCurrencyPicker = false
    /// nil = automático: se registra si gastas menos.
    @State private var recordChoice: Bool? = nil
    @State private var changeDate = Date()
    @State private var changeNote = ""
    private let original: Subscription

    init(draft: Subscription, isNew: Bool, onFinish: @escaping () -> Void) {
        original = draft
        _s = State(initialValue: draft)
        self.isNew = isNew
        self.onFinish = onFinish
        _preset = State(initialValue: CyclePreset.from(unit: draft.cycleUnit, count: draft.cycleCount))
        _amountText = State(initialValue: draft.amount == 0 ? "" : EditSubscriptionView.format(draft.amount))
        _hasEndDate = State(initialValue: draft.endDate != nil)
        _useCustomReminders = State(initialValue: draft.customReminderDays != nil)
    }

    static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v)
    }

    static func parse(_ text: String) -> Double {
        let cleaned = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "$", with: "")
        if let v = ScreenshotImporter.parseNumber(cleaned) { return max(0, v) }
        return 0
    }

    private var amount: Double { EditSubscriptionView.parse(amountText) }

    var body: some View {
        Form {
            headerSection
            priceSection
            cycleSection
            if monthlyDifference != 0 { changeSection }
            if s.kind != .oneTime { trialSection }
            categorySection
            remindersSection
            if s.kind != .oneTime { sharingSection }
            moreSection
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(isNew ? "Nueva" : "Editar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", action: onFinish) }
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar", action: save)
                    .font(.body.weight(.semibold))
                    .disabled(s.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { hideKeyboard() }
                    .font(.body.weight(.semibold))
            }
        }
        .sheet(isPresented: $showIconPicker) { IconPickerView(sub: $s) }
        .sheet(isPresented: $showCurrencyPicker) { CurrencyPickerView(selection: $s.currency) }
        .onChange(of: preset) {
            if let uc = preset.unitAndCount {
                s.cycleUnit = uc.0
                s.cycleCount = uc.1
            }
        }
    }

    // MARK: Secciones

    private var headerSection: some View {
        Section {
            HStack(spacing: 14) {
                Button { showIconPicker = true } label: {
                    ServiceIconView(sub: s, size: 62)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                                .offset(x: 6, y: 6)
                        }
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Nombre", text: $s.name)
                        .font(.title3.weight(.semibold))
                        .textInputAutocapitalization(.words)
                    Picker("Tipo", selection: $s.kind) {
                        ForEach(SubKind.allCases) { k in Text(k.label).tag(k) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var priceSection: some View {
        Section {
            HStack {
                TextField("0.00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                Button {
                    showCurrencyPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Text(Currencies.flagFor(currency: s.currency))
                        Text(s.currency).font(.body.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            let home = store.data.settings.homeCurrency
            if s.currency != home && amount > 0 {
                if store.data.rates.convert(1, from: s.currency, to: home) != nil {
                    Text("≈ \(Fmt.money(store.ledger.toHome(amount, s.currency), home)) al tipo de cambio de hoy")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sin tipo de cambio para \(s.currency) todavía.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Toggle("El monto cambia cada vez", isOn: $s.isVariable)
        } header: {
            Text("Precio")
        } footer: {
            Text(s.isVariable
                 ? "Úsalo para luz, agua o gas: al marcarlo como pagado se te pedirá el monto real y el promedio se usa para tus totales. Puede ser 0."
                 : "Puede ser 0 si es un plan gratuito que quieres seguir.")
        }
    }

    private var cycleSection: some View {
        Section("Cobro") {
            if s.kind != .oneTime {
                Picker("Frecuencia", selection: $preset) {
                    ForEach(CyclePreset.allCases) { p in Text(p.label).tag(p) }
                }
                if preset == .custom {
                    Stepper(value: $s.cycleCount, in: 1...365) {
                        Text("Cada \(s.cycleCount) \(s.cycleUnit.label(s.cycleCount))")
                    }
                    Picker("Unidad", selection: $s.cycleUnit) {
                        ForEach(CycleUnit.allCases) { u in Text(u.label(2).capitalizedFirst).tag(u) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            DatePicker(s.kind == .oneTime ? "Fecha del pago" : "Fecha de cobro",
                       selection: $s.firstChargeDate, displayedComponents: .date)
            if s.kind != .oneTime {
                if let next = Billing.nextCharge(s) {
                    LabeledContent("Próximo cobro", value: "\(Fmt.relativeDay(next)) · \(Fmt.shortDate(next))")
                        .foregroundStyle(.secondary)
                }
                Toggle("Tiene fecha de fin", isOn: $hasEndDate.animation())
                if hasEndDate {
                    DatePicker("Termina", selection: Binding(
                        get: { s.endDate ?? Billing.cal.date(byAdding: .year, value: 1, to: Date()) ?? Date() },
                        set: { s.endDate = $0 }), displayedComponents: .date)
                }
            }
            Toggle(s.kind == .oneTime ? "Ya está pagado / se cobra solo" : "Se cobra automáticamente", isOn: $s.autoPay)
        }
    }

    /// Lo que cambia tu gasto al mes (positivo = ahorras). 0 si no aplica.
    private var monthlyDifference: Double {
        guard !isNew, s.kind != .oneTime, original.kind != .oneTime, s.currency == original.currency else { return 0 }
        // Un recibo variable solo cuenta si tocaste el monto o la frecuencia.
        if amount == original.amount && s.cycleUnit == original.cycleUnit && s.cycleCount == original.cycleCount { return 0 }
        let diff = ChangeSavings.monthlyAmount(original) - newAmount * Billing.monthlyFactor(s)
        return abs(diff) < 0.01 ? 0 : diff
    }

    /// En un recibo variable, si solo cambiaste la frecuencia se sigue usando tu promedio.
    private var newAmount: Double {
        s.isVariable && amount == original.amount ? Billing.typicalAmount(original) : amount
    }

    /// Si ya había cambios registrados, una subida también se anota para no inflar el ahorro.
    private var recordsChange: Bool { recordChoice ?? (monthlyDifference > 0 || !original.changes.isEmpty) }

    private var changeSection: some View {
        let diff = monthlyDifference
        let value = Fmt.money(abs(diff), s.currency)
        let year = Fmt.money(abs(diff) * 12, s.currency)
        return Section {
            Label(diff > 0 ? "Ahorras \(value) al mes (\(year) al año)" : "Gastas \(value) más al mes (\(year) al año)",
                  systemImage: diff > 0 ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                .foregroundStyle(diff > 0 ? Color.green : Color.orange)
            Toggle("Registrar este cambio", isOn: Binding(get: { recordsChange }, set: { recordChoice = $0 }))
            if recordsChange {
                DatePicker("Desde", selection: $changeDate, in: ...Date(), displayedComponents: .date)
                TextField("Motivo (ej. lleno el tanque cada 2 semanas)", text: $changeNote)
            }
        } header: {
            Text("Ahorro por este cambio")
        } footer: {
            Text("Lo verás en la pestaña Ahorro. Apágalo si solo estás corrigiendo un dato mal escrito.")
        }
    }

    private var trialSection: some View {
        Section {
            Toggle("Prueba gratis", isOn: Binding(
                get: { s.isTrial },
                set: { on in
                    s.isTrial = on
                    if on {
                        let end = s.trialEndDate ?? Billing.cal.date(byAdding: .day, value: 7, to: Billing.cal.startOfDay(for: Date())) ?? Date()
                        s.trialEndDate = end
                        s.firstChargeDate = end
                    }
                }).animation())
            if s.isTrial {
                DatePicker("Termina la prueba", selection: Binding(
                    get: { s.trialEndDate ?? Date() },
                    set: { s.trialEndDate = $0; s.firstChargeDate = $0 }), displayedComponents: .date)
            }
        } header: {
            Text("Prueba")
        } footer: {
            if s.isTrial {
                Text("El primer cobro será al terminar la prueba. Te avisaremos antes para que decidas si la cancelas.")
            }
        }
    }

    private var categorySection: some View {
        Section("Categoría y pago") {
            Picker("Categoría", selection: $s.category) {
                ForEach(SubCategory.allCases) { c in Label(c.label, systemImage: c.symbol).tag(c) }
            }
            Picker("Método de pago", selection: $s.paymentMethod) {
                ForEach(PaymentMethodKind.allCases) { m in Label(m.label, systemImage: m.symbol).tag(m) }
            }
            TextField("Detalle (ej. Visa •••• 1234)", text: $s.paymentLabel)
        }
    }

    private static let reminderChoices = [30, 14, 7, 5, 3, 2, 1]

    private var remindersSection: some View {
        Section {
            Toggle("Recordatorios", isOn: $s.remindersEnabled)
            if s.remindersEnabled {
                Toggle("Días distintos a los generales", isOn: Binding(
                    get: { useCustomReminders },
                    set: { on in
                        useCustomReminders = on
                        s.customReminderDays = on ? (s.customReminderDays ?? store.data.settings.reminderDays) : nil
                    }).animation())
                if useCustomReminders {
                    DayChips(choices: EditSubscriptionView.reminderChoices, selection: Binding(
                        get: { s.customReminderDays ?? [] },
                        set: { s.customReminderDays = $0 }))
                }
            }
        } header: {
            Text("Avisos")
        } footer: {
            let days = (useCustomReminders ? s.customReminderDays : nil) ?? store.data.settings.reminderDays
            Text("Te avisaremos \(days.sorted(by: >).map { String($0) }.joined(separator: ", ")) día(s) antes, a las \(String(format: "%02d:%02d", store.data.settings.reminderHour, store.data.settings.reminderMinute)).")
        }
    }

    private var sharingSection: some View {
        Section {
            Toggle("La comparto con otras personas", isOn: $s.isShared.animation())
            if s.isShared {
                ForEach($s.members) { $m in
                    HStack {
                        TextField("Nombre", text: $m.name)
                        TextField("0", value: $m.share, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text(s.currency).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { s.members.remove(atOffsets: $0) }
                Button {
                    s.members.append(Member(name: "", share: 0))
                } label: { Label("Agregar persona", systemImage: "person.badge.plus") }
                if !s.members.isEmpty {
                    Button {
                        let part = amount / Double(s.members.count + 1)
                        for i in s.members.indices { s.members[i].share = (part * 100).rounded() / 100 }
                    } label: { Label("Dividir en partes iguales (contándote)", systemImage: "equal.circle") }
                    LabeledContent("Tu parte", value: Fmt.money(max(0, amount - s.members.reduce(0) { $0 + $1.share }), s.currency))
                }
            }
        } header: {
            Text("Compartir")
        } footer: {
            if s.isShared {
                Text("Indica cuánto te paga cada persona por cobro. En Compartidos (botón de las personas, en Gastos) marcas quién ya pagó.")
            }
        }
    }

    private var moreSection: some View {
        Section("Más") {
            TextField("Sitio para administrar o cancelar", text: $s.url)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("Notas", text: $s.notes, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    private func save() {
        var result = s
        result.name = result.name.trimmingCharacters(in: .whitespaces)
        result.amount = amount
        if !hasEndDate { result.endDate = nil }
        if !result.isTrial { result.trialEndDate = nil }
        if !useCustomReminders { result.customReminderDays = nil }
        result.firstChargeDate = Billing.cal.startOfDay(for: result.firstChargeDate)
        result.members = result.members.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty || $0.share > 0 }
        if result.members.isEmpty { result.isShared = false }
        if monthlyDifference != 0 && recordsChange {
            result.amount = newAmount
            if result.isVariable { result.averageSince = Billing.cal.startOfDay(for: changeDate) }
            result.changes.append(ExpenseChange(
                date: Billing.cal.startOfDay(for: changeDate),
                oldMonthly: ChangeSavings.monthlyAmount(original),
                newMonthly: result.amount * Billing.monthlyFactor(result),
                oldText: "\(Fmt.money(Billing.typicalAmount(original), original.currency)) \(original.cycleDescription.lowercased())",
                newText: "\(Fmt.money(result.amount, result.currency)) \(result.cycleDescription.lowercased())",
                note: changeNote.trimmingCharacters(in: .whitespaces),
                currency: result.currency))
        }
        store.upsert(result)
        store.showToast(isNew ? "\(result.name) agregada" : "Cambios guardados")
        onFinish()
    }
}

/// Selector de días (chips) para los avisos.
struct DayChips: View {
    let choices: [Int]
    @Binding var selection: [Int]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(choices, id: \.self) { d in
                let on = selection.contains(d)
                Button {
                    if on { selection.removeAll { $0 == d } } else { selection.append(d) }
                } label: {
                    Text("\(d)d")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Ícono personalizado

struct IconPickerView: View {
    @Binding var sub: Subscription
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .monogram
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var emojiText = ""

    enum Mode: String, CaseIterable, Identifiable {
        case monogram = "Iniciales", symbol = "Símbolo", emoji = "Emoji", photo = "Imagen"
        var id: String { rawValue }
    }

    static let symbols: [String] = [
        "play.tv.fill", "tv.fill", "film.fill", "music.note", "headphones", "mic.fill", "gamecontroller.fill", "sparkles",
        "brain.head.profile", "icloud.fill", "externaldrive.fill", "lock.fill", "key.fill", "shield.fill", "newspaper.fill", "book.fill",
        "graduationcap.fill", "dumbbell.fill", "figure.run", "heart.fill", "cross.case.fill", "pills.fill", "house.fill", "building.2.fill",
        "bolt.fill", "drop.fill", "flame.fill", "wifi", "antenna.radiowaves.left.and.right", "phone.fill", "car.fill", "fuelpump.fill",
        "bus.fill", "airplane", "fork.knife", "cup.and.saucer.fill", "cart.fill", "bag.fill", "gift.fill", "pawprint.fill",
        "leaf.fill", "camera.fill", "paintbrush.fill", "paintpalette.fill", "hammer.fill", "wrench.and.screwdriver.fill", "creditcard.fill", "banknote.fill",
        "building.columns.fill", "chart.line.uptrend.xyaxis", "briefcase.fill", "person.2.fill", "star.fill", "crown.fill", "globe.americas.fill", "envelope.fill",
        "cloud.sun.fill", "tshirt.fill", "scissors", "stethoscope", "baby.carriage.fill", "tram.fill", "bicycle", "app.fill"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ServiceIconView(sub: sub, size: 100)
                        .shadow(color: Color(hex: sub.colorHex).opacity(0.4), radius: 14, y: 8)
                        .padding(.top, 10)

                    Picker("Tipo de ícono", selection: $mode) {
                        ForEach(Mode.allCases) { m in Text(m.rawValue).tag(m) }
                    }
                    .pickerStyle(.segmented)

                    modeContent

                    Model3DPicker(sub: $sub)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Color").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                            ForEach(Palette.swatches, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(height: 32)
                                    .overlay(Circle().strokeBorder(Color.primary, lineWidth: sub.colorHex.uppercased() == hex.uppercased() ? 3 : 0))
                                    .onTapGesture { sub.colorHex = hex }
                            }
                        }
                        ColorPicker("Otro color", selection: Binding(
                            get: { Color(hex: sub.colorHex) },
                            set: { sub.colorHex = $0.hexString }), supportsOpacity: false)
                    }
                }
                .padding()
            }
            .navigationTitle("Ícono")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
            .onAppear {
                if sub.iconImageData != nil { mode = .photo }
                else if !sub.iconEmoji.isEmpty { mode = .emoji; emojiText = sub.iconEmoji }
                else if !sub.iconSymbol.isEmpty { mode = .symbol }
                else { mode = .monogram }
            }
            .onChange(of: photoItem) {
                guard let item = photoItem else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        sub.iconImageData = IconPickerView.squareThumbnail(img, side: 384)
                        sub.iconEmoji = ""
                        sub.iconSymbol = ""
                    }
                }
            }
        }
    }

    @ViewBuilder private var modeContent: some View {
        switch mode {
        case .monogram:
            Button("Usar iniciales de “\(sub.name.isEmpty ? "?" : sub.name)”") {
                sub.iconSymbol = ""; sub.iconEmoji = ""; sub.iconImageData = nil
            }
            .buttonStyle(.bordered)
        case .symbol:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(IconPickerView.symbols, id: \.self) { name in
                    Button {
                        sub.iconSymbol = name; sub.iconEmoji = ""; sub.iconImageData = nil
                    } label: {
                        Image(systemName: name)
                            .font(.title3)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(sub.iconSymbol == name ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.1),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        case .emoji:
            TextField("Escribe o pega un emoji", text: $emojiText)
                .font(.largeTitle)
                .multilineTextAlignment(.center)
                .padding()
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .submitLabel(.done)
                .onSubmit { hideKeyboard() }
                .onChange(of: emojiText) {
                    if let last = emojiText.last {
                        let one = String(last)
                        if emojiText != one { emojiText = one }
                        sub.iconEmoji = one
                        sub.iconSymbol = ""
                        sub.iconImageData = nil
                    } else {
                        sub.iconEmoji = ""
                    }
                }
        case .photo:
            VStack(spacing: 10) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Elegir imagen de Fotos", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                if sub.iconImageData != nil {
                    Button("Quitar imagen", role: .destructive) { sub.iconImageData = nil }
                }
                Text("Puedes usar el logo real de tu servicio guardándolo antes en Fotos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    static func squareThumbnail(_ image: UIImage, side: CGFloat) -> Data? {
        let size = image.size
        let scale = side / min(size.width, size.height)
        let drawSize = CGSize(width: size.width * scale, height: size.height * scale)
        let origin = CGPoint(x: (side - drawSize.width) / 2, y: (side - drawSize.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let result = renderer.image { _ in image.draw(in: CGRect(origin: origin, size: drawSize)) }
        return result.jpegData(compressionQuality: 0.85)
    }
}

// MARK: - Moneda

struct CurrencyPickerView: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matchingCodes: [String] {
        let q = Catalog.normalize(query)
        return Currencies.codes.filter {
            Catalog.normalize($0).contains(q) || Catalog.normalize(Currencies.name($0)).contains(q)
        }
    }

    private var matchingCountries: [CountryInfo] {
        let q = Catalog.normalize(query)
        return Currencies.countries.filter { Catalog.normalize($0.name).contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Section("Frecuentes") {
                        ForEach(["MXN", "USD", "EUR", "CAD"], id: \.self) { code in row(code) }
                    }
                    Section("Todas (\(Currencies.codes.count))") {
                        ForEach(Currencies.codes, id: \.self) { code in row(code) }
                    }
                } else {
                    if !matchingCodes.isEmpty {
                        Section("Monedas") {
                            ForEach(matchingCodes, id: \.self) { code in row(code) }
                        }
                    }
                    if !matchingCountries.isEmpty {
                        Section("Por país") {
                            ForEach(matchingCountries) { c in
                                Button {
                                    selection = c.currency
                                    dismiss()
                                } label: {
                                    HStack {
                                        Text(c.flag)
                                        Text(c.name).foregroundStyle(Color.primary)
                                        Spacer()
                                        Text(c.currency).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Moneda o país")
            .navigationTitle("Moneda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
        }
    }

    private func row(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                Text(Currencies.flagFor(currency: code))
                VStack(alignment: .leading) {
                    Text(code).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                    Text(Currencies.name(code)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if code == selection { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
    }
}
