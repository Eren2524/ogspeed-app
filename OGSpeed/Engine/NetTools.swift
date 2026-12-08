import Foundation
import Observation
#if canImport(Darwin)
import Darwin
#endif

// MARK: - Ping

@MainActor @Observable
final class PingRunner {
    struct Sample: Identifiable { let id = UUID(); let seq: Int; let ms: Double? }

    var host = "1.1.1.1"
    var resolvedIP: String?
    var samples: [Sample] = []
    var running = false
    var error: String?
    private var task: Task<Void, Never>?

    var answered: [Double] { samples.compactMap(\.ms) }
    var lost: Int { samples.filter { $0.ms == nil }.count }
    var lossPercent: Double { samples.isEmpty ? 0 : Double(lost) / Double(samples.count) * 100 }
    var best: Double? { answered.min() }
    var worst: Double? { answered.max() }
    var average: Double? { answered.isEmpty ? nil : answered.reduce(0, +) / Double(answered.count) }
    var jitter: Double {
        let a = answered
        guard a.count > 1 else { return 0 }
        var s = 0.0
        for i in 1..<a.count { s += abs(a[i] - a[i - 1]) }
        return s / Double(a.count - 1)
    }

    func start() {
        task?.cancel()
        samples = []
        error = nil
        running = true
        let target = host.trimmingCharacters(in: .whitespaces)
        task = Task {
            guard let ip = await DoH.address(for: target) ?? SecurityScan.systemResolve(target).first else {
                error = "Name konnte nicht aufgelöst werden."
                running = false
                return
            }
            resolvedIP = ip
            let fd = await Task.detached { ICMP.openSocket() }.value
            guard fd >= 0 else {
                error = "Dieses Gerät erlaubt kein ICMP."
                running = false
                return
            }
            defer { close(fd) }
            var seq: UInt16 = 1
            while !Task.isCancelled {
                let n = seq
                let hop = await Task.detached { ICMP.probe(fd: fd, ip: ip, sequence: n) }.value
                samples.append(Sample(seq: Int(n), ms: hop.ms))
                if samples.count > 60 { samples.removeFirst() }
                seq = seq &+ 1
                try? await Task.sleep(for: .seconds(1))
            }
            running = false
        }
    }

    func stop() { task?.cancel(); running = false }
}

// MARK: - Traceroute

@MainActor @Observable
final class TraceRunner {
    struct Hop: Identifiable {
        let id = UUID()
        let number: Int
        var ip: String?
        var name: String?
        var ms: Double?
        var isTarget = false
        var label: String { name ?? ip ?? "keine Antwort" }
    }

    var host = "1.1.1.1"
    var hops: [Hop] = []
    var running = false
    var finished = false
    var error: String?
    private var task: Task<Void, Never>?

    func start(maxHops: Int = 20) {
        task?.cancel()
        hops = []
        finished = false
        error = nil
        running = true
        let target = host.trimmingCharacters(in: .whitespaces)
        task = Task {
            guard let ip = await DoH.address(for: target) ?? SecurityScan.systemResolve(target).first else {
                error = "Name konnte nicht aufgelöst werden."
                running = false
                return
            }
            let fd = await Task.detached { ICMP.openSocket() }.value
            guard fd >= 0 else {
                error = "Dieses Gerät erlaubt kein ICMP."
                running = false
                return
            }
            defer { close(fd) }
            var lastIP: String?
            var repeats = 0
            for ttl in 1...maxHops {
                if Task.isCancelled { break }
                let seq = UInt16(200 + ttl)
                let probe = await Task.detached { ICMP.probe(fd: fd, ip: ip, sequence: seq, ttl: Int32(ttl), timeout: 1.5) }.value
                var hop = Hop(number: ttl, ip: probe.from, ms: probe.ms)
                if case .echoReply = probe.reply { hop.isTarget = true }
                if let from = probe.from {
                    hop.name = await Task.detached { Self.reverseName(from) }.value
                    if from == lastIP { repeats += 1 } else { repeats = 0; lastIP = from }
                }
                hops.append(hop)
                if hop.isTarget || probe.from == ip { break }
                if repeats >= 3 { break }   // Netz antwortet immer gleich – abbrechen
            }
            finished = true
            running = false
        }
    }

    func stop() { task?.cancel(); running = false }

