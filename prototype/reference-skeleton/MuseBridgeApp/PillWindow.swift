import AppKit
import SwiftUI

/// The floating pill: a small always-on-top panel showing what Muse
/// is doing now, the next step, and a Stop button.
///
/// TODO(Phase 0): add the live preview thumbnail (latest captured
/// frame, downscaled) and the usage meter. Keep the pill out of
/// screen capture itself (sharingType = .none) so it never appears
/// in frames sent to Muse.
@MainActor
final class PillWindowController: ObservableObject {
    @Published private(set) var isVisible = false
    private var panel: NSPanel?

    func toggle(session: SessionController) {
        isVisible ? hide() : show(session: session)
    }

    func show(session: SessionController) {
        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 360, height: 72),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.sharingType = .none // never capture ourselves
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.contentView = NSHostingView(rootView: PillView(session: session))
            if let screen = NSScreen.main {
                let x = screen.visibleFrame.midX - 180
                let y = screen.visibleFrame.maxY - 96
                panel.setFrameOrigin(NSPoint(x: x, y: y))
            }
            self.panel = panel
        }
        panel?.orderFrontRegardless()
        isVisible = true
    }

    func hide() {
        panel?.orderOut(nil)
        isVisible = false
    }
}

struct PillView: View {
    @ObservedObject var session: SessionController

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(session.isRunning ? Color.green : Color.gray)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.statusLine)
                    .font(.callout).bold()
                    .lineLimit(1)
                if !session.nextStep.isEmpty {
                    Text(session.nextStep)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Button("Stop") { session.stop(reason: "pill") }
                .disabled(!session.isRunning)
        }
        .padding(.horizontal, 16)
        .frame(width: 360, height: 72)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 36))
    }
}
