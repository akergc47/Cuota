import SwiftUI
import Charts

private struct EntryRequest: Identifiable {
    let id = UUID()
    let account: SavingsAccount
    let isWithdrawal: Bool
}

struct SavingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var request: EntryRequest? = nil
    @State private var goalDraft: SavingsGoal? = nil
    @State private var weeklyText = ""
    @State private var showAll = false

    private var savings: SavingsData { store.data.savings }
    private var st: AppSettings { store.data.settings }
    private func money(_ v: Double) -> String { Fmt.money(v, st.homeCurrency, cents: st.showCents) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    totalCard
                    ChangeSavingsCard()
                    accountCard(.work)
                    accountCard(.personal)
                    projectionCard
                    goalsCard
                    historyCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(ThemeBackground(theme: st.background))
            .tabBarSpace()
            .navigationTitle("Ahorro")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { hideKeyboard() }
                }
            }
            .sheet(item: $request) { r in
                SavingsEntrySheet(account: r.account, isWithdrawal: r.isWithdrawal)
            }
            .sheet(item: $goalDraft) { g in GoalSheet(goal: g) }
            .onAppear {
                weeklyText = savings.weeklyWork > 0 ? EditSubscriptionView.format(savings.weeklyWork) : ""
            }
        }
    }

    // MARK: Total y cuentas

    private var totalCard: some View {
        let fg = cardForeground(st.accentHex, st.surface)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Tienes ahorrado").font(.subheadline.weight(.semibold)).opacity(0.85)
            Text(money(savings.balance()))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("Ritmo actual: \(money(savings.weeklyPace())) por semana")
                .font(.caption.weight(.medium))
                .opacity(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .foregroundStyle(fg)
        .surface(st.accentHex, st.surface, radius: 26)
    }

    private func accountCard(_ account: SavingsAccount) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(account == .work ? "Ahorro del trabajo" : "Ahorro personal", systemImage: account.symbol)
                    .font(.headline)
                    .foregroundStyle(Color(hex: account.colorHex))
                Spacer()
                Text(money(savings.balance(account))).font(.title3.weight(.bold)).monospacedDigit()
            }
            if account == .work {
                HStack {
                    Text("Cada semana me ahorran").font(.subheadline)
                    Spacer()
                    TextField("0", text: $weeklyText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 110)
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        .onChange(of: weeklyText) {
                            let value = EditSubscriptionView.parse(weeklyText)
                            if value != savings.weeklyWork { store.data.savings.weeklyWork = value }
                        }
                }
                if savings.weeklyWork > 0 {
                    Button {
                        store.data.savings.entries.append(
                            SavingsEntry(amount: savings.weeklyWork, account: .work, note: "Ahorro semanal"))
                        store.showToast("Semana registrada")
                    } label: {
                        Label("Registrar esta semana (+\(money(savings.weeklyWork)))", systemImage: "calendar.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            HStack(spacing: 10) {
                Button { request = EntryRequest(account: account, isWithdrawal: false) } label: {
                    Label("Agregar", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                }
                .tint(.green)
                Button { request = EntryRequest(account: account, isWithdrawal: true) } label: {
                    Label("Retirar", systemImage: "minus.circle.fill").frame(maxWidth: .infinity)
                }
                .tint(.red)
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Proyección

    private struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let value: Double
        let series: String
    }

    private var points: [Point] {
        let now = Date()
        var running = 0.0
        var list: [Point] = []
        for e in savings.entries.sorted(by: { $0.date < $1.date }) {
            running += e.amount
            list.append(Point(date: e.date, value: running, series: "Real"))
        }
        list.append(Point(date: now, value: savings.balance(), series: "Real"))
        for month in 0...12 {
            let d = Calendar.current.date(byAdding: .month, value: month, to: now) ?? now
            list.append(Point(date: d, value: savings.projected(at: d, now: now), series: "Proyección"))
        }
        return list
    }

    private var projectionCard: some View {
        let now = Date()
        let half = Calendar.current.date(byAdding: .month, value: 6, to: now) ?? now
        let year = Calendar.current.date(byAdding: .month, value: 12, to: now) ?? now
        let marks = SavingsData.milestones(now: now)
        let day: (Date) -> String = { $0.formatted(.dateTime.day().month(.abbreviated).year()) }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Si continúas así").font(.headline)
            if savings.entries.isEmpty && savings.weeklyWork == 0 {
                Text("Registra tu primer ahorro para ver la proyección.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Chart(points) { p in
                    LineMark(x: .value("Fecha", p.date), y: .value("Ahorro", p.value))
                        .foregroundStyle(by: .value("Serie", p.series))
                        .lineStyle(StrokeStyle(lineWidth: 3, dash: p.series == "Real" ? [] : [6, 4]))
                }
                .chartForegroundStyleScale(["Real": Color.green, "Proyección": Color(hex: st.accentHex)])
                .chartYAxis(st.hideAmounts ? .hidden : .automatic)
                .frame(height: 200)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatChip(title: "En 6 meses", value: money(savings.projected(at: half, now: now)), symbol: "clock", tint: .blue)
                    StatChip(title: "En 1 año", value: money(savings.projected(at: year, now: now)), symbol: "calendar", tint: .purple)
                    StatChip(title: day(marks.mid), value: money(savings.projected(at: marks.mid, now: now)), symbol: "circle.lefthalf.filled", tint: .orange)
                    StatChip(title: day(marks.end), value: money(savings.projected(at: marks.end, now: now)), symbol: "flag.fill", tint: .green)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    // MARK: Metas

    private var goalsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Planes de ahorro").font(.headline)
                Spacer()
                Button {
                    let inSix = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
                    goalDraft = SavingsGoal(name: "", target: 0, deadline: inSix)
                } label: { Label("Nueva meta", systemImage: "plus") }
                .buttonStyle(.bordered)
                .font(.caption.weight(.semibold))
            }
            if savings.goals.isEmpty {
                Text("Pon una meta y una fecha; te digo cuánto apartar por día, semana, quincena, mes, bimestre o trimestre.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(savings.goals) { goal in
                goalRow(goal)
                if goal.id != savings.goals.last?.id { Divider() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }

    private func goalRow(_ goal: SavingsGoal) -> some View {
        let balance = savings.balance()
        let progress = goal.target > 0 ? min(1, max(0, balance / goal.target)) : 0
        let plan = savings.plan(for: goal)
        let arrival = savings.arrival(goal.target)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(goal.name.isEmpty ? "Mi meta" : goal.name).font(.subheadline.weight(.bold))
                Spacer()
                Menu {
                    Button("Editar") { goalDraft = goal }
                    Button("Eliminar", role: .destructive) { store.data.savings.goals.removeAll { $0.id == goal.id } }
                } label: { Image(systemName: "ellipsis.circle") }
            }
            ProgressView(value: progress).tint(.green)
            Text("\(money(balance)) de \(money(goal.target)) · para el \(goal.deadline.formatted(.dateTime.day().month(.abbreviated).year()))")
                .font(.caption)
                .foregroundStyle(.secondary)
            if plan.isEmpty {
                Label("¡Meta alcanzada!", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                ForEach(plan) { step in
                    HStack {
                        Text(step.title).font(.subheadline)
                        Spacer()
                        Text(money(step.amount)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        Text("× \(step.times)").font(.caption).foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
                    }
                }
                Group {
                    if let arrival, arrival <= goal.deadline {
                        Label("A tu ritmo actual sí llegas a tiempo.", systemImage: "hand.thumbsup.fill").foregroundStyle(.green)
                    } else if let arrival {
                        Label("A tu ritmo actual llegarías el \(arrival.formatted(.dateTime.day().month(.abbreviated).year())).",
                              systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    } else {
                        Label("Aún no hay ritmo de ahorro para estimar la llegada.", systemImage: "info.circle").foregroundStyle(.secondary)
                    }
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    // MARK: Movimientos

    private var historyCard: some View {
        let all = savings.entries.sorted { $0.date > $1.date }
        let shown = showAll ? all : Array(all.prefix(8))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Movimientos").font(.headline)
            if all.isEmpty {
                Text("Todavía no hay movimientos.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shown) { e in
                HStack(spacing: 10) {
                    Image(systemName: e.account.symbol).foregroundStyle(Color(hex: e.account.colorHex)).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.note.isEmpty ? (e.amount < 0 ? "Retiro" : "Ingreso") : e.note)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text("\(e.account.label) · \(e.date.formatted(.dateTime.day().month(.abbreviated).year()))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(money(e.amount))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(e.amount < 0 ? Color.red : Color.green)
                    Menu {
                        Button("Eliminar", role: .destructive) { store.data.savings.entries.removeAll { $0.id == e.id } }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 24, height: 24)
                    }
                }
            }
            if all.count > 8 {
                Button(showAll ? "Ver menos" : "Ver todos (\(all.count))") { showAll.toggle() }
                    .font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel(st.surface)
    }
}

// MARK: - Hojas

struct SavingsEntrySheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let account: SavingsAccount
    let isWithdrawal: Bool

    @State private var amountText = ""
    @State private var note = ""
    @State private var date = Date()

    private var amount: Double { EditSubscriptionView.parse(amountText) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Cantidad", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.title.weight(.semibold))
                TextField("Nota (opcional)", text: $note)
                DatePicker("Fecha", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            .navigationTitle("\(isWithdrawal ? "Retirar" : "Agregar") · \(account.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.data.savings.entries.append(
                            SavingsEntry(date: date, amount: isWithdrawal ? -amount : amount, account: account, note: note))
                        dismiss()
                    }
                    .disabled(amount <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct GoalSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var goal: SavingsGoal
    @State private var targetText: String

    init(goal: SavingsGoal) {
        _goal = State(initialValue: goal)
        _targetText = State(initialValue: goal.target > 0 ? EditSubscriptionView.format(goal.target) : "")
    }

    private var target: Double { EditSubscriptionView.parse(targetText) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("¿Para qué? (ej. vacaciones)", text: $goal.name)
                TextField("Meta", text: $targetText)
                    .keyboardType(.decimalPad)
                    .font(.title2.weight(.semibold))
                DatePicker("Fecha límite", selection: $goal.deadline, in: Date()..., displayedComponents: .date)
            }
            .navigationTitle("Plan de ahorro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        var g = goal
                        g.target = target
                        if let i = store.data.savings.goals.firstIndex(where: { $0.id == g.id }) {
                            store.data.savings.goals[i] = g
                        } else {
                            store.data.savings.goals.append(g)
                        }
                        dismiss()
                    }
                    .disabled(target <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
