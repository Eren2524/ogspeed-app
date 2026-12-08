import SwiftUI

// MARK: - Datenstrom-Animation

/// Leuchtpunkte, die während der Messung durchs Bild ziehen:
/// beim Download nach unten, beim Upload nach oben. Tempo und Menge
/// richten sich nach dem gemessenen Wert.
struct DataFlowView: View {
    var upward: Bool
    var intensity: Double        // 0…1
    var color: Color

    private struct Particle: Identifiable {
        let id = UUID()
        var x: Double
        var delay: Double
        var duration: Double
        var size: Double
        var opacity: Double
    }

    @State private var particles: [Particle] = []
    @State private var animate = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(particles) { p in
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0), color.opacity(p.opacity), color.opacity(0)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: p.size, height: p.size * 7)
                        .position(x: p.x * geo.size.width,
                                  y: animate
                                     ? (upward ? -40 : geo.size.height + 40)
                                     : (upward ? geo.size.height + 40 : -40))
                        .animation(.linear(duration: p.duration).repeatForever(autoreverses: false).delay(p.delay),
                                   value: animate)
                }
            }
            .onAppear {
                build()
                animate = true
            }
            .onChange(of: intensity) { _, _ in build() }
        }
        .allowsHitTesting(false)
    }

    private func build() {
        let count = 14 + Int(intensity * 22)
        let speed = 2.4 - intensity * 1.5
        particles = (0..<count).map { _ in
            Particle(x: Double.random(in: 0.02...0.98),
                     delay: Double.random(in: 0...1.6),
                     duration: Double.random(in: speed...(speed + 1.1)),
                     size: Double.random(in: 1.5...3.5),
                     opacity: Double.random(in: 0.25...0.8))
        }
    }
}

// MARK: - Live-Kurve

/// Zeigt den Verlauf der Messung in Echtzeit
struct LiveTrace: View {
    var values: [Double]
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let pts = values.suffix(70)
            let maxV = max(pts.max() ?? 1, 0.001)
            ZStack {
                if pts.count > 1 {
                    let path = curve(Array(pts), size: geo.size, maxV: maxV)
                    path.fill(LinearGradient(colors: [color.opacity(0.35), .clear],
                                             startPoint: .top, endPoint: .bottom))
                    line(Array(pts), size: geo.size, maxV: maxV)
                        .stroke(LinearGradient(colors: [color, color.opacity(0.5)],
                                               startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .shadow(color: color.opacity(0.8), radius: 4)
                }
            }
        }
    }

    private func points(_ v: [Double], size: CGSize, maxV: Double) -> [CGPoint] {
        let step = size.width / CGFloat(max(v.count - 1, 1))
        return v.enumerated().map { i, val in
            CGPoint(x: CGFloat(i) * step, y: size.height * (1 - CGFloat(val / maxV) * 0.92))
        }
    }

    private func line(_ v: [Double], size: CGSize, maxV: Double) -> Path {
        var p = Path()
        let pts = points(v, size: size, maxV: maxV)
        guard let first = pts.first else { return p }
        p.move(to: first)
        for pt in pts.dropFirst() { p.addLine(to: pt) }
        return p
    }

    private func curve(_ v: [Double], size: CGSize, maxV: Double) -> Path {
        var p = line(v, size: size, maxV: maxV)
        p.addLine(to: CGPoint(x: size.width, y: size.height))
        p.addLine(to: CGPoint(x: 0, y: size.height))
        p.closeSubpath()
        return p
    }
}

// MARK: - Radar

/// Drehender Suchstrahl – läuft, während im Hintergrund geprüft wird
struct RadarSweep: View {
    var color: Color = Neon.green
    @State private var angle: Double = 0
    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(1..<4) { i in
                Circle()
                    .strokeBorder(color.opacity(0.18), lineWidth: 1)
                    .scaleEffect(Double(i) / 3)
            }
            Circle()
                .strokeBorder(color.opacity(pulse ? 0.5 : 0.1), lineWidth: 1.5)
                .scaleEffect(pulse ? 1 : 0.2)
                .opacity(pulse ? 0 : 1)
                .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: pulse)
            Circle()
                .trim(from: 0, to: 0.22)
                .stroke(AngularGradient(colors: [color.opacity(0), color], center: .center),
                        style: StrokeStyle(lineWidth: 60, lineCap: .butt))
                .rotationEffect(.degrees(angle))
                .mask(Circle())
                .blur(radius: 6)
            Image(systemName: "shield.fill")
                .font(.title2).foregroundStyle(color)
        }
        .onAppear {
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) { angle = 360 }
            pulse = true
        }
    }
}

// MARK: - Schimmern

/// Wanderndes Licht über einer Fläche, solange geladen wird
struct Shimmer: ViewModifier {
    @State private var x: Double = -1
    var active: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if active {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, .white.opacity(0.18), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.5)
                        .offset(x: x * geo.size.width)
                        .blendMode(.plusLighter)
                }
                .allowsHitTesting(false)
                .onAppear {
                    withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { x = 1.6 }
                }
            }
        }
        .clipped()
    }
}

extension View {
    func shimmer(_ active: Bool) -> some View { modifier(Shimmer(active: active)) }
}

// MARK: - Bestleistung feiern

/// Kurzer Konfetti-Regen, wenn ein persönlicher Bestwert erreicht wurde
struct Confetti: View {
    @State private var go = false
    private let colors: [Color] = [Neon.cyan, Neon.magenta, Neon.green, Neon.yellow, Neon.purple]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<26, id: \.self) { i in
                    let x = Double.random(in: 0.05...0.95)
                    let delay = Double(i) * 0.03
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(colors[i % colors.count])
                        .frame(width: 5, height: 11)
                        .rotationEffect(.degrees(go ? Double.random(in: 180...540) : 0))
                        .position(x: x * geo.size.width, y: go ? geo.size.height + 30 : -20)
                        .opacity(go ? 0 : 1)
                        .animation(.easeIn(duration: Double.random(in: 1.1...1.9)).delay(delay), value: go)
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { go = true }
    }
}

// MARK: - Punktzahl-Ring

/// Großer Ring mit Zahl – für die Sicherheits-Punktzahl
struct ScoreRing: View {
    var score: Int
    var level: Level
    var caption: String
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.07), lineWidth: 14)
            Circle()
                .trim(from: 0, to: shown / 100)
                .stroke(AngularGradient(colors: [level.color.opacity(0.6), level.color, Neon.cyan],
                                        center: .center),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: level.color.opacity(0.9), radius: 10)
            VStack(spacing: 1) {
                Text("\(Int(shown))")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: shown))
                Text(caption).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 140, height: 140)
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.75)) { shown = Double(score) }
        }
        .onChange(of: score) { _, new in
            withAnimation(.spring(response: 0.9, dampingFraction: 0.8)) { shown = Double(new) }
        }
    }
}
