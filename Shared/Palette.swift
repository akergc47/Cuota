import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0x7C5CFF
        let r, g, b, a: Double
        if s.count == 8 {
            r = Double((v >> 24) & 0xFF) / 255
            g = Double((v >> 16) & 0xFF) / 255
            b = Double((v >> 8) & 0xFF) / 255
            a = Double(v & 0xFF) / 255
        } else {
            r = Double((v >> 16) & 0xFF) / 255
            g = Double((v >> 8) & 0xFF) / 255
            b = Double(v & 0xFF) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// "#RRGGBB" del color (para guardarlo en el archivo).
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let clamp: (CGFloat) -> Int = { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }
}

enum Palette {
    static func components(_ hex: String) -> (Double, Double, Double) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 8 { s = String(s.prefix(6)) }
        let v = UInt64(s, radix: 16) ?? 0
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func luminance(_ hex: String) -> Double {
        let (r, g, b) = components(hex)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static func isLight(_ hex: String) -> Bool { luminance(hex) > 0.62 }

    static func textColor(on hex: String) -> Color { isLight(hex) ? Color.black.opacity(0.85) : .white }

    /// Aclara (+) u oscurece (−) un color. `amount` va de −1 a 1.
    static func shade(_ hex: String, _ amount: Double) -> Color {
        let ui = UIColor(Color(hex: hex))
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let nb = min(max(b + CGFloat(amount), 0), 1)
        let ns = amount > 0 ? max(s - CGFloat(amount) * 0.4, 0) : min(s + CGFloat(-amount) * 0.15, 1)
        return Color(uiColor: UIColor(hue: h, saturation: ns, brightness: nb, alpha: a))
    }

    /// Variación de tono para los degradados “vivos”.
    static func hueShift(_ hex: String, _ degrees: Double) -> Color {
        let ui = UIColor(Color(hex: hex))
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        var nh = h + CGFloat(degrees / 360)
        if nh > 1 { nh -= 1 }
        if nh < 0 { nh += 1 }
        return Color(uiColor: UIColor(hue: nh, saturation: s, brightness: b, alpha: a))
    }

    static func gradient(_ hex: String) -> LinearGradient {
        // Degradado discreto del mismo color, como las tarjetas de Wallet.
        LinearGradient(colors: [shade(hex, 0.06), Color(hex: hex), shade(hex, -0.08)],
                       startPoint: .top, endPoint: .bottom)
    }

    static func monogram(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else { return "?" }
        let words = trimmed.split(separator: " ").filter { !$0.isEmpty }
        if trimmed.hasSuffix("+") && words.count == 1 { return String(first).uppercased() + "+" }
        if words.count >= 2, let second = words[1].first, second.isLetter || second.isNumber {
            return (String(first) + String(second)).uppercased()
        }
        return String(first).uppercased()
    }

    /// Colores sugeridos en el selector.
    static let swatches: [String] = [
        "#7C5CFF", "#5B5BD6", "#3E63DD", "#0091FF", "#05A2C2", "#12A594", "#30A46C", "#46A758",
        "#FFB224", "#F76808", "#E54D2E", "#E5484D", "#D6409F", "#E93D82", "#8E4EC6", "#AD7F58",
        "#1DB954", "#E50914", "#113CCF", "#00A8E1", "#FF0033", "#000000", "#4A4A4A", "#8B8D98"
    ]

    static let accents: [String] = [
        "#007AFF", "#7C5CFF", "#30D158", "#FF9F0A", "#FF375F", "#BF5AF2", "#64D2FF", "#FFD60A", "#AC8E68"
    ]
}

/// Ícono de un servicio: foto propia, emoji, símbolo o iniciales sobre su color.
struct ServiceIconView: View {
    let sub: Subscription
    var size: CGFloat = 40

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        ZStack {
            shape.fill(Palette.gradient(sub.colorHex))
            content
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
    }

    @ViewBuilder private var content: some View {
        if let data = sub.iconImageData, let img = UIImage(data: data) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
        } else if !sub.iconEmoji.isEmpty {
            Text(sub.iconEmoji)
                .font(.system(size: size * 0.55))
        } else if !sub.iconSymbol.isEmpty {
            Image(systemName: sub.iconSymbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(Palette.textColor(on: sub.colorHex))
        } else {
            let mono = Palette.monogram(sub.name)
            Text(mono)
                .font(.system(size: size * (mono.count > 1 ? 0.36 : 0.48), weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.textColor(on: sub.colorHex))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(size * 0.08)
        }
    }
}
