import SwiftUI

/// Pestañas en el orden en que aparecen en la barra.
enum AppTab: Int, CaseIterable {
    case expenses, studio, calendar, stats, savings, settings

    var label: String {
        switch self {
        case .expenses: return "Gastos"
        case .studio: return "Estudio"
        case .calendar: return "Calendario"
        case .stats: return "Estadísticas"
        case .savings: return "Ahorro"
        case .settings: return "Configuración"
        }
    }

    func symbol(selected: Bool) -> String {
        switch self {
        case .expenses: return selected ? "wallet.pass.fill" : "wallet.pass"
        case .studio: return selected ? "paintbrush.pointed.fill" : "paintbrush.pointed"
        case .calendar: return "calendar"
        case .stats: return selected ? "chart.pie.fill" : "chart.pie"
        case .savings: return selected ? "banknote.fill" : "banknote"
        case .settings: return selected ? "gearshape.fill" : "gearshape"
        }
    }
}

/// Barra flotante: cápsula con las secciones y un botón redondo aparte para Configuración.
struct FloatingTabBar: View {
    @Binding var tab: AppTab

    private let barColor = Color(red: 0.149, green: 0.153, blue: 0.161)

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases.filter { $0 != .settings }, id: \.self) { item in
                    button(item)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(5)
            .frame(height: 64)
            .background(barColor, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.7))

            button(.settings)
                .frame(width: 64, height: 64)
                .background(barColor, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.7))
        }
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        // Leve oscurecido detrás de la barra.
        .background(alignment: .bottom) {
            LinearGradient(colors: [.clear, Color.black.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                .frame(height: 110)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
    }

    private func button(_ item: AppTab) -> some View {
        let selected = tab == item
        return Button {
            tab = item
        } label: {
            Image(systemName: item.symbol(selected: selected))
                .font(.system(size: 23, weight: selected ? .semibold : .regular))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(selected && item != .settings ? 0.14 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// Deja libre el espacio de la barra flotante al final de una pantalla con scroll.
    func tabBarSpace() -> some View {
        safeAreaInset(edge: .bottom) { Color.clear.frame(height: 76) }
    }
}
