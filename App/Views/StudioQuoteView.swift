import SwiftUI
import PhotosUI

/// Cotizador paso a paso: cliente, encargo, fecha y resumen, con el precio siempre a la vista.
struct StudioQuoteView: View {
    let editing: StudioJob?
    /// Se llama al saltar al calendario, para cerrar la ficha que quede detrás.
    var onCalendar: () -> Void = {}

    @EnvironmentObject var store: AppStore
    @EnvironmentObject var calendar: CalendarManager
    @Environment(\.dismiss) private var dismiss

    @State private var job: StudioJob
    @State private var step = 1
    @State private var hasKind: Bool
    @State private var hasDate: Bool
    @State private var time: Date
    @State private var month: Date
    @State private var picked: [PhotosPickerItem] = []
    @State private var added: [String] = []
    @State private var saved = false
    @State private var customFrame: Bool
    @State private var showStock = false

    private static let places = ["Antebrazo", "Muñeca", "Hombro", "Pierna", "Espalda"]

    init(editing: StudioJob?, onCalendar: @escaping () -> Void = {}) {
        self.editing = editing
        self.onCalendar = onCalendar
        let cal = Billing.cal
        var draft = editing ?? StudioJob()
        if editing == nil { draft.date = cal.startOfDay(for: Date()) }
        _job = State(initialValue: draft)
        _hasKind = State(initialValue: editing != nil)
        _hasDate = State(initialValue: editing != nil)
        _customFrame = State(initialValue: draft.frameID == nil && !draft.frameSize.isEmpty)
        let five = cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
        _time = State(initialValue: editing?.date ?? five)
        _month = State(initialValue: CalendarTabView.startOfMonth(editing?.date ?? Date()))
    }

    private var st: AppSettings { store.data.settings }
    private func money(_ v: Double) -> String { Fmt.money(v, st.homeCurrency, cents: false) }

    /// El encargo con la fecha y hora elegidas.
    private var draft: StudioJob {
        var j = job
        let cal = Billing.cal
        let parts = cal.dateComponents([.hour, .minute], from: time)
        j.date = cal.date(bySettingHour: parts.hour ?? 17, minute: parts.minute ?? 0, second: 0, of: job.date) ?? job.date
        if j.kind == .tattoo {
            j.frameID = nil
            j.frameSize = ""
        }
        return j
    }

    /// ¿Cambió algo que afecte el precio respecto al encargo guardado?
    private func priceChanged(_ j: StudioJob) -> Bool {
        guard let old = editing else { return true }
        return old.kind != j.kind || old.faces != j.faces || old.color != j.color || old.addSomething != j.addSomething
            || old.removeSomething != j.removeSomething || old.improve != j.improve || old.size != j.size
            || old.frameID != j.frameID || old.frameSize != j.frameSize
            || old.hours != j.hours || !Billing.cal.isDate(old.date, inSameDayAs: j.date)
    }

    private var quote: (lines: [QuoteLine], total: Double) {
        let j = draft
        if let old = editing, !priceChanged(j) { return (old.lines, old.total) }
        return j.quote(prices: store.data.studio.prices, today: editing?.created ?? Date(),
                       calendar: Billing.cal, withDate: hasDate,
                       framePrice: store.data.studio.frames.first { $0.id == j.frameID }?.price ?? 0)
    }

