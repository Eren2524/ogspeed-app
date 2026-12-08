# Änderungen

## 1.6
- „Netzwerk-Sicherheit“ wird zum Sicherheits-Labor: über 25 Prüfungen in einem Durchgang, mit Punktzahl von 0 bis 100
- Verschlüsselung: Zertifikate von Apple, Google, Cloudflare und Wikipedia gegengeprüft, TLS-Version
- DNS: gefälschte Fehlerseiten, DNSSEC-Prüfung, Rebind-Schutz des Routers, DNS-Server im Ausland
- Verbindung: Ruf deiner IP (Sperrlisten, Proxy, Rechenzentrum), IPv6-Datenschutz
- Router: 16 typische Dienste abgeklopft (Telnet, FTP, Fernwartung …), UPnP, unverschlüsseltes Router-Menü
- Geräte im Netz: Suche per Bonjour mit Liste, Warnung bei SSH, VNC & Co., Gäste-Trennung in fremden WLANs
- Mobilfunk: 2G-Warnung (Fake-Masten), 5G-Standalone-Erkennung; Hotspot: eigener Hotspot und fremder Hotspot erkannt
- iPhone: Gerätecode, iOS-Version gegen Apples offizielle Liste, Uhrzeit-Abweichung
- Jede Prüfung und jeder Messwert mit Erklärung in Alltagssprache, dazu Legende

## 1.7
- Privacy Manifest für App und Widget ergänzt (seit Mai 2024 Pflicht für den App Store)
- Export-Compliance im Info.plist hinterlegt
- Symbole abgesichert: fehlt ein Symbol auf einer iOS-Version, wird ein vorhandenes genommen
- Marken-Symbole durch neutrale ersetzt
- Datenschutzerklärung und Support-Seite unter docs/ ergänzt
- Checklisten STORE.md und ANDROID.md für die Veröffentlichung

## 1.5
- Bei jedem Speedtest läuft jetzt automatisch ein Sicherheits-Check des Netzwerks mit – ohne Extra-Wartezeit
- Erkennt aufgebrochene Verschlüsselung (fremder Zertifikats-Aussteller), umgeleitetes DNS, eingetragene Proxys und Netze, die Antworten verändern
- Mit FRITZ!Box zusätzlich: WLAN-Verschlüsselung, offene Portfreigaben und neue, unbekannte Geräte im WLAN
- Rotes Warnbanner oben im Ergebnis, Vibration bei Gefahr, Warnsymbol im Verlauf
- Jeder Befund mit Erklärung und konkretem Lösungsvorschlag
- Neuer Bildschirm „Netzwerk-Sicherheit“ für den Check ohne Speedtest

## 1.4
- Neue Rubrik VPN: erkennt automatisch, ob ein Tunnel aktiv ist, und prüft ihn
- Prüfbericht mit Nachweis: Ausgangsserver mit Land, Stadt und Betreiber, Vergleich zum Zustand ohne VPN, DNS-Leck-Test, Verschlüsselung, Verbindungsart
- Tempo-Vergleich mit und ohne VPN samt Tempoverlust in Prozent
- Einrichtungs-Assistent für NordVPN (NordLynx, Auto-Verbindung, Kill Switch, Bedrohungsschutz)
- Einrichtungs-Assistent für ein kostenloses VPN ins eigene Heimnetz über WireGuard in der FRITZ!Box, inklusive DS-Lite-Warnung
- Jeder Speedtest merkt sich, ob er durch einen Tunnel lief; im Verlauf mit Schloss markiert

## 1.3
- Test-Seite komplett neu im Stil von iOS: Abschnitte, Phasen-Anzeige für Reaktion/Download/Upload, Messwert-Kacheln und Listen statt Textwüste
- Deutlich mehr Daten: Jitter, Ping unter Last, Aussetzer, DNS-Antwort, WLAN-Signal und -Tempo, Datenverbrauch, Verhältnis Download zu Upload
- Neuer Abschnitt „Vergleich“: Abweichung zu den letzten 5 Tests, Bestwert, Anteil am gebuchten Tempo, Tageszeit
- Sicherheit: FRITZ!Box nur noch über HTTPS mit gemerktem Zertifikat, Kennwort nie über eine unverschlüsselte Verbindung
- Verlauf, Messpunkte und Raumfotos liegen verschlüsselt auf dem iPhone, Kennwort gerätegebunden im Schlüsselbund
- Namen werden über DNS-over-HTTPS aufgelöst: im WLAN ist nicht mehr sichtbar, welche Dienste OGSpeed prüft
- DNS-Turbo misst mit neutralen Zufallsnamen statt echter Dienste
- Neuer Bereich „Privatsphäre & Sicherheit“ mit allen Schaltern
- WLAN-Name bleibt standardmäßig aus geteilten Bildern heraus

## 1.2
- Router frei wählbar: FRITZ!Box, Telekom Speedport, Vodafone Station, EasyBox, o2 HomeBox, TP-Link, ASUS, Netgear oder andere – automatisch erkannt oder fest eingestellt
- WLAN-Tab zeigt für jeden Router die Verbindungsqualität (bei Speedport & Co. geschätzt über die Antwortzeit) und die optimalen Einstellungen zum Abhaken
- Telekom Speedport: Leitungstempo und Firmware live vom Router, ohne Passwort
- Einstellungen: neuer Bereich „Router & Anbieter“ statt nur FRITZ!Box