    nonisolated static func reverseName(_ ip: String) -> String? {
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }
        #if canImport(Darwin)
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let ok = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                getnameinfo(sa, socklen_t(MemoryLayout<sockaddr_in>.size), &buf, socklen_t(buf.count), nil, 0, NI_NAMEREQD)
            }
        }
        guard ok == 0 else { return nil }
        let name = String(cString: buf)
        return name == ip ? nil : Sanitize.deviceName(name, max: 44)
    }
}

// MARK: - Port-Scanner

struct ScanPort: Identifiable, Hashable {
    var id: Int { port }
    let port: Int
    let name: String
    let risk: Int        // 0 = normal, 1 = aufpassen, 2 = heikel
    let explain: String
}

enum PortCatalog {
    static let common: [ScanPort] = [
        ScanPort(port: 21, name: "FTP", risk: 2, explain: "Dateiübertragung im Klartext – Kennwörter sind mitlesbar."),
        ScanPort(port: 22, name: "SSH", risk: 1, explain: "Fernzugriff auf die Kommandozeile. Verschlüsselt, aber ein beliebtes Angriffsziel."),
        ScanPort(port: 23, name: "Telnet", risk: 2, explain: "Fernzugriff komplett im Klartext. Hat heute nichts mehr zu suchen."),
        ScanPort(port: 53, name: "DNS", risk: 0, explain: "Namensauflösung. Auf einem Router normal."),
        ScanPort(port: 80, name: "Weboberfläche", risk: 1, explain: "Unverschlüsselte Webseite, oft ein Gerätemenü."),
        ScanPort(port: 139, name: "NetBIOS", risk: 2, explain: "Alte Windows-Dateifreigabe."),
        ScanPort(port: 443, name: "HTTPS", risk: 0, explain: "Verschlüsselte Weboberfläche."),
        ScanPort(port: 445, name: "Dateifreigabe (SMB)", risk: 2, explain: "Windows-Freigaben. Über das Internet erreichbar hochgefährlich."),
        ScanPort(port: 515, name: "Drucker (LPD)", risk: 0, explain: "Druckerdienst."),
        ScanPort(port: 548, name: "Apple-Dateifreigabe", risk: 1, explain: "AFP-Freigabe."),
        ScanPort(port: 554, name: "Kamera-Stream (RTSP)", risk: 2, explain: "Videostream, oft von Überwachungskameras – häufig ohne Kennwort."),
        ScanPort(port: 631, name: "Drucker (IPP)", risk: 0, explain: "Moderner Druckerdienst."),
        ScanPort(port: 1883, name: "Smart Home (MQTT)", risk: 1, explain: "Nachrichtendienst für Smart-Home-Geräte."),
        ScanPort(port: 3389, name: "Windows-Fernsteuerung", risk: 2, explain: "Remote Desktop. Eines der meistangegriffenen Ziele überhaupt."),
        ScanPort(port: 5000, name: "NAS / UPnP", risk: 1, explain: "Oft ein NAS-Menü oder UPnP-Dienst."),
        ScanPort(port: 5060, name: "Telefonie (SIP)", risk: 1, explain: "Internettelefonie."),
        ScanPort(port: 5900, name: "Bildschirmfreigabe (VNC)", risk: 2, explain: "Fernsteuerung des Bildschirms – oft ohne Kennwort."),
        ScanPort(port: 8008, name: "Chromecast", risk: 0, explain: "Google-Streaming-Dienst."),
        ScanPort(port: 8080, name: "Web (alternativ)", risk: 1, explain: "Zweite Weboberfläche, oft ein Verwaltungsmenü."),
        ScanPort(port: 8443, name: "HTTPS (alternativ)", risk: 0, explain: "Verschlüsseltes Verwaltungsmenü."),
        ScanPort(port: 9100, name: "Drucker (roh)", risk: 1, explain: "Direkter Druckerzugang ohne Anmeldung."),
        ScanPort(port: 32400, name: "Plex", risk: 0, explain: "Medienserver.")
    ]
}

struct OpenPort: Identifiable, Hashable {
    var id: Int { info.port }
    let info: ScanPort
    let ms: Double
}

@MainActor @Observable
final class PortScanner {
    var target = ""
    var open: [OpenPort] = []
    var progress = 0.0
    var running = false
    var done = false
    private var task: Task<Void, Never>?

