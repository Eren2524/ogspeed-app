import Foundation
import Network
#if canImport(Darwin)
import Darwin
#endif

/// Ein im Netz gefundenes Gerät – unabhängig vom Router zusammengetragen aus
/// ICMP-Antworten, offenen Ports, der ARP-Tabelle des iPhones, Namensauflösung
/// und Bonjour-Ankündigungen.
struct LanDevice: Identifiable, Hashable {
    var id: String { ip }
    var ip: String
    var mac: String?
    var vendor: String?
    var hostname: String?           // aus Rückwärts-Namensauflösung
    var bonjourName: String?        // Name, den das Gerät selbst ankündigt
    var services: [String] = []     // Dienste, die es anbietet
    var pingMs: Double?
    var openPorts: [Int] = []
    var isRouter = false
    var isSelf = false
    var randomMAC = false

    /// Bester verfügbarer Anzeigename
    var title: String {
        if isSelf { return "Dieses iPhone" }
        if isRouter, let v = vendor { return "Router (\(v))" }
        if let b = bonjourName, !b.isEmpty { return b }
        if let h = hostname, !h.isEmpty { return h }
        if let v = vendor { return v }
        return ip
    }

    /// Geräteart, erraten aus Hersteller, Diensten und offenen Ports
    var kind: DeviceKind {
        if isRouter { return .router }
        if isSelf { return .phone }
        let s = services.joined(separator: " ").lowercased()
        let v = (vendor ?? "").lowercased()
        let n = ((bonjourName ?? "") + " " + (hostname ?? "")).lowercased()
        if s.contains("airplay") || s.contains("googlecast") || n.contains("tv") { return .tv }
        if s.contains("ipp") || s.contains("printer") || s.contains("pdl") { return .printer }
        if s.contains("hap") || s.contains("homekit") || s.contains("matter") { return .smarthome }
        if s.contains("smb") || s.contains("afp") || s.contains("nfs") { return .nas }
        if openPorts.contains(3389) || openPorts.contains(445) { return .computer }
        if v.contains("raspberry") { return .computer }
        if v.contains("apple") || v.contains("samsung") || v.contains("xiaomi") || v.contains("google") { return .phone }
        if v.contains("sony") || v.contains("nintendo") || v.contains("microsoft") { return .console }
        if openPorts.contains(22) || openPorts.contains(80) || openPorts.contains(443) { return .computer }
        return .unknown
    }
}

enum DeviceKind: String {
    case router, phone, computer, tv, printer, nas, console, smarthome, unknown

    var icon: String {
        switch self {
        case .router: return "wifi.router.fill"
        case .phone: return "iphone"
        case .computer: return "desktopcomputer"
        case .tv: return "tv.fill"
        case .printer: return "printer.fill"
        case .nas: return "externaldrive.connected.to.line.below.fill"
        case .console: return "gamecontroller.fill"
        case .smarthome: return "homekit"
        case .unknown: return "questionmark.circle"
        }
    }

    var label: String {
        switch self {
        case .router: return "Router"
        case .phone: return "Handy oder Tablet"
        case .computer: return "Computer"
        case .tv: return "Fernseher oder Streaming-Box"
        case .printer: return "Drucker"
        case .nas: return "Netzwerkspeicher"
        case .console: return "Spielkonsole"
        case .smarthome: return "Smart-Home-Gerät"
        case .unknown: return "Unbekannte Geräteart"
        }
    }
}

// MARK: - ARP-Tabelle des iPhones

/// Das Betriebssystem merkt sich zu jeder Adresse im eigenen Netz die
/// Hardware-Adresse. Diese Tabelle darf jede App lesen – daraus ergibt sich
/// der Hersteller jedes Geräts, ganz ohne Router.
enum ARPTable {

    // Konstanten, die das iOS-SDK nicht herausgibt
    private static let ctlNet: Int32 = 4
    private static let pfRoute: Int32 = 17
    private static let netRTFlags: Int32 = 2
    private static let rtfLLInfo: Int32 = 0x400
    private static let afLink: UInt8 = 18
    private static let afInet: UInt8 = 2

    static func read() -> [String: String] {
        #if canImport(Darwin)
        var mib: [Int32] = [ctlNet, pfRoute, 0, Int32(afInet), netRTFlags, rtfLLInfo]
        var needed = 0
        guard sysctl(&mib, 6, nil, &needed, nil, 0) == 0, needed > 16 else { return [:] }
        var buf = [UInt8](repeating: 0, count: needed)
        guard sysctl(&mib, 6, &buf, &needed, nil, 0) == 0, needed > 16 else { return [:] }
        return parse(Array(buf.prefix(needed)))
        #else
        return [:]
        #endif
    }

