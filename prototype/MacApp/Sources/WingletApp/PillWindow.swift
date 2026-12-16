import AppKit
import SwiftUI

final class PillWindow {
    private let panel: NSPanel

    init(session: SessionState) {
        let size = NSSize(width: 340, height: 44)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isMovableByWindowBackground = true
        panel.contentView = DraggableView(rootView: Pill(session: session)
            .frame(width: size.width, height: size.height))
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - 64))
        }
    }

    var isVisible: Bool { panel.isVisible }
    func show() { panel.orderFrontRegardless() }
    func hide() { panel.orderOut(nil) }
}

private final class DraggableView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

private struct Pill: View {
    @ObservedObject var session: SessionState

    private var color: Color {
        switch session.state {
        case .idle: return .gray
        case .listening: return .green
        case .working: return .blue
        case .paused: return .orange
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "circle.fill")
                .font(.system(size: 10))
                .foregroundStyle(color)
                .symbolEffect(.pulse, isActive: session.state == .working)
            Text(session.state.rawValue.capitalized).bold().fixedSize()
            Text(session.lastAction).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity)
        .background(.regularMaterial, in: Capsule())
    }
}