    func start(_ ip: String) {
        task?.cancel()
        target = ip
        open = []
        progress = 0
        done = false
        running = true
        task = Task {
            let ports = PortCatalog.common
            var found: [OpenPort] = []
            var count = 0
            await withTaskGroup(of: OpenPort?.self) { group in
                for p in ports {
                    group.addTask {
                        guard let ms = await Probes.tcpConnect(host: ip, port: UInt16(p.port),
                                                               timeout: 1.2, resolve: false) else { return nil }
                        return OpenPort(info: p, ms: ms)
                    }
                }
                for await r in group {
                    count += 1
                    progress = Double(count) / Double(ports.count)
                    if let r { found.append(r); open = found.sorted { $0.info.port < $1.info.port } }
                }
            }
            done = true
            running = false
        }
    }

    func stop() { task?.cancel(); running = false }

    var worstRisk: Int { open.map(\.info.risk).max() ?? 0 }
}

// MARK: - Wake on LAN

enum WakeOnLAN {
    /// Baut das „Magic Packet“: 6× 0xFF, dann 16× die MAC-Adresse
    static func magicPacket(mac: String) -> [UInt8]? {
        let hex = mac.uppercased().filter { $0.isHexDigit }
        guard hex.count == 12 else { return nil }
        var bytes: [UInt8] = []
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 2)
            guard let b = UInt8(hex[i..<j], radix: 16) else { return nil }
            bytes.append(b)
            i = j
        }
        var packet = [UInt8](repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet += bytes }
        return packet
    }

    /// Verschickt das Paket an die Rundrufadresse des eigenen Netzes
    @discardableResult
    static func send(mac: String, broadcast: String = "255.255.255.255", port: UInt16 = 9) -> Bool {
        guard let packet = magicPacket(mac: mac) else { return false }
        #if canImport(Darwin)
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        #else
        let fd = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #endif
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, broadcast, &addr.sin_addr) == 1 else { return false }
        #if canImport(Darwin)
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        let sent = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                packet.withUnsafeBufferPointer { buf in
                    sendto(fd, buf.baseAddress, buf.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        return sent > 0
    }

    /// Rundrufadresse aus der eigenen Adresse ableiten (Annahme /24)
    static func broadcastAddress(for localIP: String?) -> String {
        guard let ip = localIP else { return "255.255.255.255" }
        let p = ip.split(separator: ".")
        guard p.count == 4 else { return "255.255.255.255" }
        return "\(p[0]).\(p[1]).\(p[2]).255"
    }
}

// MARK: - Hersteller zur MAC-Adresse

