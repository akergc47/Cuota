import SwiftUI

/// Precios que usa el cotizador. Los cambios solo aplican a encargos nuevos.
struct StudioPricesView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = StudioPrices()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    money("Un rostro blanco y negro", $draft.faceBW)
                    money("Un rostro a color", $draft.faceColor)
                    money("Cada rostro adicional", $draft.faceExtra)
                    money("Agregar algo", $draft.addSomething)
                    money("Quitar algo", $draft.removeSomething)
                    money("Mejorar imagen", $draft.improve)
                } header: {
                    Text("Dibujos")
                } footer: {
                    Text("Los cambios solo aplican a encargos nuevos.")
                }
                Section("Urgencia") {
                    percent("1 a 3 días", $draft.rush1to3)
                    percent("4 a 6 días", $draft.rush4to6)
                }
                Section("Tatuajes") {
                    money("Chico 5 cm", $draft.small)
                    money("Mediano 10 cm", $draft.medium)
                    money("Grande 20 cm", $draft.large)
                    money("Cada hora", $draft.hour)
                    percent("A color", $draft.tattooColor)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Mis precios")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        hideKeyboard()
                        store.data.studio.prices = draft
                        store.showToast("Precios guardados")
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { hideKeyboard() }.font(.body.weight(.semibold))
                }
            }
            .onAppear { draft = store.data.studio.prices }
        }
    }

    private func field(_ value: Binding<Double>) -> some View {
        TextField("0", value: value, format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 110)
    }

    private func money(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("$").foregroundStyle(.secondary)
            field(value)
        }
    }

    private func percent(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            field(value)
            Text("%").foregroundStyle(.secondary)
        }
    }
}
