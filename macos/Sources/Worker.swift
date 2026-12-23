import AppKit
import ScreenCaptureKit

func output(_ message: String) {
    FileHandle.standardOutput.write(Data((message + "\n").utf8))
}

func sessionAvailable() -> Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
          session[kCGSessionOnConsoleKey as String] as? Bool == true else { return false }
    return session["CGSSessionScreenIsLocked"] as? Bool != true
}

func finish(_ reason: String) -> Never {
    if !Thread.isMainThread {
        DispatchQueue.main.sync { finish(reason) }
    }
    (NSApp.delegate as? Worker)?.peer?.input.release()
    if !reason.isEmpty { output(reason) }
    exit(0)
}

// 与 Rust 父进程共用匿名管道，每个工作进程只允许一次本地授权。
final class Worker: NSObject, NSApplicationDelegate {
    var peer: Peer?
    private var screen: Screen?
    private let control = CommandLine.arguments.contains("--pointer")
    private var status: NSStatusItem?
    private var watchdog: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !CommandLine.arguments.contains("--resume") else { finish("no-grant") }
        guard sessionAvailable() else { finish("locked") }
        readCommands()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.willSleepNotification] {
            center.addObserver(self, selector: #selector(locked), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(locked),
            name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 85) {
            if self.peer?.live != true { finish("failed") }
        }
        Task { @MainActor in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                let displays = Array(content.displays.prefix(4))
                guard !displays.isEmpty else { finish("portal") }
                approve(displays)
            } catch { finish("denied") }
        }
    }

    @objc private func locked(_ note: Notification) { finish("locked") }
    @objc private func stop() { finish("interrupted") }

    private func approve(_ displays: [SCDisplay]) {
        let prompt = NSAlert()
        prompt.messageText = "允许已配对设备查看屏幕吗？"
        prompt.informativeText = control
            ? "远端请求控制整台 Mac。即使只共享一块屏幕，键鼠也能操作其他屏幕。仅对可信设备授权。"
            : "本次仅共享画面，不提供键鼠控制。可随时在菜单栏停止。"
        let selector = NSPopUpButton(frame: NSRect(x:0,y:0,width:300,height:28))
        for (index, display) in displays.enumerated() {
            selector.addItem(withTitle:"显示器 \(index+1)  ·  \(display.width) × \(display.height)")
        }
        if displays.count > 1 { selector.addItem(withTitle:"允许在以上显示器间切换") }
        let clipboard = NSButton(checkboxWithTitle: "允许远端写入剪贴板", target:nil, action:nil)
        let allowInput = control && AXIsProcessTrusted()
        if control && !allowInput { prompt.informativeText += "\n未授权辅助功能，本次仅可查看。" }
        let stack = NSStackView(views:[selector])
        stack.orientation = .vertical
        stack.alignment = .leading
        if allowInput { stack.addArrangedSubview(clipboard) }
        stack.frame.size = NSSize(width:300,height:allowInput ? 62 : 30)
        prompt.accessoryView = stack
        prompt.addButton(withTitle:"拒绝")
        prompt.addButton(withTitle:"仅查看")
        if allowInput { prompt.addButton(withTitle:"允许键鼠控制") }
        NSApp.activate(ignoringOtherApps:true)
        let answer = prompt.runModal()
        guard answer == .alertSecondButtonReturn || (allowInput && answer == .alertThirdButtonReturn)
        else { finish("denied") }
        guard sessionAvailable() else { finish("locked") }
        let rights = answer == .alertThirdButtonReturn ? (clipboard.state == .on ? 7 : 3) : 0
        let i = selector.indexOfSelectedItem
        guard i >= 0, i < selector.numberOfItems else { finish("denied") }
        let allowed = i == displays.count ? displays : [displays[i]]
        output("preparing \(allowed.count)")
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.title = rights == 0 ? "停止投屏" : "停止远程控制"
        item.button?.target = self
        item.button?.action = #selector(stop)
        status = item
        guard sessionAvailable() else { finish("locked") }

        let link = Peer(h264:CommandLine.arguments.contains("--h264"), rights:rights)
        let capture = Screen(source:link.source, displays:allowed)
        peer = link
        screen = capture
        capture.failure = { finish("failed") }
        capture.firstFrame = { [weak link] in
            link?.live = true
            output("live \(allowed.count) false")
        }
        link.connected = { capture.configure() }
        watchdog = Timer.scheduledTimer(withTimeInterval:0.5,repeats:true) { _ in
            guard sessionAvailable() else { finish("locked") }
            link.input.expireDrag()
            capture.refresh()
        }
        link.start(controlRequested: control)
    }

    private func readCommands() {
        let pointer = control
        DispatchQueue.global(qos:.userInitiated).async {
            var parser = Commands(control:pointer)
            do {
                while true {
                    let chunk = FileHandle.standardInput.availableData
                    if chunk.isEmpty { finish("") }
                    for byte in chunk {
                        guard let cmd = try parser.consume(byte) else { continue }
                        DispatchQueue.main.sync {
                            guard let peer = self.peer else { finish("failed") }
                            switch cmd {
                            case let .answer(sdp): peer.answer(sdp)
                            case let .ice(value): peer.add(value)
                            case let .screen(i): if peer.live { self.screen?.configure(display:i) }
                            case let .quality(i): if peer.live { self.screen?.configure(quality:i) }
                            }
                        }
                    }
                }
            } catch { finish("failed") }
        }
    }
}