enum OUI {
    /// Gängige Hersteller-Kennungen. Hilft, unbekannte Geräte im Netz einzuordnen.
    static let table: [String: String] = [
        "0000F0": "Samsung", "00041F": "Sony (PlayStation)", "00089B": "QNAP",
        "001018": "Broadcom", "001132": "Synology", "0011D8": "Asustor",
        "0013A9": "Sony (PlayStation)", "00155D": "Hyper-V", "001632": "Samsung",
        "00175C": "Sharp", "001788": "Philips Hue", "0017FA": "Microsoft (Xbox)",
        "0019C5": "Sony", "001A11": "Google", "001AA0": "Dell",
        "001B21": "Intel", "001B78": "HP", "001C14": "VMware",
        "001C42": "Parallels", "001D0F": "Amazon", "001D25": "Samsung",
        "001E75": "LG", "001E8F": "Canon", "001F16": "Lenovo",
        "001FE1": "Philips", "00219B": "Dell", "0024B2": "Netgear",
        "002673": "Canon", "005056": "VMware", "0050C2": "IEEE-Register",
        "00E04C": "Realtek", "04D4C4": "ASUS", "080027": "VirtualBox",
        "08960D": "AVM (FRITZ!)", "0C8112": "Espressif (ESP32)", "0C9D92": "Sony",
        "14BD61": "Apple", "1C3BF3": "TP-Link", "1C53F9": "Google",
        "1C872C": "ASUS", "240AC4": "Espressif (ESP32)", "244CE3": "AVM (FRITZ!)",
        "245EBE": "QNAP", "246F28": "Espressif (ESP32)", "2C4D54": "ASUS",
        "2CCF67": "Raspberry Pi", "347E5C": "Sonos", "3497F6": "ASUS",
        "38102B": "AVM (FRITZ!)", "386077": "Samsung", "3C0754": "Apple",
        "3C1E04": "LG", "3C37E6": "AVM (FRITZ!)", "3C5AB4": "Google",
        "3C71BF": "Espressif (ESP32)", "3C9509": "Intel", "3CD92B": "HP",
        "44650D": "Amazon (Echo)", "4CEFC0": "Amazon (Fire TV)", "5001BB": "Samsung",
        "50C7BF": "TP-Link", "50DCE7": "Amazon (Echo)", "54600A": "Google",
        "54EE75": "Lenovo", "5C4979": "AVM (FRITZ!)", "5CAAFD": "Sonos",
        "6805CA": "Intel", "68543D": "Amazon", "74C246": "Amazon",
        "7C1E52": "Microsoft (Xbox)", "7C2EBD": "AVM (FRITZ!)", "7CDFA1": "Espressif (ESP32)",
        "7CED8D": "Microsoft", "807D3A": "Espressif (ESP32)", "88A29E": "Raspberry Pi",
        "8C8590": "Apple", "8CC8CD": "Samsung", "9457A5": "HP",
        "94E6F7": "Intel", "9C0298": "Samsung", "9C04EB": "Apple",
        "9C5322": "TP-Link", "9C8E99": "AVM (FRITZ!)", "9CD36D": "Netgear",
        "A00460": "Netgear", "A0A8CD": "Intel", "A42BB0": "TP-Link",
        "A45D36": "HP", "A47733": "Google", "A4B197": "Apple",
        "A4CF12": "Espressif (ESP32)", "A81559": "LG", "A8667F": "Apple",
        "AC3A7A": "Roku", "ACBC32": "Apple", "ACDE48": "privat (Zufallsadresse)",
        "B083FE": "Dell", "B0A737": "Roku", "B0BE76": "TP-Link",
        "B4E62D": "Espressif (ESP32)", "B827EB": "Raspberry Pi", "B8E937": "Sonos",
        "BC8556": "Samsung", "C025E9": "TP-Link", "C06599": "Samsung",
        "C0EEFB": "OnePlus", "C4BE84": "Philips", "C80E14": "AVM (FRITZ!)",
        "C82A14": "Apple", "CC2D8C": "LG", "CC50E3": "Espressif (ESP32)",
        "D0817A": "Apple", "D4AE05": "Sonos", "D83ADD": "Raspberry Pi",
        "D8B122": "Roku", "D8BFC0": "Espressif (ESP32)", "D8EB46": "Google",
        "DC2B2A": "Apple", "DCA632": "Raspberry Pi", "E0286D": "AVM (FRITZ!)",
        "E4545A": "Lenovo", "E45F01": "Raspberry Pi", "E8DB84": "Espressif (ESP32)",
        "F01DBC": "Microsoft (Xbox)", "F0989D": "Apple", "F4F15A": "Apple",
        "F4F26D": "TP-Link", "F4F5D8": "Google", "F8042E": "Samsung",
        "F8BC12": "Dell", "FC0FE6": "Sony (PlayStation)", "FCA183": "Amazon"
    ]

    /// Liefert den Hersteller oder einen Hinweis auf eine Zufallsadresse
    static func vendor(for mac: String) -> String? {
        let hex = mac.uppercased().filter { $0.isHexDigit }
        guard hex.count >= 6 else { return nil }
        let prefix = String(hex.prefix(6))
        if let v = table[prefix] { return v }
        // Zweites Bit des ersten Bytes gesetzt = selbst vergebene (zufällige) Adresse
        if isRandom(mac) { return "Zufalls-Adresse (Privatsphäre-Funktion)" }
        return nil
    }

    /// Selbst vergebene Adresse: das zweite Bit des ersten Bytes ist gesetzt.
    /// iPhones, Android-Handys und Windows nutzen das, um nicht verfolgbar zu sein.
    static func isRandom(_ mac: String) -> Bool {
        let hex = mac.uppercased().filter { $0.isHexDigit }
        guard hex.count >= 2, let first = UInt8(hex.prefix(2), radix: 16) else { return false }
        return first & 0x02 != 0
    }
}
