import SwiftUI
import Charts

// MARK: - Werkzeugkasten

struct ToolboxView: View {
    @State private var detector = NetDetector.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("Werkzeuge, wie sie sonst nur Netzwerk-Techniker auf dem Rechner haben – hier auf dem iPhone.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                row("Ping", "Antwortzeit zu jedem Server, live als Kurve", "bolt.horizontal.fill", Neon.cyan) {
                    PingToolView()
                }
                row("Traceroute", "Jede Station auf dem Weg zum Ziel sichtbar machen", "point.topleft.down.to.point.bottomright.curvepath.fill", Neon.magenta) {
                    TraceToolView()
                }
                row("Port-Scanner", "Welche Türen ein Gerät im Netz offen hat", "door.left.hand.open", Neon.yellow) {
                    PortScanView(initialTarget: detector.identity?.router?.address ?? "")
                }
                row("Gerät aufwecken", "PC per Magic Packet aus dem Ruhezustand holen", "power", Neon.green) {
                    WakeView()
                }
                row("Was andere über dich sehen", "Dein vollständiger digitaler Fußabdruck", "eye.fill", Neon.purple) {
                    ExposureView()
                }
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Werkzeugkasten")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row<D: View>(_ title: String, _ sub: String, _ icon: String, _ color: Color,
                              @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 13) {
                Image(systemName: Sym.safe(icon)).font(.title3).foregroundStyle(color)
                    .frame(width: 42, height: 42)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(sub).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glass(radius: 20, padding: 13)
    }
}

// MARK: - Zieleingabe

