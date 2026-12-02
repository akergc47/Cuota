import SwiftUI

// MARK: - Fondos

struct ThemeBackground: View {
    let theme: BackgroundTheme

    var body: some View {
        Group {
            switch theme {
            case .system:
                Color(.systemGroupedBackground)
            case .mesh:
                AnimatedMeshBackground(hexes: theme.hexes)
            default:
                LinearGradient(colors: theme.hexes.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }
}

struct AnimatedMeshBackground: View {
    let hexes: [String]

    var body: some View { content }

    private var content: some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *) {
            return AnyView(
                TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { ctx in
                    MeshView(t: ctx.date.timeIntervalSinceReferenceDate, hexes: hexes)
                }
            )
        }
        #endif
        return AnyView(
            LinearGradient(colors: hexes.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

#if compiler(>=6.0)
@available(iOS 18.0, *)
private struct MeshView: View {
    let t: Double
    let hexes: [String]

    var body: some View {
        let x = Float(0.5 + 0.2 * sin(t * 0.45))
        let y = Float(0.5 + 0.2 * cos(t * 0.37))
        let c = hexes.map { Color(hex: $0) }
        let a = c.count > 0 ? c[0] : .purple
        let b = c.count > 1 ? c[1] : .blue
        let d = c.count > 2 ? c[2] : .pink
        MeshGradient(width: 3, height: 3, points: [
            SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(0, 0.5), SIMD2<Float>(x, y), SIMD2<Float>(1, 0.5),
            SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1)
        ], colors: [a, b, a, d, b, a, b, d, b])
    }
}
#endif

// MARK: - Superficies de tarjeta: Sólido, Degradado y Liquid Glass

struct SurfaceModifier: ViewModifier {
    let hex: String
    let style: SurfaceStyle
    var cornerRadius: CGFloat = 22
    var tinted: Bool = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch style {
        case .solid:
            let fill = tinted ? AnyShapeStyle(Color(hex: hex)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground))
            return AnyView(content.background(fill, in: shape))
        case .gradient:
            let neutral = LinearGradient(colors: [Color(.secondarySystemGroupedBackground), Color(.tertiarySystemGroupedBackground)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
            let fill = tinted ? AnyShapeStyle(Palette.gradient(hex)) : AnyShapeStyle(neutral)
            return AnyView(content.background(fill, in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(tinted ? 0.18 : 0.06), lineWidth: 0.7)))
        case .glass:
            return AnyView(content.modifier(GlassModifier(cornerRadius: cornerRadius, tint: tinted ? Color(hex: hex) : nil)))
        }
    }
}

struct GlassModifier: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return AnyView(content.glassEffect(Glass.regular.tint(tint?.opacity(0.5)), in: shape))
        }
        #endif
        let tintFill = tint.map { AnyShapeStyle($0.opacity(0.28)) } ?? AnyShapeStyle(Color.clear)
        return AnyView(content
            .background(tintFill, in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 0.7)))
    }
}

extension View {
    func surface(_ hex: String, _ style: SurfaceStyle, radius: CGFloat = 22, tinted: Bool = true) -> some View {
        modifier(SurfaceModifier(hex: hex, style: style, cornerRadius: radius, tinted: tinted))
    }

    /// Tarjeta neutra (contenedores de listas y secciones).
    func panel(_ style: SurfaceStyle, radius: CGFloat = 20) -> some View {
        modifier(SurfaceModifier(hex: "#888888", style: style, cornerRadius: radius, tinted: false))
    }
}

/// Color de texto adecuado sobre una tarjeta teñida.
func cardForeground(_ hex: String, _ style: SurfaceStyle) -> Color {
    style == .glass ? Color.primary : Palette.textColor(on: hex)
}

// MARK: - Piezas reutilizables

struct SectionTitle: View {
    let title: String
    var symbol: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.subheadline.weight(.semibold)) }
            Text(title).font(.title3.weight(.bold))
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct StatChip: View {
    let title: String
    let value: String
    let symbol: String
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
            .padding(.bottom, 90)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct DueBadge: View {
    let sub: Subscription
    var compact = false

    var body: some View {
        if let due = Billing.due(sub) {
            let paid = Billing.isPaid(sub, on: due.date)
            let days = Billing.daysUntil(due.date)
            let text: String = {
                if paid { return "Pagado" }
                if due.overdue { return "Vencido" }
                if sub.trialIsRunning { return "Prueba · \(Fmt.relativeDay(due.date))" }
                return compact ? Fmt.relativeDay(due.date) : "\(Fmt.relativeDay(due.date)) · \(Fmt.shortDate(due.date))"
            }()
            let color: Color = paid ? .green : (due.overdue ? .red : (days <= 3 ? .orange : .secondary))
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
        } else if sub.status == .cancelled {
            Text("Cancelada").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        } else if sub.status == .paused {
            Text("En pausa").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        } else {
            Text("Pagado").font(.caption.weight(.semibold)).foregroundStyle(.green)
        }
    }
}
