import AppKit

final class TakeoverMonitor {
    private var monitor: Any?
    private var previousEscape: TimeInterval?
    private let session: SessionState

    init(session: SessionState) {
        self.session = session
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .keyDown]
        ) { [weak self] event in
            self?.handle(event)
        }
    }

    func reset() { previousEscape = nil }

    private func handle(_ event: NSEvent) {
        guard session.active else { return }
        if event.type == .keyDown {
            guard !event.isARepeat else { return }
            guard event.keyCode == 53 else { reset(); return }
            if let last = previousEscape, event.timestamp - last <= 0.4 {
                reset()
                session.pause("Double Escape")
            } else {
                previousEscape = event.timestamp
            }
        } else if session.state == .working && hypot(event.deltaX, event.deltaY) > 3 {
            session.pause("Mouse movement")
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