private struct TargetField: View {
    @Binding var text: String
    var placeholder: String
    var suggestions: [String]
    var onSubmit: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "target").foregroundStyle(Neon.cyan)
                TextField(placeholder, text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(onSubmit)
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { s in
                        Button {
                            text = s
                            onSubmit()
                        } label: {
                            Text(s).font(.caption.weight(.semibold))
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .background(.white.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - Ping

struct PingToolView: View {
    @State private var runner = PingRunner()

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TargetField(text: Binding(get: { runner.host }, set: { runner.host = $0 }),
                            placeholder: "Adresse oder Name",
                            suggestions: ["1.1.1.1", "google.de", "fritz.box", "my.playstation.com", "8.8.8.8"]) {
                    runner.start()
                }

                if let e = runner.error {
                    Label(e, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(Neon.yellow).glass(radius: 16, padding: 12)
                }

                if !runner.samples.isEmpty {
                    chart
                    stats
                }

                Button {
                    runner.running ? runner.stop() : runner.start()
                } label: {
                    Label(runner.running ? "Stoppen" : "Starten",
                          systemImage: runner.running ? "stop.fill" : "play.fill")
                }
                .buttonStyle(NeonButtonStyle(colors: runner.running ? [Neon.red, Neon.magenta] : [Neon.cyan, Neon.magenta]))

                VStack(alignment: .leading, spacing: 6) {
                    Label("Was du hier siehst", systemImage: "info.circle").font(.subheadline.weight(.semibold))
                    Text("Jede Sekunde geht ein echtes ICMP-Paket raus – genau das, was „ping“ auf dem Rechner macht. Gleichmäßig niedrige Werte sind gut. Zacken nach oben bedeuten Ruckler, Lücken bedeuten verlorene Pakete.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Ping")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { runner.stop() }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(runner.resolvedIP ?? runner.host).font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                if runner.running {
                    HStack(spacing: 5) {
                        Circle().fill(Neon.red).frame(width: 6, height: 6)
                        Text("live").font(.caption2.weight(.bold)).foregroundStyle(Neon.red)
                    }
                }
            }
            Chart(runner.samples) { s in
                if let ms = s.ms {
                    AreaMark(x: .value("Nr", s.seq), y: .value("ms", ms))
                        .foregroundStyle(LinearGradient(colors: [Neon.cyan.opacity(0.4), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Nr", s.seq), y: .value("ms", ms))
                        .foregroundStyle(Neon.cyan)
                        .interpolationMethod(.monotone)
                } else {
                    RuleMark(x: .value("Nr", s.seq))
                        .foregroundStyle(Neon.red.opacity(0.5))
                }
            }
            .chartYAxisLabel("ms")
            .frame(height: 170)
        }
        .glass()
    }

    private var stats: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                MetricTile(icon: "arrow.down.to.line", title: "Bester", value: fmt(runner.best), unit: "ms")
                MetricTile(icon: "chart.bar", title: "Schnitt", value: fmt(runner.average), unit: "ms",
                           level: runner.average.map(Rating.pingLevel))
                MetricTile(icon: "arrow.up.to.line", title: "Schlechtester", value: fmt(runner.worst), unit: "ms")
            }
            HStack(spacing: 10) {
                MetricTile(icon: "waveform.path", title: "Jitter", value: Fmt.ms(runner.jitter), unit: "ms",
                           level: Rating.jitterLevel(runner.jitter))
                MetricTile(icon: "xmark.circle", title: "Verlust",
                           value: String(format: "%.0f", runner.lossPercent), unit: "%",
                           level: runner.lossPercent < 1 ? .great : runner.lossPercent < 5 ? .ok : .bad)
                MetricTile(icon: "number", title: "Pakete", value: "\(runner.samples.count)", unit: "")
            }
        }
    }

    private func fmt(_ v: Double?) -> String { v.map(Fmt.ms) ?? "–" }
}

// MARK: - Traceroute

struct TraceToolView: View {
    @State private var runner = TraceRunner()

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TargetField(text: Binding(get: { runner.host }, set: { runner.host = $0 }),
                            placeholder: "Adresse oder Name",
                            suggestions: ["1.1.1.1", "google.de", "my.playstation.com", "netflix.com"]) {
                    runner.start()
                }

                if let e = runner.error {
                    Label(e, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(Neon.yellow).glass(radius: 16, padding: 12)
                }

                if !runner.hops.isEmpty { hopList }

                Button {
                    runner.running ? runner.stop() : runner.start()
                } label: {
                    HStack {
                        if runner.running { ProgressView().tint(.black) }
                        Text(runner.running ? "Läuft …" : (runner.hops.isEmpty ? "Weg verfolgen" : "Nochmal"))
                    }
                }
                .buttonStyle(NeonButtonStyle(colors: [Neon.magenta, Neon.purple]))
                .disabled(runner.running)

                VStack(alignment: .leading, spacing: 6) {
                    Label("Was du hier siehst", systemImage: "info.circle").font(.subheadline.weight(.semibold))
                    Text("Jede Zeile ist ein Gerät auf dem Weg: erst dein Router, dann dein Anbieter, dann die großen Knotenpunkte, zuletzt das Ziel. Springt die Zeit irgendwo stark hoch, steckt dort der Engpass. Sterne bedeuten, dass eine Station nicht antworten will – das ist normal und kein Fehler.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Traceroute")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { runner.stop() }
    }

    private var hopList: some View {
        VStack(spacing: 0) {
            ForEach(runner.hops) { hop in
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(hop.isTarget ? Neon.green.opacity(0.2) : Color.white.opacity(0.07))
                            .frame(width: 26, height: 26)
                        Text("\(hop.number)").font(.caption2.weight(.heavy))
                            .foregroundStyle(hop.isTarget ? Neon.green : .secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hop.label).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if hop.name != nil, let ip = hop.ip {
                            Text(ip).font(.caption2.monospaced()).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 6)
                    if let ms = hop.ms {
                        Text("\(Fmt.ms(ms)) ms").font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Rating.pingLevel(ms).color)
                    } else {
                        Text("* * *").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 9)
                if hop.id != runner.hops.last?.id { Divider().overlay(.white.opacity(0.07)) }
            }
            if runner.running {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("suche nächste Station …").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 10)
            }
        }
        .glass(radius: 20, padding: 14)
    }
}

// MARK: - Port-Scanner

struct PortScanView: View {
    let initialTarget: String
    @State private var scanner = PortScanner()
    @State private var target = ""
    @State private var detector = NetDetector.shared

    private var suggestions: [String] {
        var s: [String] = []
        if let r = detector.identity?.router?.address { s.append(r) }
        if let ip = detector.identity?.localIP {
            let p = ip.split(separator: ".")
            if p.count == 4 { s.append("\(p[0]).\(p[1]).\(p[2]).1") }
            s.append(ip)
        }
        return Array(Set(s)).sorted()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TargetField(text: $target, placeholder: "IP-Adresse im Netz",
                            suggestions: suggestions) {
                    scanner.start(target.trimmingCharacters(in: .whitespaces))
                }

                if scanner.running {
                    VStack(spacing: 10) {
                        ProgressView(value: scanner.progress)
                            .tint(Neon.yellow)
                        Text("prüfe \(PortCatalog.common.count) bekannte Türen …")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .glass()
                }

                if scanner.done { result }

                Button {
                    scanner.start(target.trimmingCharacters(in: .whitespaces))
                } label: { Label("Scannen", systemImage: "magnifyingglass") }
                .buttonStyle(NeonButtonStyle(colors: [Neon.yellow, Neon.lime]))
                .disabled(scanner.running || target.isEmpty)

                VStack(alignment: .leading, spacing: 6) {
                    Label("Nur im eigenen Netz", systemImage: "hand.raised.fill")
                        .font(.subheadline.weight(.semibold))
                    Text("Prüfe nur Geräte, die dir gehören. Fremde Netze und Server zu scannen ist in Deutschland verboten.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Port-Scanner")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if target.isEmpty { target = initialTarget } }
        .onDisappear { scanner.stop() }
    }

    @ViewBuilder
    private var result: some View {
        if scanner.open.isEmpty {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.shield.fill").font(.title2).foregroundStyle(Neon.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keine offene Tür gefunden").font(.subheadline.weight(.bold))
                    Text("\(scanner.target) antwortet auf keinem der bekannten Ports.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .glass()
        } else {
            VStack(spacing: 10) {
                SectionLabel(title: "\(scanner.open.count) offene Türen bei \(scanner.target)")
                VStack(spacing: 0) {
                    ForEach(scanner.open) { p in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(p.info.port)")
                                .font(.caption.weight(.heavy).monospacedDigit())
                                .frame(width: 46)
                                .foregroundStyle(riskColor(p.info.risk))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.info.name).font(.subheadline.weight(.semibold))
                                Text(p.info.explain).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Text("\(Fmt.ms(p.ms)) ms").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 9)
                        if p.id != scanner.open.last?.id { Divider().overlay(.white.opacity(0.07)) }
                    }
                }
                .glass(radius: 20, padding: 14)
                if scanner.worstRisk >= 2 {
                    Label("Rot markierte Dienste gehören nicht ins Internet und auf vielen Geräten auch nicht ins Heimnetz. Prüf, ob du sie brauchst.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Neon.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass(radius: 16, padding: 12)
                }
            }
        }
    }

    private func riskColor(_ r: Int) -> Color {
        r >= 2 ? Neon.red : (r == 1 ? Neon.yellow : Neon.green)
    }
}

// MARK: - Wake on LAN

struct WakeView: View {
    @AppStorage("wolDevices") private var stored = ""
    @State private var detector = NetDetector.shared
    @State private var name = ""
    @State private var mac = ""
    @State private var message: String?
    @State private var ok = false

    private var devices: [(name: String, mac: String)] {
        stored.split(separator: "\n").compactMap { line in
            let p = line.split(separator: "|", maxSplits: 1)
            guard p.count == 2 else { return nil }
            return (String(p[0]), String(p[1]))
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("PC aus dem Ruhezustand holen", systemImage: "power").font(.headline)
                    Text("OGSpeed schickt ein „Magic Packet“ ins Netz. Rechner mit eingeschaltetem Wake-on-LAN fahren damit hoch – praktisch für den Claude-PC oder ein NAS, ohne aufzustehen.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()

                if !devices.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(devices.enumerated()), id: \.offset) { i, d in
                            HStack(spacing: 12) {
                                Image(systemName: "desktopcomputer").foregroundStyle(Neon.green).frame(width: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(d.name).font(.subheadline.weight(.semibold))
                                    Text(d.mac).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Button { wake(d.mac, label: d.name) } label: {
                                    Text("Wecken").font(.caption.weight(.bold))
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(Neon.green.opacity(0.18), in: Capsule())
                                        .foregroundStyle(Neon.green)
                                }
                                .buttonStyle(.plain)
                                Button { remove(i) } label: {
                                    Image(systemName: "trash").font(.caption).foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 9)
                            if i < devices.count - 1 { Divider().overlay(.white.opacity(0.07)) }
                        }
                    }
                    .glass(radius: 20, padding: 14)
                }

                VStack(spacing: 10) {
                    SectionLabel(title: "Gerät hinzufügen")
                    TextField("Name, z. B. Claude-PC", text: $name)
                        .padding(12)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    TextField("MAC-Adresse, z. B. 1C:69:7A:AB:CD:EF", text: $mac)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button("Speichern") { add() }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(WakeOnLAN.magicPacket(mac: mac) == nil)
                }
                .glass()

                if let m = message {
                    Label(m, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(ok ? Neon.green : Neon.yellow)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass(radius: 16, padding: 12)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label("Einmal am PC einstellen", systemImage: "gearshape.fill")
                        .font(.subheadline.weight(.semibold))
                    Text("Im BIOS/UEFI „Wake on LAN“ einschalten, in Windows unter Geräte-Manager › Netzwerkadapter › Energieverwaltung das Aufwecken erlauben. Die MAC-Adresse findest du unter Netz › Geräte im WLAN. Das Gerät muss per Kabel oder im selben WLAN hängen.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Gerät aufwecken")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func add() {
        guard WakeOnLAN.magicPacket(mac: mac) != nil else { return }
        let n = name.isEmpty ? "Gerät" : name
        stored += (stored.isEmpty ? "" : "\n") + "\(n)|\(mac)"
        name = ""
        mac = ""
    }

    private func remove(_ i: Int) {
        var list = devices
        guard i < list.count else { return }
        list.remove(at: i)
        stored = list.map { "\($0.name)|\($0.mac)" }.joined(separator: "\n")
    }

    private func wake(_ mac: String, label: String) {
        let bc = WakeOnLAN.broadcastAddress(for: detector.identity?.localIP)
        let a = WakeOnLAN.send(mac: mac, broadcast: bc)
        let b = WakeOnLAN.send(mac: mac, broadcast: "255.255.255.255")
        ok = a || b
        message = ok
            ? "Weckruf an \(label) geschickt. Der Rechner braucht jetzt etwa 10 bis 30 Sekunden."
            : "Weckruf konnte nicht gesendet werden. Bist du im selben WLAN?"
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
    }
}
