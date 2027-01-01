import AppIntents
import WidgetKit
import Foundation

/// «Registrar gasto»: la llama la automatización de Atajos «Transacción» cada vez que pagas
/// con una tarjeta de Wallet. Guarda el gasto ya pagado sin abrir la app.
struct RegisterApplePayExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar gasto"
    static var description = IntentDescription(
        "Guarda en Cuota un pago hecho con Apple Pay. Úsala en una automatización de Atajos de tipo Transacción y pon el Monto, el Comercio y la Tarjeta de la transacción.",
        categoryName: "Gastos")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Monto", description: "El monto de la transacción. Acepta número o texto como $45.00 o MX$45.00.")
    var amount: String

    @Parameter(title: "Comercio", description: "Dónde pagaste.", default: "")
    var merchant: String

    @Parameter(title: "Tarjeta", description: "La tarjeta o pase de Wallet con que pagaste.", default: "")
    var card: String

    @Parameter(title: "Fecha", description: "Si lo dejas vacío, se usa la hora en que corre el atajo.")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar gasto de \(\.$amount) en \(\.$merchant)") {
            \.$card
            \.$date
        }
    }

    init() {}

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let amountText = amount
        let merchantText = merchant
        let cardText = card
        let when = date ?? Date()
        let catalogStyle = Self.catalogStyle(for: merchantText)

        let box = OutcomeBox()
        await DataBridge.mutate { data in
            box.value = ApplePayExpense.register(in: &data, amountText: amountText, merchant: merchantText,
                                               card: cardText, date: when,
                                               category: catalogStyle?.category, style: catalogStyle?.apply)
        }
        WidgetCenter.shared.reloadAllTimelines()

        let place = merchantText.trimmingCharacters(in: .whitespaces).isEmpty ? "Apple Pay" : merchantText
        switch box.value {
        case .added: return .result(value: "Gasto guardado: \(amountText) en \(place)")
        case .duplicate: return .result(value: "Ya estaba guardado: \(amountText) en \(place)")
        case .refundIgnored: return .result(value: "Era un reembolso, no se guardó")
        case .invalidAmount: return .result(value: "No se guardó: el monto no se pudo leer (\(amountText))")
        }
    }

    private final class OutcomeBox { var value: ApplePayExpense.Outcome = .invalidAmount }

    /// Si el comercio es un servicio del catálogo (Netflix, Spotify...), usa su color y categoría.
    /// Solo cuenta si el nombre del comercio empieza con el del servicio, para no confundir nombres parecidos.
    private static func catalogStyle(for merchant: String) -> (category: SubCategory, apply: (inout Subscription) -> Void)? {
        let m = Catalog.normalize(merchant).lowercased()
        guard !m.isEmpty else { return nil }
        for item in Catalog.items {
            for term in item.searchTerms {
                let t = Catalog.normalize(term).lowercased()
                guard t.count >= 4, m.hasPrefix(t) else { continue }
                return (item.category, { s in
                    s.catalogID = item.id
                    s.colorHex = item.colorHex
                    if !item.symbol.isEmpty { s.iconSymbol = item.symbol } else { s.iconSymbol = "" }
                })
            }
        }
        return nil
    }
}
