import Foundation

/// Owns session state: idle / running / stopped, the current task
/// line shown in the pill, and the local action log.
///
/// The takeover monitor and the pill's Stop button both call
/// `stop(reason:)`; stopping is immediate and local — it never waits
/// for the model. `ui.act` calls that arrive while stopped are
/// refused by the bridge server.
@MainActor
final class SessionController: ObservableObject {
    enum State { case idle, running, stopped }

    @Published private(set) var state: State = .idle
    @Published private(set) var statusLine: String = "Idle"
    @Published private(set) var nextStep: String = ""

    private(set) var actionLog: [String] = []

    var isRunning: Bool { state == .running }

    private let takeover = TakeoverMonitor()
    // TODO(Phase 0): start BridgeServer here once its listener lands;
    // the server forwards screen.state / ui.act / session.stop /
    // overlay.annotate to the components below.

    func toggle() {
        isRunning ? stop(reason: "menu") : start()
    }

    func start() {
        state = .running
        statusLine = "Listening"
        takeover.onTakeover = { [weak self] reason in
            Task { @MainActor in self?.stop(reason: reason) }
        }
        takeover.start()
        log("session.start")
    }

    func stop(reason: String) {
        guard state != .stopped else { return }
        state = .stopped
        statusLine = "Stopped (\(reason))"
        nextStep = ""
        takeover.stop()
        log("session.stop reason=\(reason)")
        // TODO(Phase 0): cancel any in-flight executor batch here.
    }

    func setStatus(_ line: String, next: String = "") {
        statusLine = line
        nextStep = next
    }

    private func log(_ entry: String) {
        actionLog.append("\(Date()) \(entry)")
        // TODO(Phase 1): persist the log for replay/inspection.
    }
}
