import AppKit
import ApplicationServices
import ServiceManagement

// 菜单进程只负责已配置的 Bridge。工作进程单独启动，不递归拉起服务。
final class Menu: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var child: Process?
    private let settings = UserDefaults.standard
    private var state = "已停止"
    private var quitting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.title = "Docklet"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func action(_ text: String, _ selector: Selector? = nil) {
            let entry = menu.addItem(withTitle:text, action:selector, keyEquivalent:"")
            entry.target = self
        }
        action("Bridge · " + state)
        if child != nil {
            action("停止 Bridge 和投屏", #selector(stop))
        } else {
            action("启动 Bridge", #selector(start))
            action("选择配置文件…", #selector(config))
            action("选择已配对的身份目录…", #selector(identity))
            action("清除路径设置", #selector(reset))
        }
        menu.addItem(.separator())
        action(CGPreflightScreenCaptureAccess() ? "屏幕录制已授权" : "授权屏幕录制…", #selector(recording))
        action(AXIsProcessTrusted() ? "辅助功能已授权" : "授权辅助功能…", #selector(accessibility))
        menu.addItem(.separator())
        let login = SMAppService.mainApp.status == .enabled
        action(login ? "取消登录时打开菜单栏" : "登录时打开菜单栏", #selector(toggleLogin))
        action("退出 Docklet", #selector(quit))
    }

    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() }
            else if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            else { try service.register() }
        } catch { NSAlert(error:error).runModal() }
    }
    @objc private func recording() { _ = CGRequestScreenCaptureAccess() }
    @objc private func accessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func config() { choose("config", folder:false) }
    @objc private func identity() { choose("identity", folder:true) }
    @objc private func reset() {
        for key in ["identity","config"] { settings.removeObject(forKey:key) }
        state = "已停止"
    }

    private func choose(_ key: String, folder: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !folder
        panel.canChooseDirectories = folder
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { settings.set(url.path,forKey:key) }
    }

    @objc private func start() {
        guard child == nil else { return }
        let process = Process()
        process.executableURL = Bundle.main.executableURL?.deletingLastPathComponent()
            .appendingPathComponent("sidekick-bridge")
        var args = ["serve"]
        if let config = settings.string(forKey:"config") { args += ["--config",config] }
        let identity = settings.string(forKey:"identity")
        if let identity { args += ["--relay-dir",identity] }
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
        process.environment = env
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { task in
            DispatchQueue.main.async {
                self.child = nil
                self.state = task.terminationStatus == 0 ? "已停止" : "退出异常，请检查配置"
                if self.quitting { NSApp.reply(toApplicationShouldTerminate:true) }
            }
        }
        do {
            try process.run()
            child = process
            state = identity == nil ? "运行中，仅本地" : "进程运行中，已指定身份目录"
        } catch { state = "启动失败，请检查应用包" }
    }

    @objc private func stop() {
        if let child, child.isRunning { state = "正在停止"; child.terminate() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard child?.isRunning == true else { return .terminateNow }
        quitting = true
        stop()
        DispatchQueue.main.asyncAfter(deadline:.now()+5) {
            if self.child?.isRunning == true {
                self.quitting = false
                self.state = "停止超时"
                sender.reply(toApplicationShouldTerminate:false)
            }
        }
        return .terminateLater
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate: NSApplicationDelegate = CommandLine.arguments.dropFirst().first == "desktop-preview-worker"
    ? Worker() : Menu()
app.delegate = delegate
app.run()
