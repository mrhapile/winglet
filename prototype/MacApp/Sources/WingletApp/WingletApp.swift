import AppKit

@main
final class WingletApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var server: BridgeServer?
    private let session = SessionState()
    private lazy var pill = PillWindow(session: session)
    private lazy var takeover = TakeoverMonitor(session: session)
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let accessibility = NSMenuItem()
    private let recording = NSMenuItem()
    private let toggle = NSMenuItem()

    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = WingletApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.image = NSImage(systemSymbolName: "paperplane", accessibilityDescription: "Winglet")
        item.button?.toolTip = "Winglet"
        let menu = NSMenu(title: "Winglet")
        menu.delegate = self
        menu.addItem(accessibility)
        menu.addItem(withTitle: "Request Accessibility", action: #selector(requestAccessibility), keyEquivalent: "").target = self
        menu.addItem(recording)
        menu.addItem(withTitle: "Request Screen Recording", action: #selector(requestRecording), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Capture screen state", action: #selector(capture), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Run test action", action: #selector(runTest), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Slow typing test", action: #selector(slowTest), keyEquivalent: "").target = self
        toggle.target = self
        toggle.action = #selector(toggleSession)
        menu.addItem(toggle)
        menu.addItem(withTitle: "Quit Winglet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menuNeedsUpdate(menu)
        item.menu = menu
        let bridge = Bridge(session: session, start: { [weak self] in
            guard let self, !self.session.active else { return }
            self.toggleSession()
        }, busy: { [weak self] in self?.testing ?? true })
        do { server = try BridgeServer(bridge: bridge) }
        catch { print("Winglet bridge setup failed: \(error)") }
        if CommandLine.arguments.contains("--smoke-slow") {
            DispatchQueue.main.async {
                menu.performActionForItem(at: menu.indexOfItem(withTarget: self, andAction: #selector(self.slowTest)))
            }
        } else if CommandLine.arguments.contains("--smoke-action") {
            DispatchQueue.main.async {
                self.toggleSession()
                menu.performActionForItem(at: menu.indexOfItem(withTarget: self, andAction: #selector(self.runTest)))
            }
        }
        if CommandLine.arguments.contains("--request-accessibility") {
            DispatchQueue.main.async {
                self.requestAccessibility()
                self.menuNeedsUpdate(menu)
                print(self.accessibility.title, self.recording.title)
                fflush(stdout)
            }
        }
        if CommandLine.arguments.contains("--smoke-capture") {
            DispatchQueue.main.async {
                menu.performActionForItem(at: menu.indexOfItem(withTarget: self, andAction: #selector(self.capture)))
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let status = Permissions.status()
        accessibility.title = "Accessibility: " + (status.accessibility ? "Granted" : "Missing")
        recording.title = "Screen Recording: " + (status.screenRecording ? "Granted" : "Missing")
        toggle.title = session.active ? "Pause Session" : "Start Session"
    }

    @objc private func requestAccessibility() { Permissions.requestAccessibility() }
    @objc private func requestRecording() { Permissions.requestScreenRecording() }

    private var capturing = false

    @objc private func capture() {
        guard !capturing else { return }
        capturing = true
        Task { @MainActor in
            defer { capturing = false }
            let state = await captureScreenState()
            do {
                try state.save()
                session.lastAction = "\(state.elements.count) elements · \(state.elapsedMs) ms"
            } catch {
                session.lastAction = "Could not save screen state"
            }
            pill.show()
            if !state.permissions.screenRecording,
               CommandLine.arguments.contains("--smoke-capture"),
               CommandLine.arguments.contains("--request-recording-if-missing"),
               let menu = item.menu {
                menu.performActionForItem(at: menu.indexOfItem(withTarget: self, andAction: #selector(requestRecording)))
            }
        }
    }

    private var testing = false

    @objc private func runTest() { runTestMode(slow: false) }
    @objc private func slowTest() { runTestMode(slow: true) }

    private func runTestMode(slow: Bool) {
        guard !testing, session.state != .working else { return }
        if slow && !session.active { toggleSession() }
        testing = true
        pill.show()
        Task { @MainActor in
            defer { testing = false }
            let result: String
            do {
                try await ActionExecutor.testTextEdit(session: session, slow: slow)
                result = "PASS · TextEdit AX read-back"
            } catch {
                result = "FAIL · " + error.localizedDescription
            }
            if session.state != .paused { session.lastAction = result }
            print("pillVisible=\(pill.isVisible) state=\(session.state) reason=\(session.lastAction)")
            print(result)
            fflush(stdout)
        }
    }

    @objc private func toggleSession() {
        if session.active {
            session.pause("Paused from menu")
        } else {
            session.lastAction = "Waiting for Muse"
            takeover.reset()
            session.state = .listening
            pill.show()
        }
    }
}
