import SwiftUI
import PhotosUI

/// Ficha del cliente y su encargo: contacto, datos, pago, entrega, fotos y detalles.
struct StudioJobView: View {
    let jobID: UUID

    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var totalText = ""
    @State private var paidText = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: PhotoName? = nil
    @State private var editing: StudioJob? = nil
    @State private var confirmDelete = false
    @FocusState private var moneyFocus: Bool

    private var st: AppSettings { store.data.settings }
    private func money(_ v: Double) -> String { Fmt.money(v, st.homeCurrency, cents: false) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let job = store.job(jobID) {
                    VStack(alignment: .leading, spacing: 14) {
                        header(job)
                        contact(job)
                        section("Encargo") { rows(job) }
                        section("Pago") { payment(job) }
                        section("Entrega") { delivery(job) }
                        photos(job)
                        notes(job)
                    }
                    .padding(16)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(ThemeBackground(theme: st.background))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { close() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { commitMoney(); editing = store.job(jobID) } label: { Label("Editar encargo", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Eliminar encargo", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { moneyFocus = false; hideKeyboard() }.font(.body.weight(.semibold))
                }
            }
            .confirmationDialog("¿Eliminar este encargo?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) {
                    store.deleteJob(jobID)
                    dismiss()
                }
            }
            .sheet(item: $editing, onDismiss: loadMoney) { job in
                StudioQuoteView(editing: job, onCalendar: { dismiss() })
                    .environmentObject(store)
                    .environmentObject(CalendarManager.shared)
            }
            .sheet(item: $viewing) { photo in photoViewer(photo.name) }
            .onAppear(perform: loadMoney)
            .onChange(of: moneyFocus) { if !moneyFocus { commitMoney() } }
            .onChange(of: picked) { addPhotos() }
            .onDisappear(perform: commitMoney)
        }
    }

    private func close() {
        commitMoney()
        dismiss()
    }

    // MARK: - Dinero

    private func plain(_ v: Double) -> String { v > 0 ? EditSubscriptionView.format(v) : "" }

    private func number(_ text: String) -> Double? {
        let clean = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { return 0 }
        return Double(clean)
    }

    private func loadMoney() {
        guard let job = store.job(jobID) else { return }
        totalText = plain(job.total)
        paidText = plain(job.received)
    }

    private func commitMoney() {
        guard let job = store.job(jobID) else { return }
        var changed = job
        if totalText != plain(job.total), let v = number(totalText) { changed.total = max(0, v) }
        if paidText != plain(job.received), let v = number(paidText) { changed.setReceived(v, on: Date()) }
        if changed != job { store.saveJob(changed) }
        loadMoney()
    }

