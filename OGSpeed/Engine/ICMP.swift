import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

#if canImport(Darwin)
private let sockDgram = SOCK_DGRAM
private let sockRaw = SOCK_RAW
private let protoICMP = IPPROTO_ICMP
#else
private let sockDgram = Int32(SOCK_DGRAM.rawValue)
private let sockRaw = Int32(SOCK_RAW.rawValue)
private let protoICMP = Int32(IPPROTO_ICMP)
#endif

/// Echtes ICMP – dasselbe Verfahren, das „ping“ und „traceroute“ auf dem PC nutzen.
/// iOS erlaubt dafür einen Socket ohne Sonderrechte (SOCK_DGRAM mit IPPROTO_ICMP),
/// genau wie Apples eigenes Beispiel „SimplePing“.
enum ICMP {

    // MARK: Paketbau

    /// Internet-Prüfsumme nach RFC 1071
    static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var i = 0
        while i + 1 < bytes.count {
            sum &+= UInt32(bytes[i]) << 8 | UInt32(bytes[i + 1])
            i += 2
        }
        if i < bytes.count { sum &+= UInt32(bytes[i]) << 8 }
        while sum >> 16 != 0 { sum = (sum & 0xFFFF) &+ (sum >> 16) }
        return UInt16(truncatingIfNeeded: ~sum)
    }

    /// Echo-Anfrage (Typ 8) mit Kennung, Folgenummer und Erkennungsmuster
    static func echoRequest(identifier: UInt16, sequence: UInt16, payloadSize: Int = 24) -> [UInt8] {
        var p: [UInt8] = [8, 0, 0, 0]
        p += [UInt8(identifier >> 8), UInt8(identifier & 0xFF)]
        p += [UInt8(sequence >> 8), UInt8(sequence & 0xFF)]
        var payload = Array("OGSpeed".utf8)
        while payload.count < payloadSize { payload.append(UInt8(payload.count & 0xFF)) }
        p += payload.prefix(payloadSize)
        let c = checksum(p)
        p[2] = UInt8(c >> 8)
        p[3] = UInt8(c & 0xFF)
        return p
    }

    // MARK: Antwort auswerten

    enum Reply: Equatable {
        case echoReply(sequence: UInt16)        // Ziel hat geantwortet
        case timeExceeded(sequence: UInt16)     // Zwischenstation meldet „TTL abgelaufen“
        case unreachable(sequence: UInt16)      // nicht erreichbar
        case other
    }

    /// Je nach System liefert der Socket das Paket mit oder ohne IP-Kopf.
    static func stripIPHeader(_ data: [UInt8]) -> [UInt8] {
        guard let first = data.first, first >> 4 == 4 else { return data }
        let length = Int(first & 0x0F) * 4
        guard length >= 20, data.count > length else { return data }
        return Array(data[length...])
    }

    static func parse(_ raw: [UInt8]) -> Reply {
        let d = stripIPHeader(raw)
        guard d.count >= 8 else { return .other }
        let type = d[0]
        switch type {
        case 0:   // Echo Reply
            return .echoReply(sequence: UInt16(d[6]) << 8 | UInt16(d[7]))
        case 11, 3:
            // Im Rumpf steckt unser ursprüngliches Paket: IP-Kopf + die ersten 8 Bytes
            let body = Array(d.dropFirst(8))
            let inner = stripIPHeader(body)
            guard inner.count >= 8 else { return .other }
            let seq = UInt16(inner[6]) << 8 | UInt16(inner[7])
            return type == 11 ? .timeExceeded(sequence: seq) : .unreachable(sequence: seq)
        default:
            return .other
        }
    }

    // MARK: Socket

    /// Öffnet einen ICMP-Socket. Erst ohne Sonderrechte, sonst klassisch.
    static func openSocket() -> Int32 {
        var fd = socket(AF_INET, sockDgram, protoICMP)
        if fd < 0 { fd = socket(AF_INET, sockRaw, protoICMP) }
        return fd
    }

    static func address(_ ip: String) -> sockaddr_in? {
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }
        #if canImport(Darwin)
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        return addr
    }

    struct Hop {
        var ms: Double?
        var from: String?
        var reply: Reply = .other
    }

    /// Schickt ein Echo und wartet auf die Antwort. `ttl` = 0 bedeutet Standard.
    static func probe(fd: Int32, ip: String, sequence: UInt16, ttl: Int32 = 0,
                      timeout: Double = 1.5, identifier: UInt16 = 0xB1B1) -> Hop {
        guard var addr = address(ip) else { return Hop() }
        if ttl > 0 {
            var t = ttl
            setsockopt(fd, Int32(IPPROTO_IP), IP_TTL, &t, socklen_t(MemoryLayout<Int32>.size))
        }
        let whole = Int(timeout)
        let micro = Int((timeout - Double(whole)) * 1_000_000)
        #if canImport(Darwin)
        var tv = timeval(tv_sec: whole, tv_usec: Int32(micro))
        #else
        var tv = timeval(tv_sec: whole, tv_usec: micro)
        #endif
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        let packet = echoRequest(identifier: identifier, sequence: sequence)
        let start = DispatchTime.now()
        let sent = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                packet.withUnsafeBufferPointer { buf in
                    sendto(fd, buf.baseAddress, buf.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent > 0 else { return Hop() }

        let deadline = Date().addingTimeInterval(timeout)
        var buffer = [UInt8](repeating: 0, count: 1024)
        while Date() < deadline {
            var from = sockaddr_in()
            var fromLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let n = withUnsafeMutablePointer(to: &from) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    recvfrom(fd, &buffer, buffer.count, 0, sa, &fromLen)
                }
            }
            guard n > 0 else { break }
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
            let reply = parse(Array(buffer[0..<n]))
            // Antworten anderer Programme ignorieren
            switch reply {
            case .echoReply(let s), .timeExceeded(let s), .unreachable(let s):
                guard s == sequence else { continue }
            case .other:
                continue
            }
            var host = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &from.sin_addr, &host, socklen_t(INET_ADDRSTRLEN))
            return Hop(ms: ms, from: String(cString: host), reply: reply)
        }
        return Hop()
    }
}

/// Bequemer Einzel-Ping: Socket öffnen, ein Paket schicken, Antwortzeit zurück
enum ICMPPing {
    static func once(ip: String, timeout: Double = 1.0, sequence: UInt16 = 1) async -> Double? {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let fd = ICMP.openSocket()
                guard fd >= 0 else { cont.resume(returning: nil); return }
                defer { close(fd) }
                let hop = ICMP.probe(fd: fd, ip: ip, sequence: sequence, timeout: timeout)
                cont.resume(returning: hop.ms)
            }
        }
    }
}
