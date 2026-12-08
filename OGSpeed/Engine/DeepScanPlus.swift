import Foundation
import UIKit
#if canImport(Darwin)
import Darwin
#endif

/// Zusätzliche Prüfungen: Netzfilter, Erreichbarkeit von außen,
/// Router-Feineinstellungen, Echtheit des WLANs und Zustand des iPhones.
enum DeepScanPlus {

    static func run(connection: ConnectionKind, identity: NetIdentity?) async -> [SecurityFinding] {
        let home = connection == .wifi || connection == .wired

        async let filter = filterProfile()
        async let udp = STUN.reachable()
        async let dot = Probes.tcpConnect(host: "dns.quad9.net", port: 853, timeout: 3)
        async let outside = reachableFromOutside(identity)
        async let fritz = fritzDeep()

        var out: [SecurityFinding] = []
        let blocked = await filter
        let udpOK = await udp
        let dotOK = await dot != nil

        out.append(filterFinding(blocked))
        out.append(vpnFinding(udpOK: udpOK, blocked: blocked))
        out.append(encryptedDNSFinding(dotOK))
        if let f = await outside { out.append(f) }
        if home { out += await fritz }
        if home, let f = twinFinding(identity) { out.append(f) }
        out += deviceFindings()
        return out
    }

    // MARK: Was das Netz blockiert

    /// Bekannte Dienste, bei denen man zuverlässig prüfen kann, ob das Netz sie durchlässt
    private static let probes: [(port: UInt16, host: String, name: String)] = [
        (443, "cloudflare.com", "HTTPS"),
        (80, "example.com", "HTTP"),
        (22, "github.com", "SSH"),
        (25, "smtp.gmail.com", "E-Mail-Versand (SMTP)"),
        (587, "smtp.gmail.com", "E-Mail-Versand (gesichert)"),
        (993, "imap.gmail.com", "E-Mail-Abruf (IMAP)")
    ]

    private static func filterProfile() async -> [String] {
        await withTaskGroup(of: String?.self) { group in
            for p in probes {
                group.addTask {
                    let ok = await Probes.tcpConnect(host: p.host, port: p.port, timeout: 3) != nil
                    return ok ? nil : p.name
                }
            }
            var blocked: [String] = []
            for await b in group { if let b { blocked.append(b) } }
            return blocked.sorted()
        }
    }

    private static func filterFinding(_ blocked: [String]) -> SecurityFinding {
        if blocked.isEmpty {
            return SecurityFinding(key: "filterprofile", icon: "arrow.left.arrow.right", title: "Netz filtert nichts",
                                   value: "Alles offen",
                                   detail: "Alle geprüften Dienste sind erreichbar. Dieses Netz schränkt dich nicht ein und schneidet nichts ab.",
                                   severity: 0)
        }
        // Blockiertes SMTP ist bei Privatanschlüssen normal (Spam-Schutz)
        let onlyMail = blocked.allSatisfy { $0.contains("E-Mail") }
        return SecurityFinding(key: "filterprofile",
                               icon: onlyMail ? "envelope.badge.shield.half.filled" : "hand.raised.fill",
                               title: "Netz blockiert Dienste", value: "\(blocked.count) gesperrt",
                               detail: "Nicht erreichbar: \(blocked.joined(separator: ", ")). " + (onlyMail
                                    ? "Gesperrter Mailversand ist bei Privatanschlüssen üblich und dient dem Spam-Schutz."
                                    : "Das Netz greift aktiv ein und lässt nicht alles durch – typisch für Firmen-, Hotel- und Gäste-WLANs."),
                               advice: onlyMail ? nil : "In einem fremden Netz: Was hier gefiltert wird, wird oft auch mitgelesen. Nutze ein VPN.",
                               severity: onlyMail ? 0 : 1)
    }

    private static func vpnFinding(udpOK: Bool, blocked: [String]) -> SecurityFinding {
        if udpOK {
            return SecurityFinding(key: "vpnpossible", icon: "lock.open.rotation", title: "VPN ist hier möglich",
                                   value: "UDP erlaubt",
                                   detail: "Das Netz lässt UDP-Verbindungen nach außen zu. WireGuard und NordLynx brauchen genau das – dein VPN kann sich hier verbinden. Auch Online-Spiele und Videotelefonie laufen damit sauber.",
                                   severity: 0)
        }
        return SecurityFinding(key: "vpnpossible", icon: "lock.slash.fill", title: "VPN wird hier blockiert",
                               value: "UDP gesperrt",
                               detail: "Das Netz lässt keine UDP-Verbindungen nach außen. WireGuard und NordLynx können sich so nicht verbinden, Online-Spiele und Videotelefonie stocken. Netze, die UDP sperren, wollen meist mitlesen können.",
                               advice: "In der NordVPN-App auf ein Protokoll über TCP (OpenVPN TCP) umstellen – langsamer, kommt aber durch.",
                               severity: 2)
    }

