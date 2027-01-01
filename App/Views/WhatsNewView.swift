import SwiftUI

struct WhatsNewItem: Hashable {
    let symbol: String
    let title: String
    let detail: String
}

struct WhatsNewRelease: Identifiable {
    let id: Int
    let items: [WhatsNewItem]
}

/// Novedades que se muestran una sola vez al abrir la app después de actualizar.
/// En cada actualización con cambios visibles se agrega al FINAL un bloque con el siguiente número.
enum WhatsNew {
    static let releases: [WhatsNewRelease] = [
        WhatsNewRelease(id: 1, items: [
            WhatsNewItem(symbol: "calendar", title: "Activas por mes", detail: "Se agrupan en mes actual y próximo, con lo pagado y lo que falta por pagar."),
            WhatsNewItem(symbol: "paintpalette.fill", title: "Estudio", detail: "Rostro adicional en pedidos de dibujo y stock de cuadros con medidas."),
            WhatsNewItem(symbol: "sparkles", title: "Pantalla de novedades", detail: "Después de cada actualización verás aquí lo que cambió.")
        ]),
        WhatsNewRelease(id: 2, items: [
            WhatsNewItem(symbol: "qrcode.viewfinder", title: "Conectar con PC", detail: "Escanea el código de Cuota para PC y manda tus gastos, pagos y los dibujos y tatuajes pendientes."),
            WhatsNewItem(symbol: "desktopcomputer", title: "Cuota para Windows", detail: "En la PC ves cuándo y cuánto pagas, el uso de cada gasto, lo que podrías ahorrar y tu calendario.")
        ]),
        WhatsNewRelease(id: 3, items: [
            WhatsNewItem(symbol: "arrow.triangle.2.circlepath", title: "Sincronización con la PC", detail: "Vincula una vez con el código de Cuota para PC. Cada gasto, pago, dibujo o tatuaje que cambies en uno aparece solo en el otro cuando están en el mismo Wi-Fi."),
            WhatsNewItem(symbol: "clock.arrow.circlepath", title: "Gana lo más reciente", detail: "Si cambias lo mismo en el iPhone y en la PC, se queda el último cambio.")
        ]),
        WhatsNewRelease(id: 4, items: [
            WhatsNewItem(symbol: "wallet.pass.fill", title: "Gastos de Apple Pay", detail: "Nueva acción «Registrar gasto» para Atajos. Crea una automatización de Transacción y cada pago con tu tarjeta de Wallet se guarda solo, con su categoría según el comercio."),
            WhatsNewItem(symbol: "doc.on.doc", title: "Sin repetidos", detail: "Si el atajo corre dos veces por la misma compra, el gasto se guarda una sola vez. Los reembolsos no se guardan.")
        ]),
        WhatsNewRelease(id: 5, items: [
            WhatsNewItem(symbol: "iphone", title: "Aspecto de iOS", detail: "La barra de pestañas usa el vidrio de iOS 26 y los resúmenes de Gastos, Estudio y Ahorro ahora son tarjetas sencillas, sin degradados ni brillos."),
            WhatsNewItem(symbol: "list.bullet", title: "Pagos del mes en lista", detail: "En Gastos, los pagos de cada mes se ven juntos en un solo bloque, como en las listas del sistema."),
            WhatsNewItem(symbol: "paintpalette", title: "Azul del sistema", detail: "Si tenías el morado de fábrica, el color de acento pasa al azul de iOS. El morado sigue en Configuración, Apariencia.")
        ])
    ]

    private static let key = "whatsNew.lastSeen"

    /// Lo que todavía no se ha visto. En una instalación nueva no hay nada que anunciar.
    static func pending(isNewInstall: Bool) -> [WhatsNewRelease] {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: key) == nil && isNewInstall {
            markSeen()
            return []
        }
        let seen = defaults.integer(forKey: key)
        return releases.filter { $0.id > seen }
    }

    static func markSeen() {
        UserDefaults.standard.set(releases.map(\.id).max() ?? 0, forKey: key)
    }
}

struct WhatsNewView: View {
    let releases: [WhatsNewRelease]
    let tint: Color
    @Environment(\.dismiss) private var dismiss

    private var items: [WhatsNewItem] {
        releases.reversed().flatMap(\.items)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(spacing: 6) {
                        Text("Novedades de Cuota")
                            .font(.largeTitle.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("Versión \(version)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                    .padding(.bottom, 8)

                    ForEach(items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.symbol)
                                .font(.title2)
                                .foregroundStyle(tint)
                                .frame(width: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).font(.headline)
                                Text(item.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }

            Button {
                dismiss()
            } label: {
                Text("Continuar")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(tint)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }
}

/// Presenta la hoja cuando la app ya está lista (`ready`).
struct WhatsNewPresenter: View {
    let ready: Bool
    let isNewInstall: Bool
    let tint: Color
    @State private var releases: [WhatsNewRelease] = []
    @State private var show = false
    @State private var checked = false

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onAppear(perform: check)
            .onChange(of: ready) { check() }
            .sheet(isPresented: $show, onDismiss: { WhatsNew.markSeen() }) {
                WhatsNewView(releases: releases, tint: tint)
            }
    }

    private func check() {
        guard ready, !checked else { return }
        checked = true
        releases = WhatsNew.pending(isNewInstall: isNewInstall)
        show = !releases.isEmpty
    }
}