    private var titles: [String] {
        ["Cliente", "El encargo", job.kind == .drawing ? "Fecha de entrega" : "Color, horas y fecha", "Resumen"]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 6) {
                        ForEach(1...4, id: \.self) { n in
                            Capsule().fill(n <= step ? Color.accentColor : Color.secondary.opacity(0.25)).frame(height: 6)
                        }
                    }
                    Text("\(step). \(titles[step - 1])").font(.title3.weight(.bold))
                    switch step {
                    case 1: clientStep
                    case 2: orderStep
                    case 3: dateStep
                    default: summaryStep
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(ThemeBackground(theme: st.background))
            .navigationTitle(editing == nil ? "Cotizar" : "Editar encargo")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { cancel() } }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .onChange(of: picked) { addPhotos() }
        }
        .interactiveDismissDisabled(!saved && (!job.client.isEmpty || !added.isEmpty))
    }

    // MARK: - Piezas

    private func label(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
    }

    private func chip(_ text: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(on ? Color.accentColor : Color.secondary.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func field(_ placeholder: String, _ text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .padding(14)
            .panel(st.surface, radius: 14)
    }

    // MARK: - Pasos

    private var clientStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Nombre del cliente")
            field("Ej. Laura", $job.client)
            label("Contacto preferido")
            HStack(spacing: 8) {
                ForEach(ContactChannel.allCases) { c in
                    chip(c.label, job.channel == c) { job.channel = c }
                }
            }
            label("Número o usuario")
            field(job.channel == .whatsapp ? "Ej. 877 000 0000" : "Ej. usuario", $job.handle)
                .keyboardType(job.channel == .whatsapp ? .phonePad : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private var orderStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("¿Qué va a encargar?")
            HStack(spacing: 8) {
                ForEach(StudioKind.allCases, id: \.self) { k in
                    chip(k.label, hasKind && job.kind == k) { job.kind = k; hasKind = true }
                }
            }
            if hasKind {
                label("Nombre del diseño (opcional)")
                field(job.kind == .tattoo ? "Ej. Rosa y reloj" : "Ej. Retrato familiar", $job.name)
                photoStrip
                if job.kind == .drawing { drawingFields } else { tattooFields }
            }
        }
    }

    private var photoStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(job.photos, id: \.self) { name in
                    StudioThumb(name: name, height: 96)
                        .frame(width: 96)
                        .overlay(alignment: .topTrailing) {
                            Button { removePhoto(name) } label: {
                                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.white, .black.opacity(0.6))
                            }
                            .accessibilityLabel("Quitar foto")
                        }
                }
                PhotosPicker(selection: $picked, matching: .images) {
                    VStack(spacing: 4) {
                        Image(systemName: "photo.badge.plus")
                        Text(job.photos.isEmpty ? "Agregar fotos de referencia" : "Más fotos")
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: job.photos.isEmpty ? 220 : 96, height: 96)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [6])))
                }
            }
        }
    }

    private var drawingFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Cantidad de rostros")
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { n in
                    chip("\(n)", job.faces == n) { job.faces = n }
                }
            }
            Stepper("Más rostros: \(job.faces)", value: $job.faces, in: 1...30)
                .font(.subheadline)
            label("Color")
            colorChips
            label("Cambios a la foto")
            HStack(spacing: 8) {
                chip("Agregar algo", job.addSomething) { job.addSomething.toggle() }
                chip("Quitar algo", job.removeSomething) { job.removeSomething.toggle() }
                chip("Mejorar imagen", job.improve) { job.improve.toggle() }
            }
            frameFields
        }
    }

    private var frameFields: some View {
        let studio = store.data.studio
        return VStack(alignment: .leading, spacing: 10) {
            label("Cuadro (medidas)")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                chip("Sin cuadro", !customFrame && job.frameSize.isEmpty) { pickFrame(nil) }
                ForEach(studio.frames) { frame in
                    let left = studio.available(frame, excluding: job.id)
                    let on = job.frameID == frame.id
                    chip("\(frame.label) · \(left == 0 ? "agotado" : "\(left) disp.")", on) { pickFrame(frame) }
                        .disabled(left == 0 && !on)
                        .opacity(left == 0 && !on ? 0.45 : 1)
                }
                chip("Otra medida", customFrame) {
                    customFrame = true
                    job.frameID = nil
                    job.frameSize = ""
                }
            }
            if customFrame {
                field("Ej. 50 × 70 cm", $job.frameSize)
                Text("Esta medida no está en tu stock.").font(.footnote).foregroundStyle(.secondary)
            }
            Button { showStock = true } label: {
                Label(studio.frames.isEmpty ? "Llenar mi stock de cuadros" : "Administrar stock", systemImage: "photo.artframe")
                    .font(.footnote.weight(.semibold))
            }
        }
        .sheet(isPresented: $showStock) { StudioStockView().environmentObject(store) }
    }

    private func pickFrame(_ frame: StudioFrame?) {
        customFrame = false
        job.frameID = frame?.id
        job.frameSize = frame?.label ?? ""
    }

    private var colorChips: some View {
        HStack(spacing: 8) {
            chip("A color", job.color) { job.color = true }
            chip("Blanco y negro", !job.color) { job.color = false }
        }
    }

    private var tattooFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            label("Tamaño")
            HStack(spacing: 8) {
                ForEach(TattooSize.allCases, id: \.self) { s in
                    chip(s.label, job.size == s) { job.size = s }
                }
            }
            label("Lugar del cuerpo")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Self.places, id: \.self) { p in
                    chip(p, job.bodyPlace == p) { job.bodyPlace = p }
                }
            }
            field("Otro lugar", $job.bodyPlace)
        }
    }

    private var busy: [StudioJob] {
        store.data.studio.jobs.filter { !$0.delivered && $0.id != job.id }
    }

    private var dateStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            if job.kind == .tattoo {
                label("Color")
                colorChips
                label("Horas aproximadas")
                HStack(spacing: 6) {
                    ForEach([1, 2, 3, 4, 5, 6, 8], id: \.self) { h in
                        chip("\(h) h", job.hours == h) { job.hours = h }
                    }
                }
            }
            monthPicker
            Text(dateHint).font(.footnote).foregroundStyle(.secondary)
            if hasDate {
                DatePicker(job.kind == .tattoo ? "Hora de la cita" : "Hora de entrega",
                           selection: $time, displayedComponents: .hourAndMinute)
                    .padding(14)
                    .panel(st.surface, radius: 14)
            }
            agenda
        }
    }

    private var dateHint: String {
        if !hasDate { return "Toca un día para elegir la fecha. Punto de tu color: tatuaje; azul: dibujo." }
        let days = Billing.daysUntil(job.date)
        let rush = StudioJob.rushPercent(daysLeft: days, store.data.studio.prices)
        if job.kind == .drawing && rush > 0 {
            return "\(Fmt.shortDate(job.date)): hay poco tiempo, se suma \(Int(rush))%."
        }
        return "Fecha elegida: \(Fmt.shortDate(job.date))."
    }

    private var monthPicker: some View {
        let cal = Billing.cal
        let leading = (cal.component(.weekday, from: month) - 1 + 7) % 7
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let cells: [Date?] = Array(repeating: nil, count: leading)
            + (0..<count).map { cal.date(byAdding: .day, value: $0, to: month) }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        let today = cal.startOfDay(for: Date())
        return VStack(spacing: 8) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 36) }
                    .accessibilityLabel("Mes anterior")
                Spacer()
                Text(Fmt.monthTitle(month)).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 36) }
                    .accessibilityLabel("Mes siguiente")
            }
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(["D", "L", "M", "M", "J", "V", "S"].enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayButton(day, past: day < today)
                    } else {
                        Color.clear.frame(height: 42)
                    }
                }
            }
        }
        .padding(10)
        .panel(st.surface)
    }

    private func dayButton(_ day: Date, past: Bool) -> some View {
        let cal = Billing.cal
        let on = hasDate && cal.isDate(day, inSameDayAs: job.date)
        let jobs = busy.filter { cal.isDate($0.date, inSameDayAs: day) }
        return Button {
            job.date = day
            hasDate = true
        } label: {
            VStack(spacing: 2) {
                Text("\(cal.component(.day, from: day))").font(.subheadline)
                HStack(spacing: 2) {
                    ForEach(jobs.prefix(3)) { j in
                        Circle().fill(on ? Color.white : StudioStyle.color(j.kind)).frame(width: 6, height: 6)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(on ? Color.accentColor : (cal.isDateInToday(day) ? Color.secondary.opacity(0.2) : Color.clear),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(on ? Color.white : (past ? Color.secondary.opacity(0.5) : Color.primary))
        }
        .buttonStyle(.plain)
        .disabled(past && !on)
    }

    private func shift(_ n: Int) {
        month = Billing.cal.date(byAdding: .month, value: n, to: month) ?? month
    }

    private var agenda: some View {
        let cal = Billing.cal
        let list = busy.filter { !hasDate || cal.isDate($0.date, inSameDayAs: job.date) }.sorted { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: 8) {
            Text(!hasDate ? "Pedidos activos" : (list.isEmpty ? "Ese día está libre" : "Ya tienes ese día"))
                .font(.headline)
            ForEach(list) { j in
                HStack(spacing: 10) {
                    Circle().fill(StudioStyle.color(j.kind)).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(j.kind == .tattoo ? "Tatuaje" : "Entrega") · \(j.title)").font(.footnote.weight(.semibold))
                        Text("\(Fmt.shortDate(j.date)) · \(StudioStyle.time(j.date)) · \(j.clientName)")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .panel(st.surface, radius: 14)
            }
        }
    }

    private var summaryStep: some View {
        let q = quote
        return VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 8) {
                line(draft.clientName, job.handle.isEmpty ? job.channel.label : "\(job.channel.label) · \(job.handle)")
                line("Fecha", "\(Fmt.shortDate(draft.date)) · \(StudioStyle.time(draft.date))")
                ForEach(Array(q.lines.enumerated()), id: \.offset) { _, l in
                    line(l.label, l.amount.map { (l.extra ? "+" : "") + money($0) } ?? "")
                }
                if !job.photos.isEmpty { line("Fotos de referencia", "\(job.photos.count)") }
            }
            .padding(14)
            .panel(st.surface)

            Button { save(); dismiss() } label: {
                Text("Guardar encargo").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button { saveToCalendar() } label: {
                Text("Guardar y pasar a calendario").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            ShareLink(item: quoteText) {
                Label("Enviar cotización", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private func line(_ a: String, _ b: String) -> some View {
        HStack(alignment: .top) {
            Text(a).foregroundStyle(.secondary)
            Spacer()
            Text(b).fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private var quoteText: String {
        let j = draft
        let q = quote
        var text = "Hola \(j.clientName), esta es tu cotización:\n"
        for l in q.lines {
            text += "• \(l.label)"
            if let a = l.amount { text += ": \(money(a))" }
            text += "\n"
        }
        text += "Fecha: \(Fmt.longDate(j.date)) · \(StudioStyle.time(j.date))\n"
        return text + "Total: \(money(q.total))"
    }

    // MARK: - Barra inferior

    private var canAdvance: Bool {
        switch step {
        case 2: return hasKind
        case 3: return hasDate
        default: return true
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Precio estimado").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(hasKind ? money(quote.total) : "—").font(.title.weight(.heavy)).monospacedDigit()
            }
            if step < 4 || !saved {
                HStack(spacing: 10) {
                    if step > 1 {
                        Button { step -= 1 } label: { Text("Atrás").frame(maxWidth: .infinity) }
                            .buttonStyle(.bordered)
                    }
                    if step < 4 {
                        Button { hideKeyboard(); step += 1 } label: {
                            Text(step == 3 && !hasDate ? "Elige una fecha" : "Siguiente").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canAdvance)
                    }
                }
                .controlSize(.large)
            }
        }
        .padding(16)
        .background(.bar)
    }

    // MARK: - Guardar

    private func save() {
        var j = draft
        let q = quote
        j.lines = q.lines
        j.total = q.total
        // Si mientras se editaba cambió el pago o la entrega, se conserva lo guardado.
        if let current = store.job(j.id) {
            j.payments = current.payments
            j.delivered = current.delivered
            j.deliveredDate = current.deliveredDate
            j.notes = current.notes
        }
        store.saveJob(j)
        if let old = editing { StudioPhotos.delete(old.photos.filter { !j.photos.contains($0) }) }
        saved = true
        store.showToast("Encargo guardado")
    }

    private func saveToCalendar() {
        let day = draft.date
        save()
        Task {
            if await calendar.requestEventAccess() {
                store.data.settings.calendarSync = true
                calendar.syncAll(store.data)
                store.showToast("Agregado al calendario “Cuota”")
            } else {
                store.showToast("Sin permiso de Calendario")
            }
            store.calendarFocus = day
            store.requestedTab = AppTab.calendar.rawValue
            dismiss()
            onCalendar()
        }
    }

    private func cancel() {
        if !saved { StudioPhotos.delete(added) }
        dismiss()
    }

    private func addPhotos() {
        let items = picked
        guard !items.isEmpty else { return }
        picked = []
        Task {
            for item in items {
                if let raw = try? await item.loadTransferable(type: Data.self), let name = StudioPhotos.save(raw) {
                    job.photos.append(name)
                    added.append(name)
                }
            }
        }
    }

    private func removePhoto(_ name: String) {
        job.photos.removeAll { $0 == name }
        if added.contains(name) { StudioPhotos.delete([name]) }
    }
}
