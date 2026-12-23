import SwiftUI

/// Gastos compartidos: quién te debe, de qué y si ya pagó.
struct SharedView: View {
    @EnvironmentObject var store: AppStore
    var onClose: (() -> Void)? = nil

    struct Item: Identifiable {
        var id: String { sub.id.uuidString + member.id.uuidString }
        let sub: Subscription
        let member: Member
        let period: Date
        var paid: Bool { member.paidPeriods.contains(Billing.dayKey(period)) }
    }

    struct Person: Identifiable {
        var id: String { key }
        let key: String
        let name: String
        var items: [Item]
    }

    private func people(_ ledger: Ledger) -> [Person] {
        var dict: [String: Person] = [:]
        for s in ledger.active where s.isShared {
            guard let period = Billing.currentPeriod(s) else { continue }
            for m in s.members {
                let name = m.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Sin nombre" : m.name.trimmingCharacters(in: .whitespaces)
                let key = Catalog.normalize(name)
                var p = dict[key] ?? Person(key: key, name: name, items: [])
                p.items.append(Item(sub: s, member: m, period: period))
                dict[key] = p
            }
        }
        return dict.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let list = people(ledger)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 8) {
                        StatChip(title: "Te deben ahora", value: Fmt.money(ledger.owedToMe, st.homeCurrency, cents: st.showCents),
                                 symbol: "hourglass", tint: .orange)
                        StatChip(title: "Recuperas al año", value: Fmt.money(ledger.sharedRecoveryPerYear, st.homeCurrency, cents: st.showCents),
                                 symbol: "arrow.down.circle.fill", tint: .green)
                    }
                    if list.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "person.2.circle").font(.system(size: 56)).foregroundStyle(.tint)
                            Text("Nada compartido todavía").font(.title3.weight(.bold))
                            Text("Abre una suscripción, toca Editar y activa “La comparto con otras personas”. Aquí verás cuánto te debe cada quien y podrás enviarles un recordatorio.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        .padding(.top, 40)
                        .padding(.horizontal, 10)
                    } else {
                        ForEach(list) { person in
                            PersonCard(person: person)
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(ThemeBackground(theme: st.background))
            .navigationTitle("Compartidos")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if let onClose { Button("Cerrar", action: onClose) }
                }
            }
            .navigationDestination(for: UUID.self) { id in SubscriptionDetailView(subID: id) }
        }
    }
}

struct PersonCard: View {
    @EnvironmentObject var store: AppStore
    let person: SharedView.Person

    var body: some View {
        let st = store.data.settings
        let ledger = store.ledger
        let pending = person.items.filter { !$0.paid }
        let owed = pending.reduce(0) { $0 + ledger.toHome($1.member.share, $1.sub.currency) }

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(String(person.name.prefix(1)).uppercased())
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color(hex: Palette.swatches[person.key.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Palette.swatches.count]), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.headline)
                    Text(pending.isEmpty ? "Está al corriente 🎉" : "Debe \(Fmt.money(owed, st.homeCurrency, cents: st.showCents))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(pending.isEmpty ? Color.green : Color.orange)
                }
                Spacer()
                if !pending.isEmpty {
                    ShareLink(item: reminderText(pending, owed: owed, st)) {
                        Label("Recordar", systemImage: "paperplane.fill")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                    }
                }
            }
            ForEach(person.items) { item in
                HStack(spacing: 10) {
                    NavigationLink(value: item.sub.id) {
                        HStack(spacing: 10) {
                            ServiceIconView(sub: item.sub, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.sub.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                                Text("Cobro del \(Fmt.shortDate(item.period))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(Fmt.money(item.member.share, item.sub.currency, cents: st.showCents))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Button {
                        store.toggleMemberPaid(subID: item.sub.id, memberID: item.member.id, period: item.period)
                    } label: {
                        Image(systemName: item.paid ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(item.paid ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if pending.count > 1 {
                Button {
                    for item in pending {
                        store.toggleMemberPaid(subID: item.sub.id, memberID: item.member.id, period: item.period)
                    }
                } label: {
                    Label("Marcar todo como pagado", systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .padding(16)
        .panel(st.surface)
    }

    private func reminderText(_ pending: [SharedView.Item], owed: Double, _ st: AppSettings) -> String {
        let lines = pending.map { "• \($0.sub.name): \(Fmt.money($0.member.share, $0.sub.currency)) (cobro del \(Fmt.shortDate($0.period)))" }
        return "Hola \(person.name) 👋 Te paso lo de las suscripciones que compartimos:\n"
            + lines.joined(separator: "\n")
            + "\nTotal: \(Fmt.money(owed, st.homeCurrency)). ¡Gracias!"
    }
}