    private static func encryptedDNSFinding(_ ok: Bool) -> SecurityFinding {
        if ok {
            return SecurityFinding(key: "dotopen", icon: "lock.doc", title: "Verschlüsseltes DNS erlaubt",
                                   value: "Frei",
                                   detail: "Du kannst einen verschlüsselten Namensdienst nutzen. Dann sieht der Netzbetreiber nicht mehr, welche Seiten du aufrufst.",
                                   severity: 0)
        }
        return SecurityFinding(key: "dotopen", icon: "lock.doc", title: "Verschlüsseltes DNS gesperrt",
                               value: "Blockiert",
                               detail: "Das Netz blockiert verschlüsselte Namensauflösung und zwingt dich damit auf seinen eigenen Namensdienst. So kann der Betreiber mitschreiben, welche Seiten du besuchst, und einzelne sperren.",
                               advice: "VPN einschalten – darin läuft die Namensauflösung wieder verschlüsselt.",
                               severity: 2)
    }

    // MARK: Von außen erreichbar?

    private static let adminPorts: [(UInt16, String)] = [
        (80, "Router-Menü (unverschlüsselt)"), (443, "Router-Menü"), (8089, "FRITZ!Box-Fernzugriff"),
        (22, "SSH"), (23, "Telnet"), (3389, "Windows-Fernsteuerung"), (5900, "Bildschirmfreigabe")
    ]

    /// Versucht, die eigene öffentliche Adresse von innen zu erreichen.
    /// Antwortet dort etwas, steht die Tür wirklich offen.
    private static func reachableFromOutside(_ identity: NetIdentity?) async -> SecurityFinding? {
        guard let ip = identity?.ipv4, identity?.ipv4Mode == .real else { return nil }
        let hits = await withTaskGroup(of: String?.self) { group -> [String] in
            for (port, name) in adminPorts {
                group.addTask {
                    await Probes.tcpConnect(host: ip, port: port, timeout: 2, resolve: false) != nil ? "\(name) (Port \(port))" : nil
                }
            }
            var found: [String] = []
            for await h in group { if let h { found.append(h) } }
            return found.sorted()
        }
        if hits.isEmpty {
            return SecurityFinding(key: "outside", icon: "lock.shield.fill", title: "Von außen dicht",
                                   value: "Keine Antwort",
                                   detail: "Unter deiner öffentlichen Adresse antwortet keiner der typischen Verwaltungs-Zugänge. Von außen findet ein Angreifer hier keine offene Tür.",
                                   severity: 0)
        }
        return SecurityFinding(key: "outside", icon: "exclamationmark.octagon.fill",
                               title: "Aus dem Internet erreichbar!", value: "\(hits.count) offen",
                               detail: "Unter deiner öffentlichen Adresse antworten: \(hits.joined(separator: ", ")). Das ist aus dem ganzen Internet erreichbar – automatisierte Angriffe suchen genau danach, rund um die Uhr.",
                               advice: "Sofort prüfen: Router › Internet › Freigaben. Fernzugriff und alle Freigaben abschalten, die du nicht brauchst.",
                               severity: 3)
    }

    // MARK: FRITZ!Box-Feinheiten

