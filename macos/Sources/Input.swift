import AppKit
import ApplicationServices

// 输入仅在本机明确同意且 WebRTC 已连接后处理。剪贴板只写入。
final class Input {
    private var dragging = false
    private var lastDrag: TimeInterval = 0
    private static let keys: [Int: CGKeyCode] = [
        0xff08:51,0xff09:48,0xff0d:36,0xff1b:53,0xff50:115,0xff51:123,0xff52:126,
        0xff53:124,0xff54:125,0xff55:116,0xff56:121,0xff57:119,0xff63:114,0xffff:117,
        0xffbe:122,0xffbf:120,0xffc0:99,0xffc1:118,0xffc2:96,0xffc3:97,
        0xffc4:98,0xffc5:100,0xffc6:101,0xffc7:109,0xffc8:103,0xffc9:111
    ]
    private static let letters: [CGKeyCode] = [
        0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6
    ]

    func release() {
        if dragging { mouse(.leftMouseUp); dragging = false }
    }

    func expireDrag() {
        if ProcessInfo.processInfo.systemUptime - lastDrag > 3 { release() }
    }

    private func mouse(_ type: CGEventType, _ button: CGMouseButton = .left, _ location: CGPoint? = nil) {
        guard let point = location ?? CGEvent(source: nil)?.location else { return }
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                mouseButton: button)?.post(tap: .cghidEventTap)
    }

    private func tap(_ key: CGKeyCode, flags: CGEventFlags = [], text: String? = nil) {
        for down in [true,false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { continue }
            event.flags = flags
            if let text {
                let units = Array(text.utf16)
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            event.post(tap: .cghidEventTap)
        }
    }

    func apply(_ event: Control, paste: Bool) {
        guard AXIsProcessTrusted() else { release(); return }
        switch event {
        case let .move(x,y):
            guard var point = CGEvent(source: nil)?.location else { return }
            point.x += CGFloat(x)
            point.y += CGFloat(y)
            if dragging { lastDrag = ProcessInfo.processInfo.systemUptime }
            mouse(dragging ? .leftMouseDragged : .mouseMoved, .left, point)
        case let .scroll(y):
            CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                    wheel1: Int32(-y), wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
        case .click: release(); mouse(.leftMouseDown); mouse(.leftMouseUp)
        case .right: release(); mouse(.rightMouseDown,.right); mouse(.rightMouseUp,.right)
        case .down:
            if !dragging { mouse(.leftMouseDown) }
            dragging = true
            lastDrag = ProcessInfo.processInfo.systemUptime
        case .up: release()
        case let .key(mask,key):
            var flags: CGEventFlags = []
            if mask & 1 != 0 { flags.insert(.maskControl) }
            if mask & 2 != 0 { flags.insert(.maskAlternate) }
            if mask & 4 != 0 { flags.insert(.maskShift) }
            if mask & 8 != 0 { flags.insert(.maskCommand) }
            if let code = Self.keys[key] { tap(code,flags: flags) }
            else if (97...122).contains(key | 32) && !flags.isEmpty {
                tap(Self.letters[(key | 32)-97],flags: flags)
            } else if (32...255).contains(key) || key >= 0x01000000,
                      let scalar = UnicodeScalar(key & 0x00ffffff),
                      !CharacterSet.controlCharacters.contains(scalar) {
                tap(0,flags: flags,text: String(scalar))
            }
        case let .text(text):
            for c in text.unicodeScalars {
                switch c.value {
                case 10,13: tap(36)
                case 9: tap(48)
                default: if !CharacterSet.controlCharacters.contains(c) { tap(0,text:String(c)) }
                }
            }
        case let .paste(text):
            guard paste else { return }
            NSPasteboard.general.clearContents()
            if NSPasteboard.general.setString(text, forType:.string) { tap(9,flags:.maskCommand) }
        }
    }
}
