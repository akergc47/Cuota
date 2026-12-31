import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "ok   \(name)" : "FALLA \(name)")
    if !ok { failures += 1 }
}

let day: Double = 86_400
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Matamoros")!
let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12))!

var s = SavingsData()
check(s.balance() == 0 && s.weeklyPace(now: now) == 0 && s.arrival(100, now: now) == nil, "sin movimientos")

s.entries = [
    SavingsEntry(date: now.addingTimeInterval(-14 * day), amount: 500, account: .work),
    SavingsEntry(date: now.addingTimeInterval(-7 * day), amount: 500, account: .work),
    SavingsEntry(date: now, amount: 500, account: .work),
    SavingsEntry(date: now, amount: -200, account: .personal)
]
check(s.balance() == 1300 && s.balance(.work) == 1500 && s.balance(.personal) == -200, "saldos")
check(abs(s.averageWeekly(.work, now: now) - 500) < 0.001, "promedio semanal")
s.weeklyWork = 1000
s.entries.removeLast()
check(abs(s.weeklyPace(now: now) - 1000) < 0.001, "ritmo con fijo semanal")
check(abs(s.projected(at: now.addingTimeInterval(70 * day), now: now) - 11_500) < 0.001, "proyección 10 semanas")

let goal = SavingsGoal(name: "x", target: 8_500, deadline: now.addingTimeInterval(70 * day))
let plan = s.plan(for: goal, now: now)
check(plan.first?.times == 70 && abs((plan.first?.amount ?? 0) - 100) < 0.001, "plan diario")
check(plan.first(where: { $0.title == "Por semana" })?.times == 10, "plan semanal")
check(!plan.contains { $0.title == "Por trimestre" }, "omite periodos que no caben")

let m = SavingsData.milestones(now: now, calendar: cal)
check(cal.component(.year, from: m.mid) == 2027 && cal.component(.month, from: m.mid) == 6, "medio año")
check(cal.component(.year, from: m.end) == 2027 && cal.component(.month, from: m.end) == 12, "fin de año")

// Widgets: al pagar, pausar, cancelar o agregar
let today = Calendar.current.startOfDay(for: Date())
func inDays(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: today)! }
var data = AppData()
data.settings.homeCurrency = "MXN"
var a = Subscription(name: "A", amount: 100, currency: "MXN", firstChargeDate: inDays(3))
var b = Subscription(name: "B", amount: 50, currency: "MXN", firstChargeDate: inDays(3))
data.subscriptions = [a, b]
var pend = Ledger(data: data).pendingCharges
check(pend.map { $0.sub.name } == ["A", "B"] && Billing.sameDay(pend[0].date, pend[1].date), "dos el mismo día")
a.payments = [PaymentRecord(dueDate: inDays(3), amount: 100, currency: "MXN")]
data.subscriptions = [a, b]
pend = Ledger(data: data).pendingCharges
check(pend.count == 2 && pend[0].sub.name == "B" && pend[1].date > inDays(20), "al pagar pasa al siguiente")
b.status = .paused; b.pausedDate = Date()
data.subscriptions = [a, b]
check(Ledger(data: data).pendingCharges.map { $0.sub.name } == ["A"], "pausado no aparece")
b.status = .cancelled; b.cancelledDate = Date()
data.subscriptions = [a, b]
check(Ledger(data: data).pendingCharges.map { $0.sub.name } == ["A"], "cancelado no aparece")
data.subscriptions = [a, Subscription(name: "C", amount: 10, currency: "MXN", firstChargeDate: inDays(1))]
check(Ledger(data: data).pendingCharges.first?.sub.name == "C", "uno nuevo aparece")