    /// Die Antwort des Systems ist eine Kette von Nachrichten. Jede beginnt mit
    /// ihrer Länge in den ersten zwei Bytes. Darin stecken die Adressen als
    /// Blöcke, die jeweils mit Länge und Art beginnen – danach suchen wir, statt
    /// uns auf Struktur-Größen zu verlassen, die zwischen Systemen abweichen.
    static func parse(_ buf: [UInt8]) -> [String: String] {
        var out: [String: String] = [:]
        var offset = 0
        while offset + 4 <= buf.count {
            let msgLen = Int(buf[offset]) | (Int(buf[offset + 1]) << 8)
            guard msgLen >= 4, offset + msgLen <= buf.count else { break }
            let msg = Array(buf[offset..<(offset + msgLen)])

            var ip: String?
            var mac: String?
            // Adressblöcke beginnen nie direkt am Anfang der Nachricht
            var i = 4
            while i + 2 <= msg.count {
                let len = Int(msg[i])
                let family = msg[i + 1]
                guard len >= 2, i + len <= msg.count else { i += 1; continue }

                if family == afInet, len >= 8, ip == nil {
                    ip = "\(msg[i + 4]).\(msg[i + 5]).\(msg[i + 6]).\(msg[i + 7])"
                    i += len
                    continue
                }
                if family == afLink, len >= 8, mac == nil {
                    let nlen = Int(msg[i + 5])
                    let alen = Int(msg[i + 6])
                    let start = i + 8 + nlen
                    if alen == 6, start + 6 <= msg.count {
                        let bytes = msg[start..<(start + 6)]
                        mac = bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
                    }
                    i += len
                    continue
                }
                i += max(len, 1)
            }

            if let ip, let mac, mac != "00:00:00:00:00:00", ip != "0.0.0.0" {
                out[ip] = mac
            }
            offset += msgLen
        }
        return out
    }
}

// MARK: - Bonjour

/// Viele Geräte rufen im Netz von selbst, was sie sind und was sie anbieten.
actor BonjourScanner {
    private var browsers: [NWBrowser] = []
    private var found: [String: (name: String, service: String)] = [:]

    /// Dienste, die im Heimnetz fast alles abdecken, was sich meldet
    private static let types = [
        ("_airplay._tcp", "AirPlay"), ("_raop._tcp", "AirPlay-Audio"),
        ("_googlecast._tcp", "Chromecast"), ("_spotify-connect._tcp", "Spotify Connect"),
        ("_ipp._tcp", "Drucker (IPP)"), ("_pdl-datastream._tcp", "Drucker"),
        ("_printer._tcp", "Drucker"), ("_smb._tcp", "Dateifreigabe (SMB)"),
        ("_afpovertcp._tcp", "Dateifreigabe (Apple)"), ("_nfs._tcp", "Dateifreigabe (NFS)"),
        ("_ssh._tcp", "Fernzugriff (SSH)"), ("_sftp-ssh._tcp", "Dateiübertragung (SFTP)"),
        ("_http._tcp", "Weboberfläche"), ("_https._tcp", "Weboberfläche (gesichert)"),
        ("_hap._tcp", "HomeKit"), ("_matter._tcp", "Matter"),
        ("_homekit._tcp", "HomeKit"), ("_device-info._tcp", "Geräte-Info"),
        ("_workstation._tcp", "Computer"), ("_companion-link._tcp", "Apple-Gerät"),
        ("_rdlink._tcp", "Apple-Fernsteuerung"), ("_sonos._tcp", "Sonos"),
        ("_daap._tcp", "Musikfreigabe"), ("_adisk._tcp", "Time Machine")
    ]

    /// Sucht einige Sekunden lang und gibt zurück, was sich gemeldet hat
    func scan(seconds: Double = 4) async -> [String: (name: String, services: [String])] {
        var results: [String: (name: String, services: [String])] = [:]
        await withTaskGroup(of: [(String, String)].self) { group in
            for (type, label) in Self.types {
                group.addTask { await Self.browse(type: type, label: label, seconds: seconds) }
            }
            for await hits in group {
                for (name, label) in hits {
                    var e = results[name] ?? (name: name, services: [])
                    if !e.services.contains(label) { e.services.append(label) }
                    results[name] = e
                }
            }
        }
        return results
    }

    private static func browse(type: String, label: String, seconds: Double) async -> [(String, String)] {
        await withCheckedContinuation { cont in
            let params = NWParameters()
            params.includePeerToPeer = false
            let browser = NWBrowser(for: .bonjour(type: type, domain: "local."), using: params)
            var hits: [(String, String)] = []
            var finished = false
            let done = {
                guard !finished else { return }
                finished = true
                browser.cancel()
                cont.resume(returning: hits)
            }
            browser.browseResultsChangedHandler = { results, _ in
                for r in results {
                    if case let .service(name, _, _, _) = r.endpoint {
                        hits.append((name, label))
                    }
                }
            }
            browser.stateUpdateHandler = { state in
                if case .failed = state { done() }
            }
            browser.start(queue: .global(qos: .utility))
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { done() }
        }
    }
}

// MARK: - Netzwerk-Durchsuchung

@MainActor @Observable
final class LanScanner {
    var devices: [LanDevice] = []
    var running = false
    var progress = 0.0
    var step = ""
    var denied = false        // Erlaubnis für das lokale Netz fehlt
    private var task: Task<Void, Never>?