    private static func fritzDeep() async -> [SecurityFinding] {
        guard let c = FritzClient.fromPrefs() else { return [] }
        var out: [SecurityFinding] = []

        if let wps = try? await c.wpsActive() {
            out.append(wps
                ? SecurityFinding(key: "wps", icon: "button.programmable", title: "WPS ist eingeschaltet",
                                  value: "Aktiv",
                                  detail: "Mit WPS kann man sich per Knopfdruck ins WLAN einbuchen. Bequem – aber wer kurz an deinen Router kommt, ist drin, und ältere Verfahren lassen sich errechnen.",
                                  advice: "FRITZ!Box › WLAN › Sicherheit › WPS abschalten, wenn du es nicht brauchst.",
                                  severity: 1)
                : SecurityFinding(key: "wps", icon: "checkmark.shield.fill", title: "WPS aus", value: "Aus",
                                  detail: "Die Knopfdruck-Anmeldung ist deaktiviert. So kommt niemand ohne Kennwort ins WLAN.",
                                  severity: 0))
        }

        if let k = try? await c.wlanKeyStrength() {
            out.append(keyFinding(length: k.length, classes: k.classes))
        }

        if let remote = await c.remoteAccessEnabled() {
            out.append(remote
                ? SecurityFinding(key: "fritzremote", icon: "globe.badge.chevron.backward",
                                  title: "Router-Menü aus dem Internet erreichbar", value: "Fernzugriff an",
                                  detail: "Deine FRITZ!Box erlaubt die Anmeldung aus dem Internet. Das ist praktisch für unterwegs, aber jeder weltweit kann die Anmeldeseite sehen und Kennwörter durchprobieren.",
                                  advice: "Wenn du es nicht brauchst: Internet › Freigaben › FRITZ!Box-Dienste › Internetzugriff abschalten. Sonst unbedingt ein langes Kennwort und Zwei-Faktor einschalten.",
                                  severity: 2)
                : SecurityFinding(key: "fritzremote", icon: "checkmark.shield.fill", title: "Kein Fernzugriff",
                                  value: "Aus",
                                  detail: "Das Router-Menü ist nur aus deinem Heimnetz erreichbar. Genau so soll es sein.",
                                  severity: 0))
        }

        if let guest = await c.guestWLANActive() {
            out.append(SecurityFinding(key: "guestwlan", icon: "person.2.badge.key",
                                       title: guest ? "Gast-WLAN läuft" : "Kein Gast-WLAN",
                                       value: guest ? "An" : "Aus",
                                       detail: guest
                                        ? "Besucher landen in einem getrennten Netz und kommen nicht an deine Geräte. Ideal auch für Smart-Home-Geräte, denen du nicht ganz traust."
                                        : "Du hast kein Gast-WLAN eingerichtet. Besucher und smarte Geräte hängen damit direkt bei deinen eigenen Geräten im Netz.",
                                       advice: guest ? nil : "FRITZ!Box › WLAN › Gastzugang einschalten und Besucher sowie Smart-Home-Geräte dorthin legen.",
                                       severity: guest ? 0 : 1))
        }
        return out
    }

    static func keyFinding(length: Int, classes: Int) -> SecurityFinding {
        // Bewertung ohne das Kennwort selbst zu speichern oder zu zeigen
        let severity: Int
        let text: String
        if length < 12 {
            severity = 3
            text = "Dein WLAN-Kennwort hat nur \(length) Zeichen. Eine moderne Grafikkarte probiert Milliarden Möglichkeiten pro Sekunde durch – so kurze Kennwörter fallen in Stunden bis Tagen."
        } else if length < 16 || classes < 2 {
            severity = 2
            text = "Dein WLAN-Kennwort hat \(length) Zeichen und \(classes) Zeichenart\(classes == 1 ? "" : "en"). Das ist knapp. Ab 20 Zeichen ist es praktisch nicht mehr zu knacken."
        } else if length < 20 {
            severity = 1
            text = "Dein WLAN-Kennwort hat \(length) Zeichen – solide. Die Werkskennwörter von AVM haben 20 Ziffern und gelten als sicher."
        } else {
            severity = 0
            text = "Dein WLAN-Kennwort hat \(length) Zeichen. Das ist durch Ausprobieren nicht zu knacken."
        }
        return SecurityFinding(key: "wlankey",
                               icon: severity >= 2 ? "key.slash.fill" : "key.fill",
                               title: "Stärke des WLAN-Kennworts",
                               value: "\(length) Zeichen",
                               detail: text + " OGSpeed liest das Kennwort nur zum Bewerten aus und speichert oder zeigt es nie.",
                               advice: severity >= 2 ? "FRITZ!Box › WLAN › Sicherheit: ein längeres Kennwort vergeben. Danach alle Geräte neu verbinden." : nil,
                               severity: severity)
    }

    // MARK: Ist das WLAN noch dasselbe?

    private static let fingerprintKey = "netFingerprints"

    /// Merkt sich pro Netz, wie Router und Namensdienst aussehen.
    /// Ändert sich das plötzlich, gibt sich womöglich jemand als dein Netz aus.
    static func fingerprint(_ id: NetIdentity?) -> (name: String, print: String)? {
        guard let id, let gateway = id.router?.address ?? id.localIP else { return nil }
        let name = id.networkKey
        var parts = [gateway]
        if let v = id.router?.vendor.rawValue { parts.append(v) }
        if let m = id.router?.model { parts.append(m) }
        if let asn = id.asn { parts.append("AS\(asn)") }
        return (name, parts.joined(separator: "|"))
    }