// Ahorro por cambios: gasolina de $1,000 al mes a $400 cada dos semanas
var gas = Subscription(name: "Gasolina", amount: 400, currency: "MXN", firstChargeDate: inDays(2))
gas.cycleUnit = .week; gas.cycleCount = 2
let newMonthly = ChangeSavings.monthlyAmount(gas)
check(abs(newMonthly - 400 * 30.436875 / 14) < 0.01, "costo mensual cada dos semanas")
gas.changes = [ExpenseChange(date: inDays(-61), oldMonthly: 1000, newMonthly: newMonthly, oldText: "a", newText: "b")]
var log = AppData(); log.settings.homeCurrency = "MXN"; log.subscriptions = [gas]
var cs = ChangeSavings(data: log)
let rate = 1000 - newMonthly
check(abs(cs.monthlyRate - rate) < 0.01, "ahorro al mes")
check(abs(cs.total - rate * 61 / 30.436875) < 0.01, "ahorro acumulado")
check(abs(cs.months.reduce(0) { $0 + $1.amount } - cs.total) < 0.01, "los meses suman el total")
check(abs(cs.years.reduce(0) { $0 + $1.amount } - cs.total) < 0.01, "los años suman el total")
gas.status = .cancelled; gas.cancelledDate = Date(); log.subscriptions = [gas]
cs = ChangeSavings(data: log)
check(abs(cs.monthlyRate - 1000) < 0.01, "cambio + cancelación = gasto original")
gas.status = .paused; gas.cancelledDate = nil; gas.pausedDate = inDays(-31); log.subscriptions = [gas]
check(abs(ChangeSavings(data: log).total - rate * 30 / 30.436875) < 0.01, "en pausa deja de contar")
var luz = Subscription(name: "Luz", amount: 200, currency: "MXN", firstChargeDate: inDays(2))
luz.isVariable = true
var old = PaymentRecord(dueDate: inDays(-40), amount: 500, currency: "MXN"); old.date = inDays(-40)
luz.payments = [old]
luz.changes = [ExpenseChange(date: inDays(-10), oldMonthly: 500, newMonthly: 200, oldText: "a", newText: "b")]
luz.averageSince = inDays(-10)
check(Billing.typicalAmount(luz) == 200, "recibo variable usa el monto nuevo")

// Reactivar una pausa no cuenta los días pausados
var tv = Subscription(name: "TV", amount: 100, currency: "MXN", firstChargeDate: inDays(2))
tv.changes = [ExpenseChange(date: inDays(-60), oldMonthly: 300, newMonthly: 100, oldText: "a", newText: "b")]
tv.pauses = [PauseSpan(start: inDays(-50), end: inDays(-20))]
log.subscriptions = [tv]
check(abs(ChangeSavings(data: log).total - 200 * 30 / 30.436875) < 0.01, "la pausa pasada no cuenta")
// Cancelar un plan compartido cuenta solo tu parte
tv.changes = []; tv.pauses = []; tv.amount = 300
tv.isShared = true; tv.members = [Member(name: "Ana", share: 200)]
tv.status = .cancelled; tv.cancelledDate = Date()
log.subscriptions = [tv]; log.settings.countOnlyMyShare = true
check(abs(ChangeSavings(data: log).monthlyRate - 100) < 0.01, "cancelación: solo mi parte")

// Estudio: cotizador, anticipos y totales
let prices = StudioPrices()
var job = StudioJob()
job.faces = 3; job.color = true; job.removeSomething = true
job.date = now.addingTimeInterval(2 * day)
var q = job.quote(prices: prices, today: now, calendar: cal)
check(q.total == 1040, "dibujo urgente: 500 + 2 rostros de 100 + quitar + 30%")
job.date = now.addingTimeInterval(5 * day)
check(job.quote(prices: prices, today: now, calendar: cal).total == 920, "dibujo en 5 días: +15%")
job.date = now.addingTimeInterval(20 * day)
check(job.quote(prices: prices, today: now, calendar: cal).total == 800, "dibujo sin urgencia")
var tat = StudioJob(); tat.kind = .tattoo; tat.size = .medium; tat.hours = 3; tat.color = true
q = tat.quote(prices: prices, today: now, calendar: cal)
check(q.total == 2015, "tatuaje mediano 3 h a color")

