import Foundation
import Network

/// Prüft, ob UDP in diesem Netz überhaupt nach draußen darf.
/// Dafür wird ein STUN-Server gefragt – dasselbe Verfahren, das Spiele,
/// Videotelefonie und WireGuard-VPNs für die Verbindungsaufnahme nutzen.
enum STUN {
    static let servers = [("stun.l.google.com", UInt16(19302)), ("stun.cloudflare.com", UInt16(3478))]

    /// Bindungs-Anfrage nach RFC 5389
    static func request() -> (packet: Data, transaction: [UInt8]) {
        var tx = [UInt8]()
        for _ in 0..<12 { tx.append(UInt8.random(in: 0...255)) }
        var p: [UInt8] = [0x00, 0x01, 0x00, 0x00]              // Typ „Binding Request“, Länge 0
        p += [0x21, 0x12, 0xA4, 0x42]                           // magische Kennung
        p += tx
        return (Data(p), tx)
    }

    /// true = UDP kommt durch
    static func reachable(timeout: Double = 3) async -> Bool {
        for (host, port) in servers {
            if await query(host: host, port: port, timeout: timeout) { return true }
        }
        return false
    }

    private static func query(host: String, port: UInt16, timeout: Double) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            guard let p = NWEndpoint.Port(rawValue: port) else { cont.resume(returning: false); return }
            let conn = NWConnection(host: NWEndpoint.Host(host), port: p, using: .udp)
            let once = Once()
            let (packet, tx) = request()
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    conn.send(content: packet, completion: .contentProcessed { _ in })
                    conn.receiveMessage { data, _, _, _ in
                        var ok = false
                        if let d = data, d.count >= 20 {
                            let b = [UInt8](d)
                            // Antworttyp 0x0101 und gleiche Vorgangsnummer
                            ok = b[0] == 0x01 && b[1] == 0x01 && Array(b[8..<20]) == tx
                        }
                        once.run { cont.resume(returning: ok) }
                        conn.cancel()
                    }
                case .failed, .waiting:
                    once.run { cont.resume(returning: false) }
                    conn.cancel()
                default:
                    break
                }
            }
            conn.start(queue: DispatchQueue.global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                once.run { cont.resume(returning: false) }
                conn.cancel()
            }
        }
    }
}
