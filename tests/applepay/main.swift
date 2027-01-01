import Foundation

// Pruebas de «Registrar gasto» (Apple Pay desde Atajos).
var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok   \(name)" : "FALLA \(name)")
    if !ok { failures += 1 }
}

func amt(_ s: String) -> Double? { ApplePayExpense.parseAmount(s)?.value }

check(amt("$45.00") == 45, "monto con $")
check(amt("MX$1,234.56") == 1234.56 && ApplePayExpense.parseAmount("MX$1,234.56")?.currency == "MXN", "MX$ con miles")
check(amt("1.234,56 €") == 1234.56 && ApplePayExpense.parseAmount("1.234,56 €")?.currency == "EUR", "euros con coma decimal")
check(amt("45") == 45 && amt("45.5") == 45.5 && amt("45,5") == 45.5, "solo número")
check(amt("$1,234") == 1234 && amt("$12,345,678.9") == 12_345_678.9, "separador de miles")
check(amt("US$ 9.99")  == 9.99 && ApplePayExpense.parseAmount("US$ 9.99")?.currency == "USD", "dólares")
check(ApplePayExpense.parseAmount("-$20.00")?.isRefund == true, "reembolso")
check(ApplePayExpense.parseAmount("") == nil && ApplePayExpense.parseAmount("Monto") == nil, "sin número")
check(ApplePayExpense.parseAmount("$45.00")?.currency == nil, "$ solo usa la moneda de la app")

check(ApplePayExpense.category(for: "OXXO CENTRO ACUÑA") == .shopping, "OXXO es compras")
check(ApplePayExpense.category(for: "Uber Eats") == .food, "Uber Eats es comida")
check(ApplePayExpense.category(for: "UBER *TRIP") == .transport, "Uber es transporte")
check(ApplePayExpense.category(for: "Gasolinera Pemex 1234") == .transport, "gasolina")
check(ApplePayExpense.category(for: "Starbucks Coffee") == .food, "café")
check(ApplePayExpense.category(for: "Farmacias Guadalajara") == .health, "farmacia")
check(ApplePayExpense.category(for: "AT&T Mexico") == .phone, "AT&T")
check(ApplePayExpense.category(for: "Attic Store") != .phone, "att solo como palabra")
check(ApplePayExpense.category(for: "Negocio raro") == nil, "sin categoría")

var data = AppData()
data.settings.homeCurrency = "MXN"
let t = Date(timeIntervalSince1970: 1_800_000_000)
let r1 = ApplePayExpense.register(in: &data, amountText: "$85.50", merchant: "OXXO", card: "BBVA Azul", date: t)
guard case .added(let id) = r1, let s = data.subscriptions.first(where: { $0.id == id }) else {
    check(false, "guarda el gasto"); exit(1)
}
check(s.kind == .oneTime && s.amount == 85.5 && s.currency == "MXN" && s.paymentMethod == .applePay
      && s.paymentLabel == "BBVA Azul" && s.category == .shopping, "datos del gasto")
check(s.payments.count == 1 && Billing.due(s) == nil, "queda pagado")
let r2 = ApplePayExpense.register(in: &data, amountText: "85.50", merchant: "oxxo", card: "BBVA Azul", date: t.addingTimeInterval(20))
check(r2 == .duplicate(id) && data.subscriptions.count == 1, "no duplica si el atajo corre dos veces")
let r3 = ApplePayExpense.register(in: &data, amountText: "$85.50", merchant: "OXXO", card: "BBVA Azul", date: t.addingTimeInterval(3600))
check({ if case .added = r3 { return true }; return false }() && data.subscriptions.count == 2, "otra compra igual más tarde sí se guarda")
check(ApplePayExpense.register(in: &data, amountText: "-$85.50", merchant: "OXXO", card: "", date: t) == .refundIgnored, "reembolso no se guarda")
check(ApplePayExpense.register(in: &data, amountText: "abc", merchant: "OXXO", card: "", date: t) == .invalidAmount, "monto ilegible")
_ = ApplePayExpense.register(in: &data, amountText: "10", merchant: "", card: "Nu", date: t)
check(data.subscriptions.last?.name == "Compra con Apple Pay", "sin comercio")
let raw = try! SharedStore.encoder().encode(data)
let back = try! SharedStore.decoder().decode(AppData.self, from: raw)
check(back.subscriptions.count == data.subscriptions.count, "se guarda y se lee")

print(failures == 0 ? "Todo bien" : "\(failures) fallas")
exit(failures == 0 ? 0 : 1)
