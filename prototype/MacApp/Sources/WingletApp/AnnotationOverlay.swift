import AppKit
import Combine

private final class AnnotationPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private struct Mark: Identifiable {
    let id = UUID()
    let shape: String
    let rect: CGRect
    let text: String
    let duration: Int
}

@MainActor
final class AnnotationOverlay {
    private let panel = AnnotationPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                        backing: .buffered, defer: false)
    private let canvas = AnnotationCanvas()
    private var timers = [UUID: Task<Void, Never>]()
    private var observation: AnyCancellable?

    init(session: SessionState) {
        panel.isOpaque = false
        panel.animationBehavior = .none
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.contentView = canvas
        panel.setAccessibilityElement(false)
        observation = session.$state.sink { [weak self] state in
            if state == .paused { self?.clear() }
        }
    }

    func show(_ args: Object) -> Bool {
        guard let screen = NSScreen.screens.first else { return false }
        let shape = norm(args["shape"])
        let rect: CGRect
        if let values = args["rect"] as? [NSNumber], values.count == 4 {
            rect = CGRect(x: values[0].doubleValue, y: values[1].doubleValue,
                          width: values[2].doubleValue, height: values[3].doubleValue)
        } else if let point = args["point"] as? [NSNumber], point.count == 2 {
            let radius: CGFloat = shape == "circle" || shape.isEmpty ? 22 : 0
            rect = CGRect(x: point[0].doubleValue - radius, y: point[1].doubleValue - radius,
                          width: radius * 2, height: radius * 2)
        } else { return false }
        let bounds = CGRect(origin: .zero, size: screen.frame.size)
        guard bounds.contains(CGPoint(x: rect.midX, y: rect.midY)) else { return false }
        let mark = Mark(shape: shape.isEmpty ? "circle" : shape, rect: rect,
                        text: args["text"] as? String ?? "", duration: (args["durationMs"] as? Int) ?? 4000)
        if canvas.marks.count >= 100 { remove(canvas.marks[0].id) }
        canvas.marks.append(mark)
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        timers[mark.id] = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(mark.duration)) } catch { return }
            self?.remove(mark.id)
        }
        return true
    }

    private func remove(_ id: UUID) {
        timers.removeValue(forKey: id)?.cancel()
        canvas.marks.removeAll { $0.id == id }
        if canvas.marks.isEmpty { panel.orderOut(nil) }
    }

    func clear() {
        panel.orderOut(nil)
        timers.values.forEach { $0.cancel() }
        timers.removeAll()
        canvas.marks.removeAll()
    }
}

private final class AnnotationCanvas: NSView {
    var marks = [Mark]() { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private let ink = NSColor(srgbRed: 0.08, green: 0.10, blue: 0.16, alpha: 0.98)
    private let accent = NSColor(srgbRed: 1, green: 0.30, blue: 0.12, alpha: 1)

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.clear(dirtyRect)
        for mark in marks {
            let r = mark.rect
            var anchor = CGPoint(x: r.midX, y: r.midY)
            switch mark.shape {
            case "circle", "box":
                let path = mark.shape == "circle" ? NSBezierPath(ovalIn: r) :
                    NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
                stroke(path)
                anchor.y = r.minY > 55 ? r.minY - 29 : r.maxY + 29
            case "arrow":
                let dx: CGFloat = anchor.x + 105 < bounds.width ? 1 : -1
                let dy: CGFloat = anchor.y > 100 ? -1 : 1
                let tail = CGPoint(x: anchor.x + dx * 80, y: anchor.y + dy * 60)
                let path = NSBezierPath()
                path.move(to: tail)
                path.line(to: anchor)
                path.move(to: CGPoint(x: anchor.x + dx * 20, y: anchor.y + dy * 2))
                path.line(to: anchor)
                path.line(to: CGPoint(x: anchor.x + dx * 7, y: anchor.y + dy * 19))
                stroke(path)
                anchor = CGPoint(x: tail.x, y: tail.y + dy * 26)
            default: break
            }
            if !mark.text.isEmpty { label(mark.text, at: anchor) }
        }
    }

    private func stroke(_ path: NSBezierPath) {
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.white.withAlphaComponent(0.95).setStroke()
        path.lineWidth = 7
        path.stroke()
        accent.setStroke()
        path.lineWidth = 4
        path.stroke()
    }

    private func label(_ text: String, at point: CGPoint) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(string: text.components(separatedBy: .newlines).joined(separator: " "),
            attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold),
                         .foregroundColor: NSColor.white, .paragraphStyle: style])
        let width = min(400, ceil(title.size().width) + 32)
        let box = CGRect(x: max(6, min(bounds.width - width - 6, point.x - width / 2)),
                         y: max(6, min(bounds.height - 42, point.y - 18)), width: width, height: 36)
        let path = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        ink.setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.75).setStroke()
        path.stroke()
        title.draw(in: box.insetBy(dx: 16, dy: 8))
    }
}
