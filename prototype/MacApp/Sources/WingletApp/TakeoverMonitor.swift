import AppKit
import Combine

final class TakeoverMonitor {
    static let syntheticTag: Int64 = 0x57494E47
    private var baseline: CGPoint?
    private var stateObservation: AnyCancellable?
    private var monitor: Any?
    private var previousEscape: TimeInterval?
    private let session: SessionState

    init(session: SessionState) {
        self.session = session
        let trusted = AXIsProcessTrusted()
        print("TakeoverMonitor: AXIsProcessTrusted()=\(trusted)")
        if !trusted {
            let warning = "TakeoverMonitor: not Accessibility-trusted — global key events will not arrive"
            print(warning)
            session.lastAction = warning
        }
        fflush(stdout)
        stateObservation = session.$state.removeDuplicates().sink { [weak self] state in
            self?.baseline = state == .working ? NSEvent.mouseLocation : nil
        }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .keyDown]
        ) { [weak self] event in
            self?.handle(event)
        }
    }

    func reset() { previousEscape = nil }

    private func handle(_ event: NSEvent) {
        guard session.active,
              event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.syntheticTag else { return }
        if event.type == .keyDown {
            if event.keyCode == 53 {
                print("TakeoverMonitor: Escape keyDown timestamp=\(event.timestamp)")
                fflush(stdout)
            }
            guard !event.isARepeat else { return }
            guard event.keyCode == 53 else { reset(); return }
            if let last = previousEscape, event.timestamp - last <= 0.4 {
                reset()
                session.pause("Double Escape")
            } else {
                previousEscape = event.timestamp
            }
        } else if session.state == .working, let baseline {
            let current = NSEvent.mouseLocation
            guard hypot(current.x - baseline.x, current.y - baseline.y) > 10 else { return }
            session.pause("Mouse movement")
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
