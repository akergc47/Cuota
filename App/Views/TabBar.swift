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

/// Barra de pestañas con el aspecto del sistema.
/// En iOS 26 es la cápsula flotante de Liquid Glass (Configuración va aparte, en un círculo);
/// en versiones anteriores es la barra clásica de ancho completo.
struct FloatingTabBar: View {
    @Binding var tab: AppTab

    private var sections: [AppTab] { AppTab.allCases.filter { $0 != .settings } }

    @ViewBuilder var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    HStack(spacing: 0) {
                        ForEach(sections, id: \.self) { item in
                            item26(item).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(4)
                    .frame(height: 62)
                    .glassEffect(.regular.interactive(), in: Capsule())

                    settings26
                        .frame(width: 62, height: 62)
                        .glassEffect(.regular.interactive(), in: Circle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 2)
        } else {
            classic
        }
        #else
        classic
        #endif
    }

    // MARK: iOS 26

    private func item26(_ item: AppTab) -> some View {
        let selected = tab == item
        return Button { tab = item } label: {
            VStack(spacing: 2) {
                Image(systemName: item.symbol(selected: true))
                    .font(.system(size: 19, weight: .medium))
                    .frame(height: 24)
                Text(item.label)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(selected ? Color.primary.opacity(0.08) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var settings26: some View {
        let selected = tab == .settings
        return Button { tab = .settings } label: {
            Image(systemName: AppTab.settings.symbol(selected: true))
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppTab.settings.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: iOS 17 y 18

    private var classic: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { item in
                let selected = tab == item
                Button { tab = item } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol(selected: true))
                            .font(.system(size: 20, weight: .regular))
                            .frame(height: 26)
                        Text(item == .settings ? "Ajustes" : item.label)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.systemGray)))
                    .frame(maxWidth: .infinity)
                    .frame(height: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.bar)
                .overlay(alignment: .top) { Divider() }
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

extension View {
    /// Deja libre el espacio de la barra de pestañas al final de una pantalla con scroll.
    func tabBarSpace() -> some View {
        safeAreaInset(edge: .bottom) { Color.clear.frame(height: TabBarMetrics.height) }
    }
}

enum TabBarMetrics {
    static var height: CGFloat {
        if #available(iOS 26.0, *) { return 72 }
        return 49
    }
}
