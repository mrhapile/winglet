import AppKit
import Foundation

/// Instant local takeover: user input always outranks agent input.
///
/// While a session runs, this monitor watches for:
///   - deliberate mouse movement (beyond a small jitter threshold), and
///   - Escape pressed twice within 400 ms.
///
/// Either one fires `onTakeover` immediately on this machine — the
/// stop never waits for a network round trip or the model. The
/// executor also checks `isTakenOver` before every action in a
/// batch, so a takeover mid-batch aborts the rest of the batch.
final class TakeoverMonitor {
    var onTakeover: ((String) -> Void)?
    private(set) var isTakenOver = false

    private var mouseMonitor: Any?
    private var keyMonitor: Any?
    private var lastMousePoint: NSPoint?
    private var lastEscapeAt: Date?

    /// Points of deliberate movement before we call it a takeover.
    /// Small enough to feel instant, large enough to ignore jitter.
    private let movementThreshold: CGFloat = 24

    func start() {
        isTakenOver = false
        lastMousePoint = NSEvent.mouseLocation
        lastEscapeAt = nil

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            guard let self, !self.isTakenOver else { return }
            let point = NSEvent.mouseLocation
            if let last = self.lastMousePoint,
               hypot(point.x - last.x, point.y - last.y) > self.movementThreshold {
                self.fire(reason: "mouse takeover")
            }
            self.lastMousePoint = point
        }

        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, !self.isTakenOver else { return }
            // Escape key code is 53 on macOS.
            guard event.keyCode == 53 else { return }
            let now = Date()
            if let last = self.lastEscapeAt, now.timeIntervalSince(last) < 0.4 {
                self.fire(reason: "esc-esc")
            }
            self.lastEscapeAt = now
        }
    }

    func stop() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        mouseMonitor = nil
        keyMonitor = nil
    }

    private func fire(reason: String) {
        isTakenOver = true
        onTakeover?(reason)
    }
}
