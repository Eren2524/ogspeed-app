import SwiftUI
import UIKit

/// Zeigt ungeschminkt, was eine beliebige Webseite über dieses Gerät erfährt,
/// sobald man sie aufruft – ohne jede Erlaubnis.
struct ExposureView: View {
    @State private var detector = NetDetector.shared
    @State private var items: [Item] = []
    @State private var loading = true
    @State private var reveal = false

    struct Item: Identifiable {
        let id = UUID()
        let icon: String
        let label: String
        let value: String
        let explain: String
        let hot: Bool      // besonders verräterisch
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header

                if loading {
                    VStack(spacing: 12) {
                        RadarSweep(color: Neon.purple).frame(width: 120, height: 120)
                        Text("sammle, was von dir nach außen sichtbar ist …")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
                    .glass()
                } else {
                    let hot = items.filter(\.hot)
                    let rest = items.filter { !$0.hot }
                    if !hot.isEmpty {
                        SectionLabel(title: "Das verrät dich am meisten")
                        list(hot)
                    }
                    SectionLabel(title: "Außerdem sichtbar")
                    list(rest)
                    footer
                }
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(NeonBackground())
        .navigationTitle("Was andere sehen")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "eye.fill").font(.title2).foregroundStyle(Neon.purple)
                Text("Dein digitaler Fingerabdruck").font(.headline)
            }
            Text("Das hier bekommt jede Webseite, die du aufrufst – ohne zu fragen, ohne Anmeldung, ohne Cookies. Zusammengenommen wirst du daran wiedererkannt, selbst im privaten Modus.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    private func list(_ rows: [Item]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, it in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: Sym.safe(it.icon))
                            .font(.footnote)
                            .foregroundStyle(it.hot ? Neon.magenta : Neon.cyan)
                            .frame(width: 20)
                        Text(it.label).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(it.value)
                            .font(.caption.monospaced())
                            .foregroundStyle(it.hot ? Neon.magenta : .primary)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                            .blur(radius: it.hot && !reveal ? 5 : 0)
                    }
                    Text(it.explain).font(.caption2).foregroundStyle(.secondary)
                        .padding(.leading, 30)
                }
                .padding(.vertical, 9)
                .onTapGesture { withAnimation(.snappy) { reveal.toggle() } }
                if i < rows.count - 1 { Divider().overlay(.white.opacity(0.07)) }
            }
        }
        .glass(radius: 20, padding: 14)
        .overlay(alignment: .topTrailing) {
            if rows.contains(where: \.hot) {
                Button { withAnimation(.snappy) { reveal.toggle() } } label: {
                    Image(systemName: reveal ? "eye.slash.fill" : "eye.fill")
                        .font(.caption).padding(8)
                        .background(.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("So machst du dich unsichtbarer", systemImage: "lock.shield.fill")
                .font(.subheadline.weight(.semibold))
            Text("VPN einschalten: deine Adresse und dein Standort werden durch die des VPN-Servers ersetzt. In Safari unter Einstellungen › Apps › Safari die Option gegen Tracking aktivieren. Und bei iCloud+ „Mail privat relayen“ und „iCloud Privat-Relay“ nutzen – das verbirgt deine Adresse auch ohne VPN.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    private func load() async {
        // Auf die laufende Erkennung warten, wenn sie noch nicht fertig ist
        for _ in 0..<20 where detector.identity == nil {
            try? await Task.sleep(for: .milliseconds(250))
        }
        let id = detector.identity
        var out: [Item] = []

        if let ip = id?.ipv4 {
            out.append(Item(icon: "globe", label: "Öffentliche Adresse", value: ip,
                            explain: "Deine Hausnummer im Internet. Jede aufgerufene Seite protokolliert sie – meist monatelang.",
                            hot: true))
        }
        if let ip6 = id?.ipv6 {
            out.append(Item(icon: "globe.badge.chevron.backward", label: "IPv6-Adresse", value: ip6,
                            explain: "Zweite Adresse, die oft länger gleich bleibt als die erste – dadurch besonders gut zum Wiedererkennen.",
                            hot: true))
        }
        if let p = id?.providerName {
            out.append(Item(icon: "antenna.radiowaves.left.and.right", label: "Anbieter", value: p,
                            explain: "Wer dich ins Internet bringt. Verrät auch, ob du im Mobilfunk oder am Festnetz hängst.", hot: false))
        }
        if let asn = id?.asn {
            out.append(Item(icon: "number.square", label: "Netzkennung", value: "AS\(asn)",
                            explain: "Die weltweit eindeutige Nummer deines Anbieternetzes.", hot: false))
        }
        if let city = id?.city {
            out.append(Item(icon: "mappin.and.ellipse", label: "Standort", value: city,
                            explain: "Aus deiner Adresse abgeleitet – oft stadtgenau, ohne dass du Ortungsdienste erlaubt hast.",
                            hot: true))
        }
        if let access = id?.access, access != .unbekannt {
            out.append(Item(icon: "cable.connector", label: "Anschlussart", value: access.rawValue,
                            explain: "Ob Kabel, DSL, Glasfaser oder Mobilfunk – daran erkennt man auch, wie schnell du bist.", hot: false))
        }
        if let mode = id?.ipv4Mode, mode != .unknown {
            out.append(Item(icon: "arrow.triangle.branch", label: "Adress-Art", value: mode.title,
                            explain: "Teilst du deine Adresse mit anderen Kunden deines Anbieters oder hast du sie allein?", hot: false))
        }
        out.append(Item(icon: "iphone", label: "Gerät & System", value: "\(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)",
                        explain: "Steht in jeder Anfrage deines Browsers. Verrät auch, ob Updates fehlen.", hot: false))
        let s = UIScreen.main.bounds
        out.append(Item(icon: "rectangle.on.rectangle", label: "Bildschirm",
                        value: "\(Int(s.width))×\(Int(s.height)) @\(Int(UIScreen.main.scale))x",
                        explain: "Zusammen mit Sprache und Zeitzone macht das deinen Browser aus Millionen heraus erkennbar.", hot: false))
        out.append(Item(icon: "character.bubble", label: "Sprachen",
                        value: Locale.preferredLanguages.prefix(3).joined(separator: ", "),
                        explain: "Verrät, wo du herkommst – auch wenn deine Adresse etwas anderes sagt.", hot: false))
        out.append(Item(icon: "clock", label: "Zeitzone", value: TimeZone.current.identifier,
                        explain: "Verrät deine Region. Passt sie nicht zur VPN-Adresse, fällt dein VPN sofort auf.", hot: false))
        let tunnel = VPNDetect.isActive
        out.append(Item(icon: tunnel ? "lock.fill" : "lock.open.fill",
                        label: "VPN aktiv", value: tunnel ? "ja" : "nein",
                        explain: tunnel
                            ? "Dein Verkehr läuft durch einen Tunnel. Oben steht die Adresse des VPN-Servers, nicht deine."
                            : "Du bist ohne Tunnel unterwegs: alles hier steht direkt mit deinem Anschluss in Verbindung.",
                        hot: false))
        items = out
        loading = false
    }
}
