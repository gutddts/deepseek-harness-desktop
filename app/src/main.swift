import Cocoa
import WebKit

let serverURL = URL(string: "http://127.0.0.1:3080")!

/// Small thread-safe mutable flag.
final class FlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Bool = false
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); defer { lock.unlock() }; _value = newValue }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var serverProcess: Process?
    private var didSpawnServer = false
    private let isReady = FlagBox()
    private var attempts = 0
    private let maxAttempts = 60

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        buildWindow()
        NSApp.activate(ignoringOtherApps: true)
        bootstrap()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag { return true }
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        shutdownServer()
    }

    // MARK: - UI

    private func buildMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 DeepSeek Harness",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "隐藏 DeepSeek Harness", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出 DeepSeek Harness", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "显示")
        viewMenu.addItem(withTitle: "重新载入", action: #selector(reloadPage(_:)), keyEquivalent: "r")
        viewMenu.addItem(withTitle: "在浏览器中打开", action: #selector(openInBrowser(_:)), keyEquivalent: "b")
        viewItem.submenu = viewMenu

        NSApp.mainMenu = mainMenu
    }

    private func buildWindow() {
        let rect = NSRect(x: 0, y: 0, width: 1320, height: 880)
        window = NSWindow(contentRect: rect,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered,
                          defer: false)
        window.title = "DeepSeek Harness"
        window.titleVisibility = .visible
        window.setFrameAutosaveName("DeepSeekHarnessMainWindow")
        window.center()

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        webView = WKWebView(frame: window.contentLayoutRect, configuration: config)
        webView.navigationDelegate = self
        webView.allowsMagnification = true
        window.contentView = webView

        showPlaceholder("正在启动本地服务…")
        window.makeKeyAndOrderFront(nil)
    }

    private func showPlaceholder(_ message: String) {
        let html = """
        <html><body style='display:flex;align-items:center;justify-content:center;font-family:-apple-system,BlinkMacSystemFont,"PingFang SC",sans-serif;color:#888;background:#fafafa'>
        <div style='text-align:center'>
          <h2 style='font-weight:600;color:#4D6BFE'>DeepSeek Harness</h2>
          <p>\(message)</p>
        </div></body></html>
        """
        if let url = URL(string: "data:text/html;base64,\(Data(html.utf8).base64EncodedString())") {
            webView.load(URLRequest(url: url))
        }
    }

    // MARK: - Actions

    @objc private func reloadPage(_ sender: Any?) {
        webView.reload()
    }

    @objc private func openInBrowser(_ sender: Any?) {
        NSWorkspace.shared.open(serverURL)
    }

    // MARK: - Server bootstrap

    private func bootstrap() {
        guard let dsh = Self.resolveDshPath() else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.showMissingDshAlert()
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            if !self.isServerUp() {
                self.spawnServer(dsh)
            }
            self.pollUntilReady()
        }
    }

    /// Resolve the `dsh` executable from (1) $DSH_BIN, (2) PATH, (3) well-known locations.
    static func resolveDshPath() -> URL? {
        let fm = FileManager.default
        if let env = ProcessInfo.processInfo.environment["DSH_BIN"] {
            let url = URL(fileURLWithPath: env)
            if fm.isExecutableFile(atPath: url.path) { return url }
        }
        let pathDirs = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":").map(String.init)
        for dir in pathDirs {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent("dsh")
            if fm.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        for p in ["/opt/homebrew/bin/dsh", "/usr/local/bin/dsh"] {
            if fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        }
        return nil
    }

    private func showMissingDshAlert() {
        self.showPlaceholder("未找到 dsh 服务，无法启动")
        let alert = NSAlert()
        alert.messageText = "未找到 dsh"
        alert.informativeText = """
        这个应用需要 DeepSeek Harness 的命令行服务（dsh）。请先安装：

        1. 安装 Node.js（brew install node 或从 nodejs.org 下载）
        2. 运行：npm install -g @deepseek-ai/dsh

        装好后重新打开本应用即可。也可用环境变量 DSH_BIN 指定 dsh 的完整路径。
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")
        alert.addButton(withTitle: "退出")
        let resp = alert.runModal()
        if resp == .alertSecondButtonReturn {
            NSApplication.shared.terminate(nil)
        }
    }

    private func spawnServer(_ dsh: URL) {
        let logDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/deepseek-harness", isDirectory: true)
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let logFile = logDir.appendingPathComponent("dsh.log")
        FileManager.default.createFile(atPath: logFile.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: logFile) else {
            NSLog("dsh-app: cannot open log file %@", logFile.path)
            return
        }

        let proc = Process()
        proc.executableURL = dsh
        proc.arguments = ["web"]
        proc.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        proc.environment = env
        proc.standardOutput = handle
        proc.standardError = handle
        proc.terminationHandler = { [weak self] _ in
            self?.serverProcess = nil
        }
        do {
            try proc.run()
            serverProcess = proc
            didSpawnServer = true
            NSLog("dsh-app: started dsh web at %@ (pid %d)", dsh.path, proc.processIdentifier)
        } catch {
            NSLog("dsh-app: failed to start dsh: %@", error.localizedDescription)
            DispatchQueue.main.async { [weak self] in
                self?.showPlaceholder("启动 dsh 失败：\(error.localizedDescription)")
            }
        }
    }

    private func isServerUp() -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var up = false
        var request = URLRequest(url: serverURL)
        request.timeoutInterval = 1.5
        let task = URLSession.shared.dataTask(with: request) { _, response, _ in
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                up = true
            }
            semaphore.signal()
        }
        task.resume()
        _ = semaphore.wait(timeout: .now() + 2.0)
        return up
    }

    private func pollUntilReady() {
        while !isReady.value && attempts < maxAttempts {
            attempts += 1
            if isServerUp() {
                isReady.value = true
                break
            }
            Thread.sleep(forTimeInterval: 1.0)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.isReady.value {
                self.webView.load(URLRequest(url: serverURL))
                self.window.title = "DeepSeek Harness"
            } else {
                self.showPlaceholder("本地服务未能就绪，请检查 ~/Library/Logs/deepseek-harness/dsh.log")
                self.window.title = "DeepSeek Harness — 服务未就绪"
            }
        }
    }

    private func shutdownServer() {
        guard let proc = serverProcess, didSpawnServer else { return }
        proc.terminate()
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 2) { [weak proc] in
            guard let proc else { return }
            if proc.isRunning {
                kill(proc.processIdentifier, SIGKILL)
            }
        }
    }

    // MARK: - WKNavigationDelegate

    /// 站内通知等里的外链：交给系统浏览器打开，应用本身不跳走。
    /// 同时覆盖 window.open / target=_blank（此时 navigationAction.targetFrame == nil）。
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel, preferences)
            return
        }
        // 放行 DSH 本体（127.0.0.1:3080）与内嵌 data/about/blob 页
        if url.scheme == "data" || url.scheme == "about" || url.scheme == "blob" {
            decisionHandler(.allow, preferences)
            return
        }
        if url.host == "127.0.0.1" && (url.port ?? 80) == 3080 {
            decisionHandler(.allow, preferences)
            return
        }
        // 外链 → 系统浏览器
        if url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel, preferences)
    }

    /// target=_blank / window.open 在部分 macOS 版本会直接走到这里：同样交系统浏览器打开。
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if url.scheme == "http" || url.scheme == "https" {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard attempts < maxAttempts * 2 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            webView.load(URLRequest(url: serverURL))
        }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