    // MARK: - Secciones

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            VStack(alignment: .leading, spacing: 10) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .panel(st.surface)
        }
    }

    private func header(_ job: StudioJob) -> some View {
        HStack(spacing: 14) {
            Text(String(job.clientName.prefix(1)).uppercased())
                .font(.title.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(LinearGradient(colors: [Color(.systemGray2), Color(.systemGray)], startPoint: .top, endPoint: .bottom), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(job.clientName).font(.title.weight(.bold))
                Text("\(job.title) · \(job.kind.label.lowercased())").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func contactURL(_ job: StudioJob) -> URL? {
        let handle = job.handle.trimmingCharacters(in: .whitespaces)
        guard !handle.isEmpty else { return nil }
        let user = handle.replacingOccurrences(of: "@", with: "")
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        switch job.channel {
        case .whatsapp:
            var digits = handle.filter(\.isNumber)
            if digits.count == 10 { digits = "52" + digits }
            return digits.isEmpty ? nil : URL(string: "https://wa.me/\(digits)")
        case .messenger: return URL(string: "https://m.me/\(user)")
        case .instagram: return URL(string: "https://ig.me/m/\(user)")
        }
    }

    private func contact(_ job: StudioJob) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text("Contacto").foregroundStyle(.secondary)
                Spacer()
                Text(job.handle.isEmpty ? "Por agregar" : "\(job.channel.label) · \(job.handle)").fontWeight(.semibold)
            }
            .font(.subheadline)
            if let url = contactURL(job) {
                Button {
                    openURL(url)
                } label: {
                    Text("Escribir por \(job.channel.label)").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding(14)
        .panel(st.surface)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    @ViewBuilder private func rows(_ job: StudioJob) -> some View {
        let when = "\(Fmt.longDate(job.date).capitalizedFirst) · \(StudioStyle.time(job.date))"
        if job.kind == .drawing {
            row("Rostros", "\(job.faces)")
            row("Color", job.color ? "A color" : "Blanco y negro")
            let changes = [(job.addSomething, "Agregar algo"), (job.removeSomething, "Quitar algo"), (job.improve, "Mejorar imagen")]
                .filter { $0.0 }.map { $0.1 }
            row("Cambios a la foto", changes.isEmpty ? "Ninguno" : changes.joined(separator: ", "))
            row("Cuadro", job.frameSize.isEmpty ? "Sin cuadro" : job.frameSize + (job.frameID == nil ? " (fuera de stock)" : ""))
            row("Entrega", when)
        } else {
            row("Cita", when)
            row("Horas aproximadas", "\(job.hours) h")
            row("Tamaño", job.size.label)
            row("Lugar del cuerpo", job.bodyPlace.isEmpty ? "Por definir" : job.bodyPlace)
            row("Color", job.color ? "A color" : "Blanco y negro")
        }
        row("Resta", money(job.remaining))
    }

    private func moneyField(_ label: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text("$").foregroundStyle(.secondary)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.headline)
                .frame(width: 110)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .focused($moneyFocus)
        }
    }

    private func choice(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(on ? Color.accentColor : Color.secondary.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func payment(_ job: StudioJob) -> some View {
        PayBar(job: job, height: 8)
        moneyField("Total del encargo", $totalText)
        moneyField("Anticipo recibido", $paidText)
        HStack(spacing: 8) {
            choice("Sin anticipo", job.received <= 0) {
                moneyFocus = false
                commitMoney()
                store.updateJob(jobID) { $0.payments = [] }
                loadMoney()
            }
            choice("Pagado", job.fullyPaid) {
                moneyFocus = false
                commitMoney()
                store.updateJob(jobID) { $0.setReceived($0.total, on: Date()) }
                loadMoney()
            }
        }
        ForEach(job.payments) { p in
            HStack {
                DatePicker("", selection: Binding(
                    get: { p.date },
                    set: { newDate in
                        store.updateJob(jobID) { j in
                            if let i = j.payments.firstIndex(where: { $0.id == p.id }) { j.payments[i].date = newDate }
                        }
                    }), displayedComponents: .date)
                    .labelsHidden()
                Spacer()
                Text(money(p.amount)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
        }
    }

    @ViewBuilder private func delivery(_ job: StudioJob) -> some View {
        HStack(spacing: 8) {
            choice("No entregado", !job.delivered) {
                store.updateJob(jobID) { $0.delivered = false; $0.deliveredDate = nil }
            }
            choice("Entregado", job.delivered) {
                store.updateJob(jobID) { $0.delivered = true; $0.deliveredDate = Date() }
            }
        }
        Text(job.finished ? "Entregado y pagado." : (job.delivered ? "Entregado, pero el pago no está completo." : "Pendiente de entregar."))
            .font(.footnote)
            .foregroundStyle(job.finished ? Color.green : Color.secondary)
    }

    // MARK: - Fotos y detalles

    private func photos(_ job: StudioJob) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Fotos de referencia").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(job.photos, id: \.self) { name in
                    Button { viewing = PhotoName(name: name) } label: {
                        StudioThumb(name: name)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) { remove(name) } label: { Label("Quitar foto", systemImage: "trash") }
                    }
                }
                PhotosPicker(selection: $picked, matching: .images) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text(job.photos.isEmpty ? "Agregar fotos" : "Más fotos").font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 110)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [6])))
                }
            }
        }
    }

    private func addPhotos() {
        let items = picked
        guard !items.isEmpty else { return }
        picked = []
        Task {
            var names: [String] = []
            for item in items {
                if let raw = try? await item.loadTransferable(type: Data.self), let name = StudioPhotos.save(raw) {
                    names.append(name)
                }
            }
            store.updateJob(jobID) { $0.photos += names }
        }
    }

    private func remove(_ name: String) {
        StudioPhotos.delete([name])
        store.updateJob(jobID) { $0.photos.removeAll { $0 == name } }
    }

    private func photoViewer(_ name: String) -> some View {
        NavigationStack {
            Group {
                if let image = StudioPhotos.load(name) {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Text("No se encontró la foto.")
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { viewing = nil } }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Quitar", role: .destructive) { viewing = nil; remove(name) }
                }
            }
        }
    }

    private func notes(_ job: StudioJob) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Detalles").font(.headline)
            TextField("Ej. orden de las personas en el dibujo, qué va al frente, fondo…",
                      text: Binding(get: { store.job(jobID)?.notes ?? "" },
                                    set: { text in store.updateJob(jobID) { $0.notes = text } }),
                      axis: .vertical)
                .lineLimit(4...12)
                .padding(14)
                .panel(st.surface)
        }
    }
}

struct PhotoName: Identifiable {
    let name: String
    var id: String { name }
}

struct StudioThumb: View {
    let name: String
    var height: CGFloat = 110

    var body: some View {
        Color.secondary.opacity(0.15)
            .frame(height: height)
            .overlay {
                if let image = StudioPhotos.load(name) {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
