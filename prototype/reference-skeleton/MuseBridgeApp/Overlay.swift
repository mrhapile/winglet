import AppKit
import SwiftUI

/// Teaching overlay: circles, boxes, arrows, and short labels drawn
/// over the selected window without taking input (click-through).
///
/// Backs the `overlay.annotate` tool. Coordinates arrive normalised
/// 0–1000 within the target window and are converted to screen
/// points here. The overlay window excludes itself from capture
/// (`sharingType = .none`) so annotations never feed back into
/// screen.state.
///
/// TODO(Phase 0): draw the shapes; auto-expire after a few seconds.
struct Annotation: Codable {
    var shape: String // circle | box | arrow | text
    var rect: [Double]? // [x, y, w, h], normalised 0–1000
    var text: String?
}

@MainActor
final class OverlayController: ObservableObject {
    @Published private(set) var annotations: [Annotation] = []
    private var window: NSWindow?

    func show(_ annotation: Annotation) {
        annotations.append(annotation)
        // TODO(Phase 0): create/reuse a borderless click-through
        // window over the target window and render `annotations`
        // with SwiftUI shapes; clear after 4 seconds.
    }

    func clear() {
        annotations.removeAll()
        window?.orderOut(nil)
    }
}