## 1.1
- Neuer Tab „Netz“ mit automatischer Netz-Erkennung: Anbieter (Telekom, Vodafone, o2, 1&1 …), Router-Modell, DSL/Kabel/Mobilfunk, IPv6 und DS-Lite-Check mit NAT-Prognose für PS5/Xbox
- „Maximum rausholen“: Insider-Einstellungen für FRITZ!Box, Telekom Speedport, Vodafone Station, o2 HomeBox und andere Router, dazu Anbieter-, PS5-, iPhone- und Mobilfunk-Tipps zum Abhaken
- Persönlicher Turbo-Plan mit den drei wichtigsten Tipps für dein Netz
- Werkzeuge: „Liegt's an mir?“ (Dienste-Check), Gaming-Radar mit Live-Ping, DNS-Turbo, Geräte im WLAN (FRITZ!Box)
- Speedtest-Ergebnis als Neon-Bild teilen

## 1.0
- Speedtest mit großem Neon-Ring: Ping, Jitter, Ping unter Last, Download, Upload, Aussetzer, DNS
- Ampel und Klartext: Gaming (Shooter, Koop/MMO, Remote Play & Cloud), Streaming, Videocalls & Musik, Downloads
- WLAN-Analyse mit echter Signalstärke über die FRITZ!Box, Live-Suche mit Geigerzähler-Ton
- Raum-Wärmekarte: Foto machen, Messpunkte antippen, bester Platz wird markiert
- Verlauf mit Graphen und „Wann ist dein Netz am schnellsten“
- Tarif-Check mit PDF-Protokoll, Störungs-Wächter mit Mitteilungen
- Widget, Siri-Kurzbefehle, Datensparmodus für Mobilfunk

## 1.8

**Neue Startseite „Start" im Apple-Look**
- Kopfkarte: aktuelle Verbindung, Router oder Anbieter, IP, VPN-Status, pulsierender Live-Punkt
- Sechs große Kacheln: Download, Upload, Reaktion, Sicherheits-Punktzahl (mit Ring), Geräte, VPN
- Jede Kachel vergleicht mit deinem eigenen Schnitt: „31 % unter deinem Schnitt"
- Warnkarten rutschen nach oben, sobald der Sicherheits-Check etwas Ernstes findet
- Verlaufskurve der letzten 14 Tests, Schnellzugriff auf Werkzeuge, Geräte, Sichtbarkeit, Raum-Karte
- Karten fliegen beim Öffnen nacheinander herein, Kacheln sinken auf Fingerdruck ein,
  Zahlen und Ringe zählen animiert hoch

**Tiefenprüfung der Sicherheit**
- Netzfilter-Profil: prüft, welche Dienste dieses Netz überhaupt durchlässt
- VPN-Tauglichkeit: ob WireGuard/NordLynx hier starten können (UDP-Test per STUN)
- Verschlüsseltes DNS: ob das Netz dich auf seinen eigenen Namensdienst zwingt
- Erreichbarkeit aus dem Internet: prüft die eigene öffentliche Adresse auf offene Verwaltungs-Zugänge
- FRITZ!Box tief: WPS, Stärke des WLAN-Kennworts (ohne es zu speichern), Gast-WLAN, Fernzugriff
- Echtheit des Netzes: merkt sich die Merkmale jedes WLANs und warnt, wenn sich jemand als dieses Netz ausgibt
- Gerätezustand: Bildschirmaufnahme, Debugger, Jailbreak-Spuren

**Geräte im Netz – für jeden Router**
- Eigene Netzsuche ohne Router-Zugang: klopft an allen 254 Adressen an (Ping, dann typische Ports)
- Hersteller jedes Geräts aus der Adresstabelle des iPhones, Zufallsadressen werden erkannt
- Namen und Dienste aus Bonjour (AirPlay, Chromecast, Drucker, HomeKit, SMB, SSH und 18 weitere)
- Geräteart wird erraten: Handy, Computer, Fernseher, Drucker, NAS, Konsole, Smart Home
- Jedes Gerät antippen: Dauerping mit Kurve, Jitter und Verlust, alle offenen Türen mit Erklärung,
  IP, MAC, Hersteller, Netzwerkname, IPv6 – alles kopierbar
- Funktionen pro Gerät: aufwecken (über FRITZ!Box auch aus dem Mobilfunk), Internetzugang sperren
  und freigeben, als bekannt merken, direkt im Ping- oder Port-Werkzeug öffnen
- Mit FRITZ!Box zusätzlich: gemeldeter Gerätetyp, Adressquelle und Restlaufzeit, LAN-Buchse,
  Verbindungstempo, verfügbare Updates, Signalstärke, Band und WLAN-Standard

**Werkzeugkasten**
- Ping mit echten ICMP-Paketen, Live-Kurve, Jitter und Paketverlust
- Traceroute mit jeder Station, Namensauflösung und Zeit pro Sprung
- Port-Scanner über 22 bekannte Dienste mit Risiko-Einschätzung in Klartext
- Gerät aufwecken per Magic Packet (Wake-on-LAN), Geräte speicherbar
- „Was andere über dich sehen“: der vollständige digitale Fingerabdruck

**Animationen und Optik**
- Datenstrom-Partikel hinter dem Ring, Richtung je nach Download/Upload
- Live-Kurve des Messverlaufs während des Tests
- Radar-Suchstrahl während der Sicherheitsprüfung
- Punktzahl-Ring zählt animiert hoch
- Konfetti bei neuer persönlicher Bestleistung
