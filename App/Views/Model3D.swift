import SwiftUI
import SceneKit
import UIKit

// MARK: - Figuras 3D de las tarjetas

enum Model3DKind: String, CaseIterable, Identifiable {
    case auto, none, logo, ipad, iphone, laptop, tv, gas, house, bulb, water, wifi, gamepad, music, car, cloud, play, gym
    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Automática"
        case .none: return "Sin 3D"
        case .logo: return "Mi logo"
        case .ipad: return "iPad"
        case .iphone: return "Celular"
        case .laptop: return "Laptop"
        case .tv: return "Televisión"
        case .gas: return "Gasolina"
        case .house: return "Casa"
        case .bulb: return "Luz"
        case .water: return "Agua"
        case .wifi: return "Internet"
        case .gamepad: return "Juegos"
        case .music: return "Música"
        case .car: return "Auto"
        case .cloud: return "Nube"
        case .play: return "Streaming"
        case .gym: return "Gimnasio"
        }
    }

    /// La figura que se muestra de verdad (resuelve "Automática" por nombre y categoría).
    static func resolve(_ sub: Subscription) -> Model3DKind {
        let chosen = Model3DKind(rawValue: sub.model3D) ?? .auto
        if chosen != .auto { return chosen }
        if sub.iconImageData != nil { return .logo }
        let name = sub.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let words: [(Model3DKind, [String])] = [
            (.ipad, ["ipad", "tablet"]),
            (.iphone, ["iphone", "celular", "telcel", "telefono", "movistar", "at&t"]),
            (.laptop, ["laptop", "macbook", "computadora"]),
            (.gas, ["gasolina", "gas ", "combustible", "diesel"]),
            (.bulb, ["luz", "cfe", "electric"]),
            (.water, ["agua", "simas"]),
            (.wifi, ["internet", "wifi", "izzi", "telmex", "totalplay", "starlink"]),
            (.car, ["carro", "auto ", "mustang", "seguro de auto"]),
            (.house, ["renta", "casa", "hipoteca", "infonavit"]),
            (.gym, ["gym", "gimnasio", "smart fit"]),
            (.gamepad, ["xbox", "playstation", "game pass", "nintendo", "steam"]),
            (.music, ["spotify", "music", "deezer", "tidal"]),
            (.play, ["netflix", "disney", "hbo", "max", "prime video", "youtube", "crunchyroll", "vix", "paramount"]),
            (.cloud, ["icloud", "drive", "dropbox"])
        ]
        for (kind, keys) in words where keys.contains(where: { (name + " ").contains($0) }) { return kind }
        switch sub.category {
        case .streaming: return .play
        case .music: return .music
        case .gaming: return .gamepad
        case .cloud: return .cloud
        case .fitness: return .gym
        case .home: return .house
        case .utilities: return .bulb
        case .phone: return .iphone
        case .transport: return .car
        default: return .logo
        }
    }
}

// MARK: - Construcción de las escenas

