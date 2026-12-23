import Foundation

enum LinkError: Error { case malformed, unavailable }

enum Command: Equatable {
    case answer(String), ice(String), screen(Int), quality(Int)
}

// Bridge 只为 JSON answer 和 !candidate 追加换行。切屏与画质都是单字节。
struct Commands {
    private var line = Data()
    private var answered = false
    private var candidates = 0
    let control: Bool

    init(control: Bool) { self.control = control }

    mutating func consume(_ byte: UInt8) throws -> Command? {
        if answered && line.isEmpty {
            switch byte {
            case 49...52: return .screen(Int(byte - 49))
            case 65...68: return .quality(Int(byte - 65))
            case 33: break
            default: throw LinkError.malformed
            }
        }
        if byte != 10 {
            guard line.count < (answered ? 1025 : 65536) else { throw LinkError.malformed }
            line.append(byte)
            return nil
        }
        defer { line.removeAll(keepingCapacity: false) }
        if !answered {
            let sdp = try JSONDecoder().decode(String.self, from: line)
            let media = sdp.split(whereSeparator: { $0.isNewline }).filter { $0.hasPrefix("m=") }
            guard sdp.utf8.count <= 32768, sdp.hasPrefix("v=0"), !sdp.contains("\0"),
                  media.count == (control ? 2 : 1), media[0].hasPrefix("m=video "),
                  !control || media[1].hasPrefix("m=application ") else { throw LinkError.malformed }
            answered = true
            return .answer(sdp)
        }
        guard candidates < 32, let ice = String(data: line.dropFirst(), encoding: .ascii),
              Self.validICE(ice) else { throw LinkError.malformed }
        candidates += 1
        return .ice(ice)
    }

    static func validICE(_ value: String) -> Bool {
        value.hasPrefix("candidate:") && value.utf8.count <= 1024 &&
        value.utf8.allSatisfy { (32...126).contains($0) }
    }
}

struct Quality {
    let width: Int
    let height: Int
    let fps: Int

    init(width: Int, height: Int, level: Int) {
        let (long, short, rate) = [(1920,1080,60),(1280,720,30),(960,540,24),(640,360,15)][level]
        let (w,h) = width >= height ? (long,short) : (short,long)
        let ratio = min(1.0, Double(w) / Double(max(width,1)), Double(h) / Double(max(height,1)))
        self.width = max(2, Int(Double(width) * ratio) & ~1)
        self.height = max(2, Int(Double(height) * ratio) & ~1)
        self.fps = rate
    }
}

enum Control: Equatable {
    case move(Int,Int), scroll(Int), click, right, down, up
    case key(Int,Int), text(String), paste(String)

    init?(_ raw: String) {
        guard !raw.contains("\0") else { return nil }
        if raw.hasPrefix("t ") || raw.hasPrefix("p ") {
            let paste = raw.hasPrefix("p ")
            let text = String(raw.dropFirst(2))
            guard !text.isEmpty, text.utf8.count <= (paste ? 4096 : 256) else { return nil }
            self = paste ? .paste(text) : .text(text)
            return
        }
        guard raw.utf8.count <= 24 else { return nil }
        let parts = raw.components(separatedBy: " ")
        switch raw {
        case "l": self = .click
        case "r": self = .right
        case "d": self = .down
        case "u": self = .up
        default:
            guard parts.count >= 2, let x = Int(parts[1]) else { return nil }
            if parts[0] == "s", parts.count == 2, (1...8).contains(x.magnitude) {
                self = .scroll(x)
            } else if parts.count == 3, let y = Int(parts[2]) {
                if parts[0] == "m", x.magnitude <= 512, y.magnitude <= 512 { self = .move(x,y) }
                else if parts[0] == "k", (0...15).contains(x), (0...0x110ffff).contains(y) {
                    self = .key(x,y)
                } else { return nil }
            } else { return nil }
        }
    }
}