job.total = 2000
check(job.percent == 0 && job.paymentLabel == "0%", "sin anticipo")
job.setReceived(400, on: now)
check(job.percent == 20 && job.remaining == 1600, "anticipo 20%")
job.setReceived(1000, on: now)
job.setReceived(700, on: now)
check(job.received == 700 && job.payments.count == 2, "corrección de lo recibido")
job.setReceived(300, on: now)
check(job.received == 300 && job.payments.count == 1, "corrección quita el segundo pago")
job.setReceived(1999.6, on: now)
check(job.fullyPaid == false && job.percent == 99, "casi pagado no es 100%")
job.setReceived(2000, on: now)
check(job.paymentLabel == "Pagado" && !job.finished, "pagado sin entregar")
job.delivered = true
check(job.paymentLabel == "Entregado y pagado" && job.finished, "entregado y pagado")

var studio = StudioData()
tat.total = 2015; tat.date = now.addingTimeInterval(3 * day); tat.setReceived(500, on: now)
studio.jobs = [job, tat]
check(studio.earned(inMonthOf: now, calendar: cal) == 2500, "ganado del mes")
check(studio.toCollect == 1515 && studio.withoutDeposit == 0 && studio.active.count == 1, "por cobrar y activos")
check(studio.pending(.tattoo, inMonthOf: now, calendar: cal) == 1, "tatuajes pendientes del mes")

var appData = AppData()
appData.studio = studio
let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
let round = try? decoder.decode(AppData.self, from: encoder.encode(appData))
check(round?.studio.jobs.count == 2 && round?.studio.jobs.last?.total == 2015, "guardar y leer encargos")
let oldData = try? decoder.decode(AppData.self, from: Data("{\"version\":1}".utf8))
check(oldData?.studio.jobs.isEmpty == true && oldData?.studio.prices == StudioPrices(), "datos viejos sin Estudio")

// Stock de cuadros
var stock = StudioData()
stock.frames = [StudioFrame(width: 30, height: 40, quantity: 2, price: 150)]
let frame = stock.frames[0]
check(frame.label == "30 × 40 cm", "medidas del cuadro")
var framed = StudioJob(); framed.frameID = frame.id; framed.frameSize = frame.label
framed.date = now.addingTimeInterval(20 * day)
check(framed.quote(prices: prices, today: now, calendar: cal, framePrice: frame.price).total == 650, "rostro + cuadro")
stock.save(framed)
check(stock.available(stock.frames[0]) == 1 && stock.frames[0].quantity == 2, "cuadro apartado")
check(stock.available(stock.frames[0], excluding: framed.id) == 2, "su propio cuadro no cuenta")
framed.delivered = true; stock.save(framed)
check(stock.frames[0].quantity == 1 && stock.available(stock.frames[0]) == 1, "al entregar sale del stock")
stock.save(framed)
check(stock.frames[0].quantity == 1, "guardar otra vez no descuenta doble")
framed.delivered = false; stock.save(framed)
check(stock.frames[0].quantity == 2, "al desmarcar regresa")

// Estado de cada cobro del mes
var rent = Subscription(name: "Renta", amount: 100, currency: "MXN", firstChargeDate: now.addingTimeInterval(-10 * day))
rent.autoPay = false
check(Billing.state(rent, on: now.addingTimeInterval(5 * day), now: now) == .pending, "cobro por venir")
check(Billing.state(rent, on: rent.firstChargeDate, now: now) == .overdue, "cobro manual vencido")
rent.autoPay = true
check(Billing.state(rent, on: rent.firstChargeDate, now: now) == .paid, "automático que ya pasó")