private enum Builder {
    static func material(_ contents: Any, metal: CGFloat = 0.15, rough: CGFloat = 0.35) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = contents
        m.metalness.contents = metal
        m.roughness.contents = rough
        return m
    }

    static func node(_ geometry: SCNGeometry, _ material: SCNMaterial, _ x: Float = 0, _ y: Float = 0, _ z: Float = 0) -> SCNNode {
        geometry.materials = [material]
        let n = SCNNode(geometry: geometry)
        n.position = SCNVector3(x, y, z)
        return n
    }

    static func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ r: CGFloat) -> SCNBox {
        SCNBox(width: w, height: h, length: d, chamferRadius: r)
    }

    /// Forma plana extruida (para corazones, nubes, triángulos...).
    static func shape(_ path: UIBezierPath, depth: CGFloat) -> SCNShape {
        path.flatness = 0.005
        let s = SCNShape(path: path, extrusionDepth: depth)
        s.chamferRadius = min(0.05, depth / 3)
        return s
    }

    static func screen(_ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ hex: String) -> SCNPlane {
        let p = SCNPlane(width: w, height: h)
        p.cornerRadius = radius
        let size = CGSize(width: 256, height: 256 * h / w)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(Color(hex: hex)).cgColor, UIColor(red: 0.08, green: 0.06, blue: 0.22, alpha: 1).cgColor]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
        }
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        p.materials = [m]
        return p
    }

    static func model(_ kind: Model3DKind, sub: Subscription) -> SCNNode {
        let root = SCNNode()
        let color = UIColor(Color(hex: sub.colorHex))
        let white = material(UIColor(white: 0.95, alpha: 1))
        let dark = material(UIColor(white: 0.12, alpha: 1), metal: 0.5)
        let silver = material(UIColor(white: 0.78, alpha: 1), metal: 0.8, rough: 0.3)
        let tint = material(color)
        func add(_ g: SCNGeometry, _ m: SCNMaterial, _ x: Float = 0, _ y: Float = 0, _ z: Float = 0) -> SCNNode {
            let n = node(g, m, x, y, z)
            root.addChildNode(n)
            return n
        }
        func addScreen(_ p: SCNPlane, _ x: Float, _ y: Float, _ z: Float) {
            let n = SCNNode(geometry: p)
            n.position = SCNVector3(x, y, z)
            root.addChildNode(n)
        }

        switch kind {
        case .ipad:
            _ = add(box(1.55, 2.1, 0.12, 0.06), silver)
            _ = add(box(1.48, 2.03, 0.02, 0.01), dark, 0, 0, 0.06)
            addScreen(screen(1.34, 1.87, 0.06, sub.colorHex), 0, 0, 0.0715)
        case .iphone:
            _ = add(box(1.05, 2.15, 0.16, 0.08), dark)
            addScreen(screen(0.95, 2.04, 0.14, sub.colorHex), 0, 0, 0.0815)
            _ = add(SCNCapsule(capRadius: 0.05, height: 0.34), dark, 0, 0.9, 0.09).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        case .laptop:
            _ = add(box(2.1, 1.35, 0.08, 0.04), silver, 0, 0.35, -0.45)
            addScreen(screen(1.95, 1.2, 0.04, sub.colorHex), 0, 0.35, -0.408)
            _ = add(box(2.3, 0.1, 1.2, 0.05), silver, 0, -0.38, 0.12)
            _ = add(box(1.9, 0.02, 0.7, 0.01), dark, 0, -0.32, 0.02)
        case .tv:
            _ = add(box(2.3, 1.4, 0.14, 0.06), dark, 0, 0.2, 0)
            addScreen(screen(2.16, 1.26, 0.03, sub.colorHex), 0, 0.2, 0.072)
            _ = add(box(0.16, 0.4, 0.1, 0.02), silver, 0, -0.65, 0)
            _ = add(box(0.9, 0.08, 0.5, 0.04), silver, 0, -0.87, 0)
        case .gas:
            let red = material(UIColor.systemRed)
            _ = add(box(1.15, 1.9, 0.75, 0.14), red, -0.15, 0, 0)
            _ = add(box(0.82, 0.55, 0.04, 0.05), dark, -0.15, 0.45, 0.39)
            _ = add(box(1.4, 0.18, 0.9, 0.05), dark, -0.15, -1.02, 0)
            _ = add(SCNTorus(ringRadius: 0.42, pipeRadius: 0.07), dark, 0.55, 0.05, 0).eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            _ = add(box(0.2, 0.55, 0.24, 0.08), silver, 0.97, 0.35, 0)
        case .house:
            _ = add(box(1.6, 1.15, 1.1, 0.04), white, 0, -0.4, 0)
            let roof = UIBezierPath()
            roof.move(to: CGPoint(x: -1.05, y: 0))
            roof.addLine(to: CGPoint(x: 0, y: 0.8))
            roof.addLine(to: CGPoint(x: 1.05, y: 0))
            roof.close()
            _ = add(shape(roof, depth: 1.25), tint, 0, 0.16, 0)
            _ = add(box(0.38, 0.62, 0.05, 0.03), tint, 0, -0.66, 0.56)
            _ = add(box(0.3, 0.3, 0.05, 0.02), material(UIColor.systemYellow), -0.5, -0.3, 0.56)
            _ = add(box(0.3, 0.3, 0.05, 0.02), material(UIColor.systemYellow), 0.5, -0.3, 0.56)
        case .bulb:
            let glass = material(UIColor.systemYellow, metal: 0.05, rough: 0.15)
            glass.emission.contents = UIColor(red: 0.55, green: 0.4, blue: 0.02, alpha: 1)
            _ = add(SCNSphere(radius: 0.72), glass, 0, 0.35, 0)
            _ = add(SCNCylinder(radius: 0.34, height: 0.5), silver, 0, -0.55, 0)
            for i in 0..<3 {
                _ = add(SCNTorus(ringRadius: 0.34, pipeRadius: 0.045), silver, 0, -0.4 - Float(i) * 0.16, 0)
            }
            _ = add(SCNSphere(radius: 0.17), dark, 0, -0.82, 0)
        case .water:
            let drop = UIBezierPath()
            drop.move(to: CGPoint(x: 0, y: 1.15))
            drop.addCurve(to: CGPoint(x: 0.78, y: -0.3), controlPoint1: CGPoint(x: 0.25, y: 0.65), controlPoint2: CGPoint(x: 0.78, y: 0.2))
            drop.addCurve(to: CGPoint(x: 0, y: -1.05), controlPoint1: CGPoint(x: 0.78, y: -0.75), controlPoint2: CGPoint(x: 0.43, y: -1.05))
            drop.addCurve(to: CGPoint(x: -0.78, y: -0.3), controlPoint1: CGPoint(x: -0.43, y: -1.05), controlPoint2: CGPoint(x: -0.78, y: -0.75))
            drop.addCurve(to: CGPoint(x: 0, y: 1.15), controlPoint1: CGPoint(x: -0.78, y: 0.2), controlPoint2: CGPoint(x: -0.25, y: 0.65))
            drop.close()
            _ = add(shape(drop, depth: 0.45), material(UIColor.systemBlue, rough: 0.1))
        case .wifi:
            _ = add(box(1.9, 0.45, 0.9, 0.12), white, 0, -0.65, 0)
            _ = add(SCNCylinder(radius: 0.06, height: 1.2), dark, -0.7, 0.1, -0.2)
            _ = add(SCNCylinder(radius: 0.06, height: 1.2), dark, 0.7, 0.1, -0.2)
            for (i, r) in [CGFloat(0.22), 0.42, 0.62].enumerated() {
                let arc = UIBezierPath()
                arc.addArc(withCenter: .zero, radius: r + 0.06, startAngle: .pi * 0.25, endAngle: .pi * 0.75, clockwise: true)
                arc.addArc(withCenter: .zero, radius: r - 0.04, startAngle: .pi * 0.75, endAngle: .pi * 0.25, clockwise: false)
                arc.close()
                _ = add(shape(arc, depth: 0.12), tint, 0, 0.1 + Float(i) * 0.02, 0.1)
            }
            _ = add(SCNSphere(radius: 0.1), tint, 0, 0.1, 0.1)
        case .gamepad:
            _ = add(box(2.1, 1.05, 0.45, 0.22), tint)
            for x in [Float(-0.82), 0.82] {
                let grip = add(SCNCapsule(capRadius: 0.3, height: 1.1), tint, x, -0.4, 0)
                grip.eulerAngles = SCNVector3(0, 0, x < 0 ? -0.45 : 0.45)
            }
            _ = add(box(0.46, 0.15, 0.1, 0.03), dark, -0.55, 0.12, 0.24)
            _ = add(box(0.15, 0.46, 0.1, 0.03), dark, -0.55, 0.12, 0.24)
            for (x, y) in [(Float(0.55), Float(0.3)), (0.73, 0.12), (0.37, 0.12), (0.55, -0.06)] {
                _ = add(SCNSphere(radius: 0.085), white, x, y, 0.23)
            }
        case .music:
            for x in [Float(-0.55), 0.55] {
                let head = add(SCNSphere(radius: 0.34), tint, x, -0.7, 0)
                head.scale = SCNVector3(1.15, 0.85, 0.8)
                _ = add(box(0.13, 1.6, 0.13, 0.04), tint, x + 0.32, 0.1, 0)
            }
            _ = add(box(1.24, 0.3, 0.16, 0.05), tint, 0.32, 0.82, 0)
        case .car:
            _ = add(box(2.3, 0.55, 1.05, 0.22), tint, 0, -0.15, 0)
            _ = add(box(1.25, 0.55, 0.95, 0.24), tint, -0.1, 0.3, 0)
            _ = add(box(0.5, 0.3, 0.97, 0.06), material(UIColor(white: 0.2, alpha: 1), metal: 0.8, rough: 0.1), -0.4, 0.34, 0)
            _ = add(box(0.45, 0.3, 0.97, 0.06), material(UIColor(white: 0.2, alpha: 1), metal: 0.8, rough: 0.1), 0.18, 0.34, 0)
            for x in [Float(-0.7), 0.72] {
                for z in [Float(-0.52), 0.52] {
                    _ = add(SCNCylinder(radius: 0.3, height: 0.2), dark, x, -0.45, z).eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                    _ = add(SCNCylinder(radius: 0.13, height: 0.23), silver, x, -0.45, z).eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                }
            }
        case .cloud:
            for (x, y, r) in [(Float(-0.65), Float(-0.15), CGFloat(0.48)), (0, 0.2, 0.72), (0.66, -0.1, 0.53)] {
                _ = add(SCNSphere(radius: r), white, x, y, 0)
            }
            _ = add(SCNCapsule(capRadius: 0.4, height: 2.1), white, 0, -0.3, 0).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        case .play:
            _ = add(box(2.1, 1.5, 0.35, 0.17), tint)
            let tri = UIBezierPath()
            tri.move(to: CGPoint(x: -0.3, y: 0.42))
            tri.addLine(to: CGPoint(x: 0.45, y: 0))
            tri.addLine(to: CGPoint(x: -0.3, y: -0.42))
            tri.close()
            _ = add(shape(tri, depth: 0.18), white, 0, 0, 0.24)
        case .gym:
            _ = add(SCNCylinder(radius: 0.09, height: 1.6), silver).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            for side in [Float(-1), 1] {
                _ = add(SCNCylinder(radius: 0.65, height: 0.22), dark, side * 0.72, 0, 0).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                _ = add(SCNCylinder(radius: 0.45, height: 0.2), tint, side * 0.96, 0, 0).eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            }
        case .logo, .auto, .none:
            // Bloque 3D con tu imagen (o emoji / iniciales) al frente y atrás.
            let art = logoTexture(sub)
            let face = material(art, metal: 0.05, rough: 0.4)
            let side = material(color, metal: 0.4)
            let cube = box(1.75, 1.75, 0.5, 0.12)
            let n = SCNNode(geometry: cube)
            cube.materials = [face, side, face, side, side, side]
            root.addChildNode(n)
        }
        return root
    }

    static func logoTexture(_ sub: Subscription) -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(Color(hex: sub.colorHex)).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            if let data = sub.iconImageData, let img = UIImage(data: data) {
                img.draw(in: CGRect(origin: .zero, size: size))
                return
            }
            var text = sub.iconEmoji.isEmpty ? Palette.monogram(sub.name) : sub.iconEmoji
            var symbol: UIImage? = nil
            if sub.iconEmoji.isEmpty && !sub.iconSymbol.isEmpty {
                symbol = UIImage(systemName: sub.iconSymbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 230, weight: .semibold))?
                    .withTintColor(.white, renderingMode: .alwaysOriginal)
                text = ""
            }
            if let symbol {
                symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) / 2, y: (size.height - symbol.size.height) / 2))
            } else {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 220, weight: .heavy),
                    .foregroundColor: UIColor.white
                ]
                let s = text as NSString
                let t = s.size(withAttributes: attrs)
                s.draw(at: CGPoint(x: (size.width - t.width) / 2, y: (size.height - t.height) / 2), withAttributes: attrs)
            }
        }
    }

    static func scene(_ kind: Model3DKind, sub: Subscription, spinning: Bool) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        let model = model(kind, sub: sub)
        model.eulerAngles = SCNVector3(0.12, -0.42, 0)
        scene.rootNode.addChildNode(model)

        if spinning {
            let there = SCNAction.rotateTo(x: 0.12, y: 0.42, z: 0, duration: 2.6)
            let back = SCNAction.rotateTo(x: 0.12, y: -0.42, z: 0, duration: 2.6)
            there.timingMode = .easeInEaseOut
            back.timingMode = .easeInEaseOut
            model.runAction(.repeatForever(.sequence([there, back])))
        }

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 34
        camera.position = SCNVector3(0, 0, 4.9)
        scene.rootNode.addChildNode(camera)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 550
        scene.rootNode.addChildNode(ambient)

        for (angles, power) in [(SCNVector3(-0.7, 0.6, 0), CGFloat(900)), (SCNVector3(-0.2, -1.1, 0), CGFloat(350))] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = .directional
            light.light?.intensity = power
            light.eulerAngles = angles
            scene.rootNode.addChildNode(light)
        }
        return scene
    }

    static func key(_ kind: Model3DKind, _ sub: Subscription) -> String {
        "\(kind.rawValue)|\(sub.colorHex)|\(sub.name)|\(sub.iconEmoji)|\(sub.iconSymbol)|\(sub.iconImageData?.hashValue ?? 0)"
    }
}

