import SwiftUI
import PhotosUI

/// Importa suscripciones leyendo una captura de pantalla con el reconocimiento de texto del iPhone.
struct ImportScreenshotView: View {
    @EnvironmentObject var store: AppStore
    let onFinish: () -> Void

    @State private var item: PhotosPickerItem? = nil
    @State private var image: UIImage? = nil
    @State private var detected: [DetectedSub] = []
    @State private var working = false
    @State private var message: String? = nil

    private var selectedCount: Int { detected.filter(\.selected).count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PhotosPicker(selection: $item, matching: .images) {
                        Label(image == nil ? "Elegir captura de pantalla" : "Elegir otra captura", systemImage: "photo.on.rectangle.angled")
                    }
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                } footer: {
                    Text("Sirve la pantalla Ajustes › tu nombre › Suscripciones, un estado de cuenta o un correo de cobro. El texto se lee aquí mismo en tu iPhone; la imagen no se sube a ningún lado.")
                }

                if working {
                    HStack { Spacer(); ProgressView("Leyendo la captura…"); Spacer() }
                }

                if let message {
                    Section { Text(message).foregroundStyle(.secondary) }
                }

                if !detected.isEmpty {
                    Section {
                        ForEach($detected) { $d in
                            DetectedRow(d: $d)
                        }
                    } header: {
                        Text("Encontradas (\(detected.count))")
                    } footer: {
                        Text("Revisa montos y fechas antes de agregar. Podrás editarlas después.")
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Importar captura")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { hideKeyboard() }
                    .font(.body.weight(.semibold))
            }

                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", action: onFinish) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Agregar \(selectedCount)") { importSelected() }
                        .disabled(selectedCount == 0)
                }
            }
            .onChange(of: item) {
                Task { await load() }
            }
        }
    }

    private func load() async {
        guard let item else { return }
        working = true
        message = nil
        detected = []
        defer { working = false }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
            message = "No se pudo abrir la imagen."
            return
        }
        image = img
        do {
            let lines = try await ScreenshotImporter.recognizeText(in: img)
            let found = ScreenshotImporter.parse(lines: lines, defaultCurrency: store.data.settings.homeCurrency)
            detected = found
            if found.isEmpty {
                message = lines.isEmpty
                    ? "No encontré texto en la imagen."
                    : "Leí el texto pero no reconocí servicios del catálogo. Puedes agregarlas a mano desde el catálogo."
            }
        } catch {
            message = "No se pudo leer el texto: \(error.localizedDescription)"
        }
    }

    private func importSelected() {
        let home = store.data.settings.homeCurrency
        let subs: [Subscription] = detected.filter(\.selected).map { (d) -> Subscription in
            var s = Catalog.item(id: d.catalogID)?.makeSubscription(currency: d.currency)
                ?? Subscription(name: d.name, amount: d.amount, currency: d.currency.isEmpty ? home : d.currency, firstChargeDate: d.nextDate)
            s.amount = d.amount
            s.currency = d.currency.isEmpty ? home : d.currency
            if let uc = d.cycle.unitAndCount {
                s.cycleUnit = uc.0
                s.cycleCount = uc.1
            }
            s.firstChargeDate = Billing.cal.startOfDay(for: d.nextDate)
            s.createdAt = Date()
            return s
        }
        store.addMany(subs)
        store.showToast("\(subs.count) agregadas")
        onFinish()
    }
}

struct DetectedRow: View {
    @Binding var d: DetectedSub

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $d.selected) {
                Text(d.name).font(.headline)
            }
            HStack {
                TextField("Monto", value: $d.amount, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 120)
                Text(d.currency).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Picker("Ciclo", selection: $d.cycle) {
                    ForEach(CyclePreset.allCases.filter { $0 != .custom }) { p in Text(p.label).tag(p) }
                }
                .labelsHidden()
            }
            DatePicker("Próximo cobro", selection: $d.nextDate, displayedComponents: .date)
                .font(.subheadline)
        }
        .padding(.vertical, 4)
        .opacity(d.selected ? 1 : 0.5)
    }
}