// Sincronización con la PC
var sd = AppData()
let sa = Subscription(name: "Netflix", amount: 219, currency: "MXN", firstChargeDate: now)
sd.subscriptions = [sa]
var led = SyncLedger()
check(SyncEngine.refresh(sd, ledger: &led, now: now) == 0 && led.entries["s:" + sa.id.uuidString]?.at == SyncEngine.epoch, "primera vez: fecha inicial")
check(SyncEngine.refresh(sd, ledger: &led, now: now) == 0, "sin cambios no fecha nada")
sd.subscriptions[0].amount = 249
let t1 = now.addingTimeInterval(60)
check(SyncEngine.refresh(sd, ledger: &led, now: t1) == 1 && led.entries["s:" + sa.id.uuidString]?.at == SyncEngine.stamp(t1) && led.dirty, "editar fecha el gasto")
let pay = SyncEngine.payload(sd, ledger: led)
check(pay.contains { ($0["id"] as? String) == "s:" + sa.id.uuidString && ($0["at"] as? String)?.contains(".") == true }, "se manda con milisegundos")
// La PC manda una edición más nueva y un gasto nuevo (con un campo que solo usa la PC)
let pcNew = UUID()
var fromPC: [[String: Any]] = [
    ["id": "s:" + sa.id.uuidString, "at": SyncEngine.wire(now.addingTimeInterval(120)),
     "data": ["id": sa.id.uuidString, "name": "Netflix", "amount": 299, "currency": "MXN", "firstChargeDate": "2026-12-01T18:00:00Z", "business": true]],
    ["id": "s:" + pcNew.uuidString, "at": SyncEngine.wire(now.addingTimeInterval(130)),
     "data": ["id": pcNew.uuidString, "name": "Luz", "amount": 400, "currency": "MXN", "firstChargeDate": "2026-12-10T18:00:00Z"]]
]
SyncEngine.refresh(sd, ledger: &led, now: now.addingTimeInterval(140))
var ch = SyncEngine.apply(fromPC, to: &sd, ledger: &led)
check(ch.subs == 2 && sd.subscriptions.count == 2 && sd.subscriptions.first { $0.id == sa.id }?.amount == 299, "llegan edición y gasto nuevo de la PC")
check(SyncEngine.refresh(sd, ledger: &led, now: now.addingTimeInterval(150)) == 0, "lo que llegó no se vuelve a fechar")
ch = SyncEngine.apply(fromPC, to: &sd, ledger: &led)
check(ch.total == 0, "lo mismo otra vez no cuenta como cambio")
// Algo más viejo que lo de aquí se ignora
sd.subscriptions[0].amount = 310
SyncEngine.refresh(sd, ledger: &led, now: now.addingTimeInterval(200))
fromPC[0]["at"] = SyncEngine.wire(now.addingTimeInterval(190))
ch = SyncEngine.apply([fromPC[0]], to: &sd, ledger: &led)
check(ch.total == 0 && sd.subscriptions.first { $0.id == sa.id }?.amount == 310, "gana el cambio más reciente (iPhone)")
// Borrado en la PC
ch = SyncEngine.apply([["id": "s:" + pcNew.uuidString, "at": SyncEngine.wire(now.addingTimeInterval(300)), "deleted": true]], to: &sd, ledger: &led)
check(ch.subs == 1 && sd.subscriptions.count == 1 && led.tombs["s:" + pcNew.uuidString] != nil, "borrado en la PC se borra aquí")
// Borrado aquí: se manda como borrado
sd.subscriptions.removeAll()
SyncEngine.refresh(sd, ledger: &led, now: now.addingTimeInterval(400))
check(SyncEngine.payload(sd, ledger: led).contains { ($0["id"] as? String) == "s:" + sa.id.uuidString && ($0["deleted"] as? Bool) == true }, "borrado aquí se manda a la PC")
// Pedido nuevo de la PC con campos que solo usa la PC
let jid = UUID()
ch = SyncEngine.apply([["id": "j:" + jid.uuidString, "at": SyncEngine.wire(now.addingTimeInterval(500)),
                        "data": ["id": jid.uuidString, "client": "Ana", "kind": "tattoo", "total": 1200, "date": "2026-12-30T18:00:00Z", "stage": "progress", "style": "Línea fina"]]], to: &sd, ledger: &led)
check(ch.jobs == 1 && sd.studio.jobs.first?.client == "Ana" && sd.studio.jobs.first?.kind == .tattoo, "pedido de la PC llega")
check(SyncEngine.parse("2026-12-29T23:01:04Z") != nil && SyncEngine.parse("2026-12-29T23:01:04.123Z") != nil, "lee fechas con y sin milisegundos")

