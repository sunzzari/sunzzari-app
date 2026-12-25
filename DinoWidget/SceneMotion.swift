import SwiftUI

enum ParticleKind: String {
    case hearts, steam, glow, stars, snow, bubbles
}

struct Particle: Identifiable {
    let id: Int
    let kind: ParticleKind
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let delay: Double
}

struct SceneMotion {
    struct Effect {
        let kind: ParticleKind
        let x: CGFloat
        let y: CGFloat
        let scale: CGFloat
    }

    static let defaultHearts = Effect(kind: .hearts, x: 0.5, y: 0.2, scale: 1)
    let effects: [Effect]

    // "steam 0.24 0.57 1; hearts 0.5 0.2"
    init(_ text: String) {
        effects = text.split(separator: ";").compactMap { part in
            let words = part.split(separator: " ")
            guard words.count >= 3, let kind = ParticleKind(rawValue: words[0].lowercased()),
                  let x = Double(words[1]), let y = Double(words[2]) else { return nil }
            return Effect(kind: kind, x: x, y: y, scale: words.count > 3 ? Double(words[3]) ?? 1 : 1)
        }
    }

    func particles(tapped: Bool) -> [Particle] {
        let hearts = effects.filter { $0.kind == .hearts }
        let scene = effects.filter { $0.kind != .hearts }
        let shownHearts = hearts.isEmpty ? [Self.defaultHearts] : hearts
        let shown = scene.isEmpty ? shownHearts : tapped ? scene + shownHearts : scene
        return shown.flatMap(Self.expand).enumerated().map { index, p in
            Particle(id: index, kind: p.kind, x: p.x, y: p.y, width: p.width, height: p.height, delay: p.delay)
        }
    }

    private static func expand(_ e: Effect) -> [Particle] {
        func make(_ dx: CGFloat, _ dy: CGFloat, _ w: CGFloat, _ h: CGFloat, _ delay: Double) -> Particle {
            Particle(id: 0, kind: e.kind, x: e.x + dx, y: e.y + dy, width: w * e.scale, height: h * e.scale, delay: delay)
        }
        switch e.kind {
        case .hearts:
            return [make(-0.12, 0.07, 0.09, 0.085, 0), make(0, 0.04, 0.09, 0.085, 0.15), make(0.10, 0.08, 0.09, 0.085, 0.3)]
        case .steam:
            return (0..<3).map { make((CGFloat($0) - 1) * 0.035 * e.scale, -0.04, 0.05, 0.13, Double($0) * 0.18) }
        case .glow:
            return [make(0, 0, 0.34, 0.34, 0)]
        case .stars:
            let spots: [(CGFloat, CGFloat)] = [(-0.3, 0.02), (-0.2, -0.06), (-0.08, 0.05), (0.06, -0.05), (0.2, 0.03), (0.32, -0.03)]
            return spots.enumerated().map { make($1.0 * e.scale, $1.1 * e.scale, 0.03, 0.03, Double($0) * 0.14) }
        case .snow:
            return (0..<14).map { i in
                Particle(id: 0, kind: .snow, x: CGFloat(i) * 0.071 + 0.04, y: CGFloat(i * 37 % 60) / 100 + 0.08,
                         width: 0.024, height: 0.024, delay: Double(i % 4) * 0.12)
            }
        case .bubbles:
            return [make(-0.10, 0.10, 0.04, 0.04, 0), make(0, 0, 0.04, 0.04, 0.15), make(0.08, 0.08, 0.04, 0.04, 0.3), make(0.16, 0.02, 0.04, 0.04, 0.45)]
        }
    }
}

struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 24 * rect.width, y: rect.minY + y / 22 * rect.height)
        }
        var path = Path()
        path.move(to: p(12, 21))
        path.addCurve(to: p(1, 6.5), control1: p(4, 14), control2: p(1, 10.5))
        path.addCurve(to: p(6.5, 1), control1: p(1, 3), control2: p(3.6, 1))
        path.addCurve(to: p(12, 4.5), control1: p(9, 1), control2: p(11, 2.5))
        path.addCurve(to: p(17.5, 1), control1: p(13, 2.5), control2: p(15, 1))
        path.addCurve(to: p(23, 6.5), control1: p(20.4, 1), control2: p(23, 3))
        path.addCurve(to: p(12, 21), control1: p(23, 10.5), control2: p(20, 14))
        path.closeSubpath()
        return path
    }
}

struct WispShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0.5, 1))
        path.addCurve(to: p(0.5, 0.5), control1: p(0.1, 0.85), control2: p(0.1, 0.65))
        path.addCurve(to: p(0.5, 0), control1: p(0.9, 0.35), control2: p(0.9, 0.15))
        return path
    }
}

struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 0..<8 {
            let radius = i.isMultiple(of: 2) ? 0.5 : 0.14
            let angle = Double(i) * .pi / 4 - .pi / 2
            let point = CGPoint(x: rect.midX + cos(angle) * radius * rect.width, y: rect.midY + sin(angle) * radius * rect.height)
            i == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

struct ParticleView: View {
    let particle: Particle
    let side: CGFloat

    var body: some View {
        shape
            .frame(width: particle.width * side, height: particle.height * side)
            .position(x: particle.x * side, y: particle.y * side)
            .transition(transition)
    }

    @ViewBuilder private var shape: some View {
        switch particle.kind {
        case .hearts:
            HeartShape().fill(Color(red: 0.91, green: 0.35, blue: 0.44))
                .overlay(HeartShape().stroke(Color(red: 0.29, green: 0.16, blue: 0.07), lineWidth: 1.8))
        case .steam:
            WispShape()
                .stroke(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.6), .white.opacity(0)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: side * 0.016, lineCap: .round))
                .blur(radius: side * 0.004)
        case .glow:
            Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.91, blue: 0.66).opacity(0.75), Color(red: 1, green: 0.85, blue: 0.47).opacity(0.25), .clear],
                                         center: .center, startRadius: 0, endRadius: particle.width * side / 2))
        case .stars:
            SparkleShape().fill(Color(red: 1, green: 0.96, blue: 0.81))
        case .snow:
            Circle().fill(.white)
        case .bubbles:
            Circle().stroke(.white, lineWidth: 1.5)
        }
    }

    private var transition: AnyTransition {
        let h = particle.height * side
        let easing = Animation.easeOut(duration: 1.3).delay(particle.delay)
        func step(_ y: CGFloat, _ scale: CGFloat) -> AnyTransition {
            .opacity.combined(with: .scale(scale: scale)).combined(with: .offset(y: y)).animation(easing)
        }
        switch particle.kind {
        case .hearts, .bubbles: return .asymmetric(insertion: step(h * 1.2, 0.5), removal: step(-h * 1.6, 1.1))
        case .steam:            return .asymmetric(insertion: step(h * 0.4, 0.6), removal: step(-h * 0.6, 1.4))
        case .snow:             return .asymmetric(insertion: step(-side * 0.3, 1), removal: step(side * 0.3, 1))
        case .glow, .stars:     return .asymmetric(insertion: step(0, 0.4), removal: step(0, 1.2))
        }
    }
}
