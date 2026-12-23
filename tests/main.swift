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

exit(failures == 0 ? 0 : 1)