    func start(localIP: String?, routerIP: String?) {
        task?.cancel()
        guard let localIP, let prefix = Self.prefix(of: localIP) else {
            step = "Keine Netzwerkadresse gefunden"
            return
        }
        running = true
        devices = []
        progress = 0
        denied = false

        task = Task { [weak self] in
            guard let self else { return }

            // 1. Bonjour im Hintergrund mitlaufen lassen
            let bonjour = BonjourScanner()
            async let announced = bonjour.scan(seconds: 5)

            // 2. Jede Adresse im Netz anklopfen – erst ICMP, dann ein paar Ports,
            //    damit auch Geräte auftauchen, die auf Ping nicht antworten
            self.step = "klopfe bei allen 254 Adressen an …"
            var alive: [String: Double?] = [:]
            var checked = 0
            await withTaskGroup(of: (String, Double?, [Int])?.self) { group in
                var started = 0
                for host in 1...254 {
                    let ip = "\(prefix).\(host)"
                    if started >= 24 {
                        if let r = await group.next(), let r { alive[r.0] = r.1 }
                        checked += 1
                        await MainActor.run { self.progress = Double(checked) / 254 }
                        started -= 1
                    }
                    group.addTask { await Self.probe(ip) }
                    started += 1
                    if Task.isCancelled { break }
                }
                for await r in group {
                    checked += 1
                    await MainActor.run { self.progress = Double(checked) / 254 }
                    if let r { alive[r.0] = r.1 }
                }
            }

            if Task.isCancelled { return }

            // 3. Hardware-Adressen aus der ARP-Tabelle holen
            self.step = "lese Hersteller aus …"
            let arp = ARPTable.read()
            let names = await announced

            // Kein einziges Gerät und keine ARP-Einträge: dann fehlt die Erlaubnis
            if alive.isEmpty && arp.isEmpty {
                self.denied = true
            }

            var out: [LanDevice] = []
            let allIPs = Set(alive.keys).union(arp.keys.filter { Self.prefix(of: $0) == prefix })
            for ip in allIPs {
                var d = LanDevice(ip: ip)
                d.pingMs = alive[ip] ?? nil
                d.mac = arp[ip]
                if let mac = d.mac {
                    d.vendor = OUI.vendor(for: mac)
                    d.randomMAC = OUI.isRandom(mac)
                }
                d.isRouter = (ip == routerIP) || ip.hasSuffix(".1")
                d.isSelf = ip == localIP
                d.hostname = Self.reverseName(ip)
                if let h = d.hostname {
                    let short = h.replacingOccurrences(of: ".local", with: "").lowercased()
                    if let hit = names.first(where: { $0.key.lowercased().contains(short) || short.contains($0.key.lowercased()) }) {
                        d.bonjourName = hit.value.name
                        d.services = hit.value.services
                    }
                }
                out.append(d)
            }

            // Geräte, die sich per Bonjour gemeldet haben, aber keiner Adresse
            // zugeordnet werden konnten, bleiben trotzdem sichtbar
            out.sort { Self.sortKey($0) < Self.sortKey($1) }
            self.devices = out
            UserDefaults.standard.set(out.count, forKey: "lastDeviceCount")
            self.step = "\(out.count) Geräte gefunden"
            self.running = false
            self.progress = 1
        }
    }

    func stop() { task?.cancel(); running = false }

    private static func sortKey(_ d: LanDevice) -> (Int, Int) {
        let last = Int(d.ip.split(separator: ".").last.map(String.init) ?? "0") ?? 0
        return (d.isRouter ? 0 : (d.isSelf ? 1 : 2), last)
    }

    static func prefix(of ip: String) -> String? {
        let p = ip.split(separator: ".")
        guard p.count == 4 else { return nil }
        return p.prefix(3).joined(separator: ".")
    }

    /// Erst Ping, dann ein paar typische Ports – wer auf eines antwortet, ist da
    private static func probe(_ ip: String) async -> (String, Double?, [Int])? {
        if let ms = await ICMPPing.once(ip: ip, timeout: 0.7) {
            return (ip, ms, [])
        }
        let ports: [UInt16] = [80, 443, 22, 445, 8008, 62078]
        for p in ports {
            if let ms = await Probes.tcpConnect(host: ip, port: p, timeout: 0.5, resolve: false) {
                return (ip, ms, [Int(p)])
            }
        }
        return nil
    }

    /// Name des Geräts, wie ihn das Netz kennt
    static func reverseName(_ ip: String) -> String? {
        #if canImport(Darwin)
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, socklen_t(MemoryLayout<sockaddr_in>.size),
                            &buf, socklen_t(NI_MAXHOST), nil, 0, NI_NAMEREQD)
            }
        }
        guard ok == 0 else { return nil }
        let name = String(cString: buf)
        return name.isEmpty || name == ip ? nil : name
        #else
        return nil
        #endif
    }
}