/// Imagen fija de cada figura (para las tarjetas de los lados).
@MainActor
private enum SnapshotCache {
    static let cache = NSCache<NSString, UIImage>()

    static func image(_ kind: Model3DKind, _ sub: Subscription) -> UIImage {
        let key = Builder.key(kind, sub) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = Builder.scene(kind, sub: sub, spinning: false)
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: 420, height: 420), antialiasingMode: .multisampling4X)
        cache.setObject(image, forKey: key)
        return image
    }
}

private struct SpinningModel: UIViewRepresentable {
    let kind: Model3DKind
    let sub: Subscription

    final class Coordinator { var key = "" }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false
        view.preferredFramesPerSecond = 30
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let key = Builder.key(kind, sub)
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        view.scene = Builder.scene(kind, sub: sub, spinning: true)
    }
}

/// Ícono 3D de una tarjeta. `live` lo hace girar; si no, se usa una imagen fija.
struct Icon3DView: View {
    let sub: Subscription
    var size: CGFloat = 150
    var live = false

    var body: some View {
        let kind = Model3DKind.resolve(sub)
        Group {
            if kind == .none {
                ServiceIconView(sub: sub, size: size * 0.72)
            } else if live {
                SpinningModel(kind: kind, sub: sub)
            } else {
                Image(uiImage: SnapshotCache.image(kind, sub)).resizable().scaledToFit()
            }
        }
        .frame(width: size, height: size)
    }
}

