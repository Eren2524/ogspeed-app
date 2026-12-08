import SwiftUI
import Charts

// MARK: - Netzwerk-Durchsuchung (jeder Router)

struct NetworkDevicesView: View {
    @State private var scanner = LanScanner()
    @State private var detector = NetDetector.shared
    @State private var fritzHosts: [FritzHost] = []
    @AppStorage(K.fritzEnabled) private var fritzEnabled = false
    @AppStorage("knownDevices") private var knownRaw = ""

    private var known: Set<String> { Set(knownRaw.split(separator: ",").map(String.init)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if scanner.running { progress } else { summary }

                if scanner.denied { permissionCard }

                if !scanner.devices.isEmpty {
                    SectionLabel(title: "\(scanner.devices.count) Geräte in diesem Netz")
                    VStack(spacing: 10) {
                        ForEach(scanner.devices) { d in
                            NavigationLink {
                                DeviceDetailView(device: d, fritz: fritzMatch(d))
                            } label: {
                                deviceRow(d)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let offline = offlineFritz, !offline.isEmpty {
                    SectionLabel(title: "Bekannt, aber gerade offline")
                    VStack(spacing: 10) {
                        ForEach(offline) { h in
                            NavigationLink {
                                DeviceDetailView(device: LanDevice(ip: h.ip, mac: h.mac,
                                                                   vendor: h.mac.isEmpty ? nil : OUI.vendor(for: h.mac),
                                                                   hostname: h.name),
                                                  fritz: h)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "moon.zzz.fill").foregroundStyle(.secondary).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(h.name).font(.subheadline.weight(.semibold))
                                        Text(h.ip).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                                }
                                .glass(radius: 18, padding: 12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    scanner.running ? scanner.stop() : scan()
                } label: {
                    Label(scanner.running ? "Abbrechen" : (scanner.devices.isEmpty ? "Netz durchsuchen" : "Neu durchsuchen"),
                          systemImage: scanner.running ? "stop.fill" : "arrow.clockwise")
                }
                .buttonStyle(NeonButtonStyle(colors: scanner.running ? [Neon.red, Neon.magenta] : [Neon.cyan, Neon.purple]))

                explainer
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Geräte im Netz")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if scanner.devices.isEmpty { scan() }
            await loadFritz()
        }
    }

    private func scan() {
        scanner.start(localIP: detector.identity?.localIP,
                      routerIP: detector.identity?.router?.address)
    }

    private func loadFritz() async {
        guard fritzEnabled, let c = FritzClient.fromPrefs() else { return }
        fritzHosts = (try? await c.hostList()) ?? []
    }

    private func fritzMatch(_ d: LanDevice) -> FritzHost? {
        if let mac = d.mac, let h = fritzHosts.first(where: { $0.mac.uppercased() == mac.uppercased() }) { return h }
        return fritzHosts.first { $0.ip == d.ip }
    }

    private var offlineFritz: [FritzHost]? {
        guard !fritzHosts.isEmpty else { return nil }
        let onlineIPs = Set(scanner.devices.map(\.ip))
        return fritzHosts.filter { !$0.active && !onlineIPs.contains($0.ip) }
    }

    private var progress: some View {
        VStack(spacing: 12) {
            RadarSweep(color: Neon.cyan).frame(width: 120, height: 120)
            Text(scanner.step).font(.caption).foregroundStyle(.secondary)
            ProgressView(value: scanner.progress).tint(Neon.cyan).frame(maxWidth: 220)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .glass()
    }

    private var summary: some View {
        let d = scanner.devices
        let unknown = d.filter { !known.contains($0.ip) && !$0.isSelf && !$0.isRouter }
        return HStack(spacing: 10) {
            StatTile(title: "Gefunden", value: "\(d.count)", unit: "Geräte", icon: "dot.radiowaves.left.and.right")
            StatTile(title: "Mit Namen", value: "\(d.filter { $0.bonjourName != nil || $0.hostname != nil }.count)",
                     unit: "", icon: "tag.fill")
            StatTile(title: "Unbekannt", value: "\(unknown.count)", unit: "",
                     level: unknown.isEmpty ? .great : .ok, icon: "questionmark.circle")
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Erlaubnis für das lokale Netz fehlt", systemImage: "exclamationmark.shield.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Neon.yellow)
            Text("iOS fragt beim ersten Mal, ob OGSpeed Geräte in deinem Netz finden darf. Wenn du damals abgelehnt hast, findet die Suche nichts.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Einstellungen öffnen") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .buttonStyle(GlassButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    private func deviceRow(_ d: LanDevice) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(color(d).opacity(0.16)).frame(width: 38, height: 38)
                Image(systemName: Sym.safe(d.kind.icon)).font(.footnote).foregroundStyle(color(d))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(d.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if !known.contains(d.ip) && !d.isSelf && !d.isRouter {
                        Text("NEU").font(.caption2.weight(.heavy))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Neon.yellow.opacity(0.2), in: Capsule())
                            .foregroundStyle(Neon.yellow)
                    }
                }
                Text("\(d.ip) · \(d.kind.label)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let ms = d.pingMs {
                Text("\(Fmt.ms(ms)) ms").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
        }
        .glass(radius: 18, padding: 12)
    }

    private func color(_ d: LanDevice) -> Color {
        if d.isRouter { return Neon.purple }
        if d.isSelf { return Neon.green }
        return known.contains(d.ip) ? Neon.cyan : Neon.yellow
    }

    private var explainer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Wie OGSpeed das findet", systemImage: "info.circle").font(.subheadline.weight(.semibold))
            Text("Die App klopft bei allen 254 Adressen deines Netzes an – erst mit einem Ping, dann an typischen Türen, damit auch stille Geräte auftauchen. Die Hersteller kommen aus der Adresstabelle deines iPhones, die Namen aus der Namensauflösung und aus den Ankündigungen, die Geräte im Netz von sich aus verschicken. Das klappt an jedem Router. Hast du zusätzlich eine FRITZ!Box verbunden, kommen deren Angaben oben drauf.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }
}

// MARK: - Ein Gerät, alles was geht

struct DeviceDetailView: View {
    let device: LanDevice
    let fritz: FritzHost?

    @State private var ping = PingRunner()
    @State private var scanner = PortScanner()
    @State private var detail: HostDetail?
    @State private var wlan: WLANDeviceInfo?
    @State private var loadingDeep = false
    @State private var message: String?
    @State private var busy = false
    @AppStorage(K.fritzEnabled) private var fritzEnabled = false
    @AppStorage("knownDevices") private var knownRaw = ""
    @State private var detector = NetDetector.shared

    private var isKnown: Bool { knownRaw.split(separator: ",").contains(Substring(device.ip)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headCard
                liveCard
                identityCard
                if let d = detail, d.hasAnything { routerCard(d) }
                if let w = wlan { radioCard(w) }
                if let f = fritz { fritzCard(f) }
                servicesCard
                portsCard
                actionsCard
                if let m = message {
                    Label(m, systemImage: "info.circle.fill").font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass(radius: 16, padding: 12)
                }
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle(device.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            ping.host = device.ip
            ping.start()
            scanner.start(device.ip)
            await loadDeep()
        }
        .onDisappear { ping.stop(); scanner.stop() }
    }

    // MARK: Kopf

    private var headCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(Neon.cyan.opacity(0.14)).frame(width: 76, height: 76)
                Image(systemName: Sym.safe(device.kind.icon)).font(.system(size: 30)).foregroundStyle(Neon.cyan)
                if ping.running {
                    Circle().strokeBorder(Neon.cyan.opacity(0.4), lineWidth: 1.5)
                        .frame(width: 76, height: 76)
                        .shimmer(true)
                }
            }
            VStack(spacing: 3) {
                Text(device.title).font(.title3.weight(.bold)).multilineTextAlignment(.center)
                Text(device.kind.label).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                badge(device.ip, "number")
                if device.isRouter { badge("Router", "wifi.router.fill") }
                if device.isSelf { badge("Dieses iPhone", "iphone") }
                if let f = fritz { badge(f.isWLAN ? "WLAN" : "LAN-Kabel", f.isWLAN ? "wifi" : "cable.connector") }
            }
        }
        .frame(maxWidth: .infinity)
        .glass()
    }

    private func badge(_ t: String, _ icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: Sym.safe(icon)).font(.caption2)
            Text(t).font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(.white.opacity(0.08), in: Capsule())
    }

    // MARK: Erreichbarkeit live

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "Erreichbarkeit")
                Spacer()
                if ping.running {
                    HStack(spacing: 5) {
                        Circle().fill(Neon.red).frame(width: 6, height: 6)
                        Text("live").font(.caption2.weight(.bold)).foregroundStyle(Neon.red)
                    }
                }
            }
            if ping.samples.count > 1 {
                Chart(ping.samples) { s in
                    if let ms = s.ms {
                        AreaMark(x: .value("Nr", s.seq), y: .value("ms", ms))
                            .foregroundStyle(LinearGradient(colors: [Neon.cyan.opacity(0.35), .clear],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Nr", s.seq), y: .value("ms", ms))
                            .foregroundStyle(Neon.cyan).interpolationMethod(.monotone)
                    } else {
                        RuleMark(x: .value("Nr", s.seq)).foregroundStyle(Neon.red.opacity(0.5))
                    }
                }
                .frame(height: 110)
            }
            HStack(spacing: 10) {
                MetricTile(icon: "bolt.horizontal.fill", title: "Antwort",
                           value: ping.average.map(Fmt.ms) ?? "–", unit: "ms",
                           level: ping.average.map(Rating.pingLevel))
                MetricTile(icon: "waveform.path", title: "Schwankung", value: Fmt.ms(ping.jitter), unit: "ms",
                           level: Rating.jitterLevel(ping.jitter))
                MetricTile(icon: "xmark.circle", title: "Verlust",
                           value: String(format: "%.0f", ping.lossPercent), unit: "%",
                           level: ping.lossPercent < 1 ? .great : ping.lossPercent < 5 ? .ok : .bad)
            }
            Text(ping.lossPercent > 20
                 ? "Das Gerät antwortet nur unregelmäßig – entweder schlechter Funk oder es blockiert Ping absichtlich."
                 : "Gleichmäßig niedrige Werte heißen: das Gerät ist stabil erreichbar.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .glass()
    }

    // MARK: Kennung

    private var identityCard: some View {
        VStack(spacing: 0) {
            SectionLabel(title: "Kennung")
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
            field("IP-Adresse", device.ip, "number", copy: true)
            if let mac = device.mac {
                field("Hardware-Adresse (MAC)", mac, "barcode", copy: true,
                      note: device.randomMAC
                        ? "Selbst vergebene Zufallsadresse. Das Gerät verschleiert absichtlich, wer es ist – iPhones und moderne Android-Handys machen das von sich aus."
                        : "Weltweit eindeutig und fest ins Gerät eingebaut. Daran erkennt man es wieder, selbst wenn es die IP wechselt.")
            }
            if let v = device.vendor {
                field("Hersteller", v, "building.2.fill",
                      note: "Aus den ersten drei Blöcken der Hardware-Adresse – die sind weltweit fest an Firmen vergeben.")
            }
            if let h = device.hostname {
                field("Netzwerkname", h, "tag.fill", copy: true,
                      note: "So nennt sich das Gerät im Netz. Oft steht der Besitzername mit drin.")
            }
            if let b = device.bonjourName, b != device.hostname {
                field("Angekündigter Name", b, "megaphone.fill", copy: true)
            }
            if let d = detail, !d.ipv6.isEmpty {
                field("IPv6", d.ipv6.joined(separator: "\n"), "globe.badge.chevron.backward", copy: true)
            }
        }
        .glass(radius: 20, padding: 14)
    }

    // MARK: Angaben des Routers

    private func routerCard(_ d: HostDetail) -> some View {
        VStack(spacing: 0) {
            SectionLabel(title: "Was der Router über das Gerät weiß")
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
            if let m = d.model {
                field("Gemeldeter Typ", m, "cpu",
                      note: "Diesen Namen schickt das Gerät selbst beim Anmelden mit.")
            }
            if let s = d.addressSource {
                field("Adresse vergeben per", s == "DHCP" ? "automatisch (DHCP)" : s, "arrow.triangle.branch",
                      note: s == "DHCP"
                        ? "Der Router hat die Adresse zugeteilt. Nach einem Neustart kann sie sich ändern."
                        : "Feste Adresse – praktisch für Drucker, Server und Portfreigaben.")
            }
            if let l = d.leaseSeconds {
                field("Adresse gültig noch", Fmt.duration(seconds: Double(l)), "clock.badge",
                      note: "Danach fragt das Gerät erneut nach einer Adresse.")
            }
            if let p = d.port {
                field("LAN-Buchse", "Port \(p) am Router", "cable.connector.horizontal",
                      note: "Hängt mit Kabel an dieser Buchse – so findest du es auch körperlich wieder.")
            }
            if let s = d.speedMbps, s > 0 {
                field("Verbindungstempo", "\(s) Mbit/s", "speedometer",
                      note: s < 100 ? "Auffällig langsam. Bei Kabel: altes Kabel oder alte Netzwerkkarte." : nil)
            }
            if let u = d.updateAvailable {
                field("Aktualisierung", u ? "verfügbar" : "aktuell",
                      u ? "exclamationmark.arrow.triangle.2.circlepath" : "checkmark.circle",
                      note: u ? "Das Gerät meldet selbst, dass es ein Update gibt. Veraltete Geräte sind das häufigste Einfallstor im Heimnetz." : nil)
            }
            if let blocked = d.wanAccessBlocked {
                field("Internetzugang", blocked ? "gesperrt" : "erlaubt",
                      blocked ? "hand.raised.fill" : "globe")
            }
            if let url = d.deviceURL {
                Button {
                    if let u = URL(string: url) { UIApplication.shared.open(u) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "safari.fill").foregroundStyle(Neon.cyan)
                        Text("Weboberfläche des Geräts öffnen").font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right.square")
                    }
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .glass(radius: 20, padding: 14)
    }

    // MARK: Funkwerte

    private func radioCard(_ w: WLANDeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Funkverbindung")
            HStack(spacing: 10) {
                if let s = w.signalPercent {
                    MetricTile(icon: "wifi", title: "Signal", value: "\(s)", unit: "%",
                               level: s >= 70 ? .great : s >= 50 ? .good : s >= 30 ? .ok : .bad)
                }
                if let s = w.speedMbps, s > 0 {
                    MetricTile(icon: "arrow.up.arrow.down", title: "Funktempo", value: "\(s)", unit: "Mbit/s")
                }
                if let b = w.band {
                    MetricTile(icon: "antenna.radiowaves.left.and.right", title: "Band", value: b, unit: "")
                }
            }
            if let st = w.standard {
                Text("WLAN-Standard: \(st)").font(.caption).foregroundStyle(.secondary)
            }
            if let s = w.signalPercent, s < 50 {
                Label("Schwaches Signal. Näher an den Router, ein Repeater oder – bei einem festen Gerät – ein Kabel bringen hier am meisten.",
                      systemImage: "lightbulb.fill")
                    .font(.caption).foregroundStyle(Neon.yellow)
            }
        }
        .glass()
    }

    private func fritzCard(_ f: FritzHost) -> some View {
        VStack(spacing: 0) {
            SectionLabel(title: "Status")
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
            field("Zustand", f.active ? "online" : "offline", f.active ? "dot.radiowaves.left.and.right" : "moon.zzz")
            field("Angebunden über", f.isWLAN ? "WLAN" : "Netzwerkkabel", f.isWLAN ? "wifi" : "cable.connector")
            if f.guest {
                field("Netzbereich", "Gast-WLAN", "person.2.badge.key",
                      note: "Dieses Gerät ist vom Rest deines Netzes getrennt und kommt nicht an deine anderen Geräte.")
            }
        }
        .glass(radius: 20, padding: 14)
    }

    // MARK: Dienste

    private var servicesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Was das Gerät anbietet")
            if device.services.isEmpty {
                Text("Das Gerät kündigt im Netz keine Dienste an. Das ist eher gut – es gibt weniger Angriffsfläche.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                FlowTags(items: device.services)
                Text("Diese Dienste ruft das Gerät von selbst ins Netz, damit andere es finden. Jeder von ihnen ist auch eine Tür.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    // MARK: Offene Türen

    private var portsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "Offene Türen")
                Spacer()
                if scanner.running { ProgressView().controlSize(.small) }
            }
            if scanner.running {
                ProgressView(value: scanner.progress).tint(Neon.yellow)
            } else if scanner.open.isEmpty && scanner.done {
                Label("Keine der 22 bekannten Türen ist offen. Dieses Gerät bietet im Netz nichts an.",
                      systemImage: "checkmark.shield.fill")
                    .font(.caption).foregroundStyle(Neon.green)
            } else {
                ForEach(scanner.open) { p in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("\(p.info.port)").font(.caption.weight(.heavy).monospacedDigit())
                                .frame(width: 44, alignment: .leading)
                                .foregroundStyle(p.info.risk >= 2 ? Neon.red : p.info.risk == 1 ? Neon.yellow : Neon.green)
                            Text(p.info.name).font(.subheadline.weight(.semibold))
                            Spacer(minLength: 0)
                            Text("\(Fmt.ms(p.ms)) ms").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Text(p.info.explain).font(.caption2).foregroundStyle(.secondary).padding(.leading, 52)
                    }
                    .padding(.vertical, 5)
                }
                if scanner.worstRisk >= 2 {
                    Label("Rot markiert heißt: dieser Dienst gehört nicht ins Internet und auf vielen Geräten auch nicht ins Heimnetz.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(Neon.red)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    // MARK: Was man mit dem Gerät machen kann

    private var actionsCard: some View {
        VStack(spacing: 10) {
            SectionLabel(title: "Funktionen").frame(maxWidth: .infinity, alignment: .leading)

            if let mac = device.mac, !device.isSelf {
                actionRow("power", "Aufwecken", "Magic Packet schicken – holt Rechner und NAS aus dem Ruhezustand", Neon.green) {
                    await wake(mac)
                }
            }
            NavigationLink { PortScanView(initialTarget: device.ip) } label: {
                navRow("magnifyingglass.circle.fill", "Im Port-Scanner öffnen",
                       "Alle bekannten Türen einzeln durchgehen", Neon.magenta)
            }
            .buttonStyle(.plain)
            NavigationLink { PingToolView() } label: {
                navRow("bolt.horizontal.fill", "Im Ping-Werkzeug öffnen",
                       "Dauerhaft messen, mit Verlauf und Statistik", Neon.cyan)
            }
            .buttonStyle(.plain)
            actionRow("magnifyingglass", "Alle Türen erneut prüfen", "Port-Prüfung noch einmal starten", Neon.yellow) {
                scanner.start(device.ip)
                return nil
            }
            if let d = detail, let blocked = d.wanAccessBlocked, fritzEnabled, !device.isRouter, !device.isSelf {
                actionRow(blocked ? "globe" : "hand.raised.fill",
                          blocked ? "Internetzugang freigeben" : "Internetzugang sperren",
                          blocked ? "Dieses Gerät darf wieder ins Internet"
                                  : "Das Gerät bleibt im Heimnetz, kommt aber nicht mehr ins Internet",
                          blocked ? Neon.green : Neon.red) {
                    await toggleInternet(allow: blocked)
                }
            }
            if !device.isSelf {
                actionRow(isKnown ? "star.slash" : "star.fill",
                          isKnown ? "Aus den bekannten Geräten entfernen" : "Als bekannt merken",
                          isKnown ? "Dann fällt es beim nächsten Mal wieder als neu auf"
                                  : "Dann wird es nicht mehr als neues Gerät gemeldet",
                          Neon.cyan) {
                    toggleKnown()
                    return nil
                }
            }
        }
        .glass()
    }

    private func navRow(_ icon: String, _ title: String, _ sub: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: Sym.safe(icon)).font(.footnote).foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(sub).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    private func actionRow(_ icon: String, _ title: String, _ sub: String, _ color: Color,
                           action: @escaping () async -> String?) -> some View {
        Button {
            Task {
                busy = true
                if let m = await action() { message = m }
                busy = false
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: Sym.safe(icon)).font(.footnote).foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(sub).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if busy { ProgressView().controlSize(.small) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    // MARK: Hilfsdarstellung

    private func field(_ label: String, _ value: String, _ icon: String,
                       copy: Bool = false, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: Sym.safe(icon)).font(.caption).foregroundStyle(Neon.cyan).frame(width: 20)
                Text(label).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(value).font(.caption.monospaced().weight(.semibold))
                    .multilineTextAlignment(.trailing).textSelection(.enabled)
                if copy {
                    Button {
                        UIPasteboard.general.string = value
                        message = "\(label) kopiert."
                    } label: {
                        Image(systemName: "doc.on.doc").font(.caption2).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let note {
                Text(note).font(.caption2).foregroundStyle(.secondary).padding(.leading, 30)
            }
        }
        .padding(.vertical, 7)
    }

    // MARK: Aktionen

    private func loadDeep() async {
        guard fritzEnabled, let c = FritzClient.fromPrefs(), !device.ip.isEmpty else { return }
        loadingDeep = true
        let d = await c.hostDetail(ip: device.ip)
        let w = await c.wlanDevice(ip: device.ip)
        detail = d.hasAnything ? d : nil
        wlan = w
        loadingDeep = false
    }

    private func wake(_ mac: String) async -> String {
        // Erst über die FRITZ!Box – das klappt auch aus dem Mobilfunk.
        if fritzEnabled, let c = FritzClient.fromPrefs(), (try? await c.wakeHost(mac: mac)) != nil {
            return "Weckruf über die FRITZ!Box geschickt. Das Gerät braucht jetzt 10 bis 30 Sekunden."
        }
        let bc = WakeOnLAN.broadcastAddress(for: detector.identity?.localIP)
        let ok = WakeOnLAN.send(mac: mac, broadcast: bc) || WakeOnLAN.send(mac: mac, broadcast: "255.255.255.255")
        return ok
            ? "Weckruf ins Netz geschickt. Das Gerät braucht jetzt 10 bis 30 Sekunden."
            : "Weckruf ging nicht raus. Dafür musst du im selben WLAN sein."
    }

    private func toggleInternet(allow: Bool) async -> String {
        guard let c = FritzClient.fromPrefs() else { return "Dafür braucht OGSpeed die Verbindung zur FRITZ!Box." }
        do {
            try await c.setInternetAccess(ip: device.ip, allowed: allow)
            await loadDeep()
            return allow ? "Internetzugang wieder freigegeben." : "Internetzugang für dieses Gerät gesperrt."
        } catch {
            return "Hat nicht geklappt: \(error.localizedDescription)"
        }
    }

    private func toggleKnown() {
        var set = Set(knownRaw.split(separator: ",").map(String.init))
        if set.contains(device.ip) { set.remove(device.ip) } else { set.insert(device.ip) }
        knownRaw = set.sorted().joined(separator: ",")
    }
}

/// Umbrechende Reihe von Schlagwörtern
struct FlowTags: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rows(), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { t in
                        Text(t).font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Neon.cyan.opacity(0.14), in: Capsule())
                            .foregroundStyle(Neon.cyan)
                    }
                }
            }
        }
    }

    /// Grobe Aufteilung nach Zeichenlänge – reicht für kurze Schlagwörter
    private func rows() -> [[String]] {
        var out: [[String]] = []
        var cur: [String] = []
        var len = 0
        for i in items {
            if len + i.count > 34, !cur.isEmpty { out.append(cur); cur = []; len = 0 }
            cur.append(i); len += i.count + 3
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}