// Google Calendar: identificadores fijos y contenido
let gid = UUID(uuidString: "3F2A1B4C-5D6E-4F70-8A9B-0C1D2E3F4A5B")!
let allowed = Set("abcdefghijklmnopqrstuv0123456789")
check(GoogleEvents.jobEventID(gid) == "cuotaj3f2a1b4c5d6e4f708a9b0c1d2e3f4a5b", "id fijo del encargo")
let gday = cal.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 12))!
check(GoogleEvents.chargeEventID(gid, day: gday, calendar: cal) == "cuotas3f2a1b4c5d6e4f708a9b0c1d2e3f4a5b20270105", "id fijo del cobro")
check(GoogleEvents.chargeEventID(gid, day: gday, calendar: cal).allSatisfy { allowed.contains($0) }, "id válido para Google")
check(GoogleEvents.money(1250) == "$1,250" && GoogleEvents.money(1250.5) == "$1,250.50" && GoogleEvents.money(0) == "$0" && GoogleEvents.money(1_000_000) == "$1,000,000", "formato de dinero")
var gj = StudioJob()
gj.id = gid
gj.kind = .drawing
gj.client = "Ana"
gj.channel = .instagram
gj.handle = "@ana.art"
gj.faces = 2
gj.color = false
gj.frameSize = "30 × 40 cm"
gj.total = 850
gj.payments = [StudioPayment(date: gday, amount: 300)]
check(GoogleEvents.jobSummary(gj) == "🎨 Dibujo · Ana · $850 · Anticipo $300", "título del dibujo")
let gdesc = GoogleEvents.jobDescription(gj, calendar: cal)
check(gdesc.contains("Contacto: Instagram · @ana.art") && gdesc.contains("Rostros: 2") && gdesc.contains("Blanco y negro")
      && gdesc.contains("Cuadro 30 × 40 cm") && gdesc.contains("Falta: $550") && gdesc.contains("Pagos: 05/01/2027 $300"), "detalles del dibujo")
gj.kind = .tattoo
gj.size = .large
gj.color = true
gj.materials = 200
gj.payments.append(StudioPayment(date: gday, amount: 550))
check(GoogleEvents.jobSummary(gj) == "🖋️ Tatuaje · Ana · $850 · Pagado", "título del tatuaje pagado")
let tdesc = GoogleEvents.jobDescription(gj, calendar: cal)
check(tdesc.contains("Tamaño: Grande 20 cm") && tdesc.contains("Ganancia: $650") && tdesc.contains("Pagado: $850 (completo)"), "detalles del tatuaje")
let gev = GoogleEvents.jobEvent(gj, at: now, calendar: cal)
let gpriv = (gev["extendedProperties"] as? [String: Any])?["private"] as? [String: String]
check(gpriv?["rec"] == "j:" + gid.uuidString && gpriv?["at"] == String(SyncEngine.ms(now)), "evento guarda registro y fecha de cambio")
// Materiales: si no hay, no se manda (para no borrar el de la PC)
let encodedJob = String(data: try! SharedStore.encoder().encode(StudioJob()), encoding: .utf8)!
check(!encodedJob.contains("materials"), "sin materiales no se manda el campo")

// Cobro: en su fecha de 10:00 a 12:00
var gsub = Subscription(name: "Netflix", amount: 219, currency: "MXN", firstChargeDate: gday)
gsub.id = gid
let gch = GoogleEvents.chargeEvent(gsub, on: Calendar.current.startOfDay(for: gday), at: now)
let gstart = (gch["start"] as? [String: Any])?["dateTime"] as? String
let gend = (gch["end"] as? [String: Any])?["dateTime"] as? String
check(gstart != nil && gend != nil && (gch["start"] as? [String: Any])?["date"] == nil, "cobro con horario, no de todo el día")
if let a = gstart.flatMap({ SyncEngine.parse($0) }), let b = gend.flatMap({ SyncEngine.parse($0) }) {
    check(Calendar.current.component(.hour, from: a) == 10 && b.timeIntervalSince(a) == 7_200, "cobro de 10:00 a 12:00")
} else { check(false, "cobro de 10:00 a 12:00") }

exit(failures == 0 ? 0 : 1)
