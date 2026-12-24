import SwiftUI

/// Existencia de cuadros por medida.
struct StudioStockView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var width = ""
    @State private var height = ""
    @State private var price = ""
    @State private var quantity = 1

    private func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    private var canAdd: Bool { (number(width) ?? 0) > 0 && (number(height) ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if store.data.studio.frames.isEmpty {
                        Text("Aún no tienes cuadros registrados.").foregroundStyle(.secondary)
                    }
                    ForEach(store.data.studio.frames) { frame in
                        row(frame)
                    }
                    .onDelete { offsets in store.data.studio.frames.remove(atOffsets: offsets) }
                } header: {
                    Text("En existencia")
                } footer: {
                    Text("Un cuadro se aparta al guardar el pedido y sale del stock al marcarlo como entregado. Desliza para borrar una medida.")
                }

                Section("Agregar medida") {
                    input("Ancho (cm)", $width)
                    input("Alto (cm)", $height)
                    input("Precio extra $ (opcional)", $price)
                    Stepper("Cantidad: \(quantity)", value: $quantity, in: 1...500)
                    Button("Agregar al stock", action: add).disabled(!canAdd)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Stock de cuadros")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { hideKeyboard(); dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ocultar teclado") { hideKeyboard() }
                }
            }
        }
    }

    private func input(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text).keyboardType(.decimalPad)
    }

    private func row(_ frame: StudioFrame) -> some View {
        let studio = store.data.studio
        let reserved = studio.reserved(frame.id)
        let money = frame.price > 0 ? " · +" + Fmt.money(frame.price, store.data.settings.homeCurrency, cents: false) : ""
        return Stepper(value: Binding(
            get: { max(0, frame.quantity) },
            set: { value in
                if let i = store.data.studio.frames.firstIndex(where: { $0.id == frame.id }) {
                    store.data.studio.frames[i].quantity = value
                }
            }), in: 0...500) {
            VStack(alignment: .leading, spacing: 2) {
                Text(frame.label + money).font(.body.weight(.semibold))
                Text("\(studio.available(frame)) disponibles · \(reserved) apartados · \(max(0, frame.quantity)) en total")
                    .font(.caption)
                    .foregroundStyle(studio.available(frame) == 0 ? Color.red : Color.secondary)
            }
        }
    }

    /// Si la medida ya existe, suma la cantidad y actualiza el precio.
    private func add() {
        guard let w = number(width), let h = number(height), canAdd else { return }
        let extra = number(price)
        if let i = store.data.studio.frames.firstIndex(where: { $0.width == w && $0.height == h }) {
            store.data.studio.frames[i].quantity += quantity
            if let extra { store.data.studio.frames[i].price = max(0, extra) }
        } else {
            store.data.studio.frames.append(StudioFrame(width: w, height: h, quantity: quantity, price: max(0, extra ?? 0)))
        }
        width = ""
        height = ""
        price = ""
        quantity = 1
        hideKeyboard()
    }
}
