import SwiftUI
import Charts

// MARK: - Startseite

struct DashboardView: View {
    @Environment(SpeedTester.self) private var tester
    @Environment(NetworkMonitor.self) private var network
    @Environment(HistoryStore.self) private var history
    @Binding var tab: Int

    @State private var detector = NetDetector.shared
    @State private var appeared = false
    @State private var greeting = ""

    private var last: SpeedResult? { history.results.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 13) {
                    hero
                        .entrance(appeared, index: 0)

                    if !warnings.isEmpty {
                        ForEach(Array(warnings.prefix(2).enumerated()), id: \.element.id) { i, f in
                            warningCard(f).entrance(appeared, index: 1 + i)
                        }
                    }

                    HStack(spacing: 13) {
                        downTile.entrance(appeared, index: 3)
                        upTile.entrance(appeared, index: 4)
                    }

                    HStack(spacing: 13) {
                        pingTile.entrance(appeared, index: 5)
                        securityTile.entrance(appeared, index: 6)
                    }

                    HStack(spacing: 13) {
                        devicesTile.entrance(appeared, index: 7)
                        vpnTile.entrance(appeared, index: 8)
                    }

                    if trend.count > 2 {
                        trendCard.entrance(appeared, index: 9)
                    }

                    quickActions.entrance(appeared, index: 10)
                }
                .padding(.horizontal)
                .padding(.bottom, 34)
            }
            .scrollIndicators(.hidden)
            .background(NeonBackground())
            .navigationTitle("Übersicht")
            .navigationBarTitleDisplayMode(.large)
            .task {
                greeting = Self.greetingText()
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { appeared = true }
            }
        }
    }

    // MARK: Kopfkarte

    private var hero: some View {
        let kind = network.kind
        return VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(greeting).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack(spacing: 7) {
                        Image(systemName: Sym.safe(kind.icon)).font(.title3)
                        Text(netTitle).font(.title3.weight(.bold)).lineLimit(1)
                    }
                    Text(netSubtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 8)
                LiveDot(active: kind != .none)
            }
            .padding(.bottom, 14)

            Button {
                tab = 1
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    tester.start(network: network, history: history)
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "bolt.fill")
                    Text(last == nil ? "Ersten Test starten" : "Jetzt messen")
                    Spacer(minLength: 0)
                    if let l = last {
                        Text(l.date.formatted(.relative(presentation: .numeric)))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(NeonButtonStyle(colors: [Neon.cyan, Neon.purple]))
        }
        .glass(radius: 28, padding: 18)
    }

    private var netTitle: String {
        if let name = detector.identity?.router?.model, network.kind == .wifi { return name }
        if let p = detector.identity?.providerName { return p }
        return network.kind.label
    }

    private var netSubtitle: String {
        var parts: [String] = [network.kind.label]
        if let r = network.radio { parts.append(r) }
        if let ip = detector.identity?.ipv4 { parts.append(ip) }
        if VPNDetect.isActive { parts.append("VPN an") }
        return parts.joined(separator: " · ")
    }

    // MARK: Kacheln

    private var downTile: some View {
        BigTile(icon: "arrow.down", title: "Download", color: Neon.cyan,
                value: last.map { Fmt.mbps($0.downMbps) } ?? "–", unit: "Mbit/s",
                level: last.map { Rating.downLevel($0.downMbps) },
                note: trendNote(\.downMbps)) { tab = 1 }
    }

    private var upTile: some View {
        BigTile(icon: "arrow.up", title: "Upload", color: Neon.magenta,
                value: last.map { Fmt.mbps($0.upMbps) } ?? "–", unit: "Mbit/s",
                level: last.map { Rating.upLevel($0.upMbps) },
                note: trendNote(\.upMbps)) { tab = 1 }
    }

    private var pingTile: some View {
        BigTile(icon: "bolt.horizontal.fill", title: "Reaktion", color: Neon.yellow,
                value: last.map { Fmt.ms($0.pingMs) } ?? "–", unit: "ms",
                level: last.map { Rating.pingLevel($0.pingMs) },
                note: last.map { "Schwankung \(Fmt.ms($0.jitterMs)) ms" }) { tab = 1 }
    }

    private var securityTile: some View {
        let s = securityScore
        return BigTile(icon: "shield.lefthalf.filled", title: "Sicherheit", color: Neon.green,
                       value: s.map { "\($0)" } ?? "–", unit: s == nil ? "" : "/100",
                       level: s.map { $0 >= 85 ? .great : $0 >= 65 ? .good : $0 >= 40 ? .ok : .bad },
                       note: s == nil ? "noch nicht geprüft"
                            : (warnings.isEmpty ? "keine Warnungen" : "\(warnings.count) zu prüfen"),
                       ring: s.map { Double($0) / 100 }) { tab = 4 }
    }

    private var devicesTile: some View {
        BigTile(icon: "person.2.wave.2.fill", title: "Geräte", color: Neon.purple,
                value: deviceCount.map { "\($0)" } ?? "–", unit: deviceCount == nil ? "" : "im Netz",
                level: nil,
                note: deviceCount == nil ? "Netz durchsuchen" : "antippen für Details") { tab = 4 }
    }

    private var vpnTile: some View {
        let on = VPNDetect.isActive
        return BigTile(icon: on ? "lock.fill" : "lock.open.fill", title: "VPN",
                       color: on ? Neon.green : Neon.yellow,
                       value: on ? "An" : "Aus", unit: "",
                       level: on ? .great : .ok,
                       note: on ? (VPNDetect.kindLabel) : "ungeschützt unterwegs") { tab = 4 }
    }

    // MARK: Verlauf

    private var trend: [SpeedResult] {
        Array(history.results.prefix(14).reversed())
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "Letzte \(trend.count) Tests")
                Spacer()
                Button("Alle") { tab = 2 }.font(.caption.weight(.semibold))
            }
            Chart(trend) { r in
                AreaMark(x: .value("Zeit", r.date), y: .value("Mbit/s", r.downMbps))
                    .foregroundStyle(LinearGradient(colors: [Neon.cyan.opacity(0.4), .clear],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Zeit", r.date), y: .value("Mbit/s", r.downMbps))
                    .foregroundStyle(Neon.cyan)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Zeit", r.date), y: .value("Mbit/s", r.downMbps))
                    .foregroundStyle(Neon.cyan).symbolSize(18)
            }
            .chartXAxis(.hidden)
            .frame(height: 120)
            if let avg = average {
                Text("Im Schnitt \(Fmt.mbps(avg)) Mbit/s im Download.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .glass()
    }

    // MARK: Warnungen

    private var warnings: [SecurityFinding] {
        (last?.security ?? []).filter { $0.severity >= 2 }
            .sorted { $0.severity > $1.severity }
    }

    private func warningCard(_ f: SecurityFinding) -> some View {
        Button { tab = 4 } label: {
            HStack(spacing: 12) {
                Image(systemName: Sym.safe(f.icon)).font(.title3)
                    .foregroundStyle(f.severity >= 3 ? Neon.red : Neon.yellow)
                    .frame(width: 38, height: 38)
                    .background((f.severity >= 3 ? Neon.red : Neon.yellow).opacity(0.15),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.title).font(.subheadline.weight(.bold)).lineLimit(1)
                    Text(f.detail).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressTile())
        .glass(radius: 22, padding: 13)
        .overlay(alignment: .leading) {
            Capsule().fill(f.severity >= 3 ? Neon.red : Neon.yellow)
                .frame(width: 3).padding(.vertical, 14).padding(.leading, 2)
        }
    }

    // MARK: Schnellzugriff

    private var quickActions: some View {
        VStack(spacing: 10) {
            SectionLabel(title: "Schnellzugriff").frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                quick("Werkzeuge", "wrench.and.screwdriver.fill", Neon.cyan) { ToolboxView() }
                quick("Geräte", "person.2.wave.2.fill", Neon.purple) { NetworkDevicesView() }
            }
            HStack(spacing: 10) {
                quick("Sichtbarkeit", "eye.fill", Neon.magenta) { ExposureView() }
                quick("Sicherheit", "shield.lefthalf.filled", Neon.yellow) { NetworkSecurityView() }
            }
        }
        .glass()
    }

    private func quick<D: View>(_ title: String, _ icon: String, _ color: Color,
                                @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            VStack(spacing: 7) {
                Image(systemName: Sym.safe(icon)).font(.title3).foregroundStyle(color)
                Text(title).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressTile())
    }

    // MARK: Rechnen

    private var average: Double? {
        let v = history.results.prefix(14).map(\.downMbps)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    /// Punktzahl nach derselben Formel wie im Sicherheits-Labor
    private var securityScore: Int? {
        guard let f = last?.security, !f.isEmpty else { return nil }
        var score = 100
        for x in f {
            switch x.severity {
            case 3: score -= 25
            case 2: score -= 10
            case 1: score -= 2
            default: break
            }
        }
        return max(0, score)
    }

    private var deviceCount: Int? {
        let n = UserDefaults.standard.integer(forKey: "lastDeviceCount")
        return n > 0 ? n : nil
    }

    /// Vergleich mit dem Schnitt der gleichen Verbindungsart
    private func trendNote(_ key: KeyPath<SpeedResult, Double>) -> String? {
        guard let l = last else { return nil }
        let same = history.results.filter { $0.connection == l.connection && $0.id != l.id }
        guard same.count >= 2 else { return nil }
        let avg = same.map { $0[keyPath: key] }.reduce(0, +) / Double(same.count)
        guard avg > 0 else { return nil }
        let diff = (l[keyPath: key] - avg) / avg * 100
        if abs(diff) < 8 { return "wie üblich" }
        return diff > 0
            ? "\(Int(diff)) % über deinem Schnitt"
            : "\(Int(-diff)) % unter deinem Schnitt"
    }

    private static func greetingText() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "Guten Morgen"
        case 11..<14: return "Mittag"
        case 14..<18: return "Guten Tag"
        case 18..<23: return "Guten Abend"
        default: return "Gute Nacht"
        }
    }
}

// MARK: - Große Kachel

struct BigTile: View {
    let icon: String
    let title: String
    let color: Color
    let value: String
    let unit: String
    var level: Level?
    var note: String?
    var ring: Double?
    var action: () -> Void

    @State private var shown: Double = 0

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    ZStack {
                        if let ring {
                            Circle().stroke(color.opacity(0.18), lineWidth: 3)
                            Circle().trim(from: 0, to: shown * ring)
                                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        Image(systemName: Sym.safe(icon)).font(.caption).foregroundStyle(color)
                    }
                    .frame(width: 26, height: 26)
                    Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if let level {
                        Circle().fill(level.color).frame(width: 7, height: 7)
                            .neonGlow(level.color, radius: 4)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 29, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if !unit.isEmpty {
                        Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                if let note {
                    Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressTile())
        .glass(radius: 22, padding: 14)
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.8).delay(0.2)) { shown = 1 }
        }
    }
}

/// Kachel, die auf Fingerdruck leicht einsinkt – wie in Apples eigenen Apps
struct PressTile: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Pulsierender Punkt für „live"
struct LiveDot: View {
    var active: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            if active {
                Circle().fill(Neon.green.opacity(0.35))
                    .frame(width: 22, height: 22)
                    .scaleEffect(pulse ? 1.5 : 0.7)
                    .opacity(pulse ? 0 : 1)
            }
            Circle().fill(active ? Neon.green : Neon.red).frame(width: 9, height: 9)
                .neonGlow(active ? Neon.green : Neon.red, radius: 5)
        }
        .frame(width: 24, height: 24)
        .onAppear {
            guard active else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

/// Karten fliegen beim Öffnen nacheinander von unten herein
private struct Entrance: ViewModifier {
    var shown: Bool
    var index: Int

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 26)
            .scaleEffect(shown ? 1 : 0.97, anchor: .top)
            .animation(.spring(response: 0.55, dampingFraction: 0.82)
                .delay(Double(index) * 0.045), value: shown)
    }
}

extension View {
    func entrance(_ shown: Bool, index: Int) -> some View {
        modifier(Entrance(shown: shown, index: index))
    }
}
