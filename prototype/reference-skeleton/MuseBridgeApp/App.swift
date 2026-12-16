import SwiftUI

/// Menu-bar entry point for the Muse local bridge.
///
/// Phase 0: menu-bar presence, a floating pill window, and wiring
/// between the session controller, takeover monitor, and (stubbed)
/// capture/executor/server components. Real behaviour lands in the
/// TODOs inside each component.
@main
struct MuseBridgeApp: App {
    @StateObject private var session = SessionController()
    @StateObject private var pill = PillWindowController()

    var body: some Scene {
        MenuBarExtra("Muse Bridge", systemImage: session.isRunning ? "bolt.circle.fill" : "bolt.circle") {
            Button(session.isRunning ? "Stop session" : "Start session") {
                session.toggle()
            }
            Button(pill.isVisible ? "Hide pill" : "Show pill") {
                pill.toggle(session: session)
            }
            Divider()
            Text(session.statusLine)
                .font(.caption)
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .menuBarExtraStyle(.window)
    }
}
