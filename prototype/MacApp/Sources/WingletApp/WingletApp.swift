import AppKit

@main
final class WingletApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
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
        toggle.target = self
        toggle.action = #selector(toggleSession)
        menu.addItem(toggle)
        menu.addItem(withTitle: "Quit Winglet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menuNeedsUpdate(menu)
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let status = Permissions.status()
        accessibility.title = "Accessibility: " + (status.accessibility ? "Granted" : "Missing")
        recording.title = "Screen Recording: " + (status.screenRecording ? "Granted" : "Missing")
        toggle.title = session.active ? "Pause Session" : "Start Session"
    }

    @objc private func requestAccessibility() { Permissions.requestAccessibility() }
    @objc private func requestRecording() { Permissions.requestScreenRecording() }

    @objc private func toggleSession() {
        if session.active {
            session.pause("Paused from menu")
        } else {
            takeover.reset()
            session.lastAction = "Waiting for Muse"
            session.state = .listening
            pill.show()
        }
    }
}