/// Selector de figura 3D dentro de la hoja de ícono.
struct Model3DPicker: View {
    @Binding var sub: Subscription

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Figura 3D de la tarjeta").font(.headline)
            Icon3DView(sub: sub, size: 180, live: true)
                .frame(maxWidth: .infinity)
                .background(Color(hex: sub.colorHex).opacity(0.25), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Model3DKind.allCases) { kind in
                    Button { sub.model3D = kind.rawValue } label: {
                        Text(kind.label)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(sub.model3D == kind.rawValue ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Para tu propio logo (por ejemplo, Torbox): elige “Imagen” arriba, carga el logo desde Fotos y selecciona “Mi logo”.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// Deja en el App Group una imagen de cada figura, porque los widgets no pueden dibujar en 3D.
@MainActor
enum WidgetIcons {
    private static var written: [UUID: String] = [:]

    static func export(_ subs: [Subscription]) {
        // El 3D no se puede dibujar con la app en segundo plano.
        guard UIApplication.shared.applicationState != .background else { return }
        for sub in subs {
            let kind = Model3DKind.resolve(sub)
            let url = SharedStore.iconURL(sub.id)
            if kind == .none {
                try? FileManager.default.removeItem(at: url)
                written[sub.id] = nil
                continue
            }
            let key = Builder.key(kind, sub)
            if written[sub.id] == key { continue }
            let full = SnapshotCache.image(kind, sub)
            let size = CGSize(width: 240, height: 240)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                full.draw(in: CGRect(origin: .zero, size: size))
            }
            if let data = small.pngData(), (try? data.write(to: url, options: [.atomic])) != nil {
                written[sub.id] = key
            }
        }
    }
}