    private static func twinFinding(_ id: NetIdentity?) -> SecurityFinding? {
        guard let fp = fingerprint(id) else { return nil }
        let d = UserDefaults.standard
        var store = d.dictionary(forKey: fingerprintKey) as? [String: String] ?? [:]
        guard let known = store[fp.name] else {
            store[fp.name] = fp.print
            d.set(store, forKey: fingerprintKey)
            return SecurityFinding(key: "twin", icon: "checkmark.seal", title: "Netz neu erfasst",
                                   value: "Merkmale gespeichert",
                                   detail: "OGSpeed hat sich gemerkt, wie dieses Netz aussieht: Router, Hersteller und Anbieter. Ab jetzt fällt auf, wenn sich jemand als dieses Netz ausgibt.",
                                   severity: 0)
        }
        if known == fp.print {
            return SecurityFinding(key: "twin", icon: "checkmark.shield.fill", title: "Netz ist echt",
                                   value: "Unverändert",
                                   detail: "Router, Hersteller und Anbieter sind genau wie beim letzten Mal. Es ist dasselbe Netz wie zuvor.",
                                   severity: 0)
        }
        store[fp.name] = fp.print
        d.set(store, forKey: fingerprintKey)
        return SecurityFinding(key: "twin", icon: "person.fill.questionmark",
                               title: "Dieses Netz hat sich verändert", value: "Andere Merkmale",
                               detail: "Das Netz heißt gleich wie zuvor, aber Router oder Anbieter sind andere. Harmlos nach einem Routertausch oder Umzug – andernfalls kann es ein nachgebautes WLAN sein, das deinen Verkehr abfangen will.",
                               advice: "Wenn du nichts geändert hast: trenne dich, nutze mobile Daten und verbinde dich nur mit VPN.",
                               severity: 2)
    }

    // MARK: Zustand des iPhones

    private static func deviceFindings() -> [SecurityFinding] {
        var out: [SecurityFinding] = []

        let captured = UIScreen.main.isCaptured
        let mirrored = UIScreen.screens.count > 1
        if captured || mirrored {
            out.append(SecurityFinding(key: "capture", icon: "record.circle",
                                       title: captured ? "Bildschirm wird aufgezeichnet" : "Bildschirm wird gespiegelt",
                                       value: captured ? "Aufnahme läuft" : "Zweites Display",
                                       detail: captured
                                        ? "Gerade läuft eine Bildschirmaufnahme oder Übertragung. Alles, was du hier siehst – auch Kennwörter – wird mit aufgezeichnet."
                                        : "Dein Bildschirm wird auf ein zweites Gerät übertragen. Achte darauf, wer mitsieht.",
                                       advice: "Aufnahme oder Übertragung im Kontrollzentrum beenden.",
                                       severity: 2))
        } else {
            out.append(SecurityFinding(key: "capture", icon: "checkmark.shield.fill", title: "Bildschirm privat",
                                       value: "Keine Aufnahme",
                                       detail: "Es läuft keine Bildschirmaufnahme und keine Übertragung auf ein anderes Gerät.",
                                       severity: 0))
        }

        if debuggerAttached() {
            out.append(SecurityFinding(key: "debugger", icon: "ladybug.fill", title: "Fremdzugriff auf die App",
                                       value: "Debugger aktiv",
                                       detail: "An diese App ist ein Entwickler-Werkzeug angehängt. Damit lässt sich der Speicher mitlesen. Normal nur während der Entwicklung – sonst ein Warnzeichen.",
                                       advice: "iPhone neu starten und prüfen, welche Profile installiert sind.",
                                       severity: 2))
        }

        let marks = jailbreakMarks()
        if marks > 0 {
            out.append(SecurityFinding(key: "jailbreak", icon: "lock.trianglebadge.exclamationmark.fill",
                                       title: "Systemschutz aufgehoben", value: "\(marks) Anzeichen",
                                       detail: "Dieses iPhone zeigt Spuren eines Jailbreaks. Apps können dann aus ihrem geschützten Bereich ausbrechen und sich gegenseitig auslesen – auch Kennwörter und Banking-Apps.",
                                       advice: "Auf einem Gerät für Alltag und Banking solltest du den Originalzustand wiederherstellen.",
                                       severity: 3))
        } else {
            out.append(SecurityFinding(key: "jailbreak", icon: "checkmark.shield.fill", title: "Systemschutz aktiv",
                                       value: "Unverändert",
                                       detail: "Keine Spuren eines Jailbreaks. Apps bleiben in ihrem geschützten Bereich und können sich nicht gegenseitig auslesen.",
                                       severity: 0))
        }
        return out
    }

    static func debuggerAttached() -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
    }

    /// Typische Spuren eines Jailbreaks. Mehrere Treffer machen es eindeutig.
    static func jailbreakMarks() -> Int {
        var marks = 0
        let paths = ["/Applications/Cydia.app", "/Applications/Sileo.app", "/Applications/Zebra.app",
                     "/usr/sbin/sshd", "/bin/bash", "/etc/apt", "/private/var/lib/apt",
                     "/usr/libexec/cydia", "/var/jb"]
        for p in paths where FileManager.default.fileExists(atPath: p) { marks += 1 }
        // Schreibversuch außerhalb des geschützten Bereichs
        let probe = "/private/ogspeed_test.txt"
        if (try? "x".write(toFile: probe, atomically: true, encoding: .utf8)) != nil {
            marks += 2
            try? FileManager.default.removeItem(atPath: probe)
        }
        return marks
    }
}
