import Foundation
import ScreenCaptureKit

/// Window-scoped screen capture (the bridge's "eyes").
///
/// Phase 0 plan: capture the *selected window only*, diff frames
/// locally, and hand Muse compact state changes. Frames are sent
/// only when the Accessibility tree is not enough (canvas apps,
/// video timelines). Frames are never stored.
///
/// Requires the Screen Recording permission (already granted on
/// akash's Mac). The pill window excludes itself via
/// `sharingType = .none`.
final class ScreenCapture: NSObject {
    private var stream: SCStream?
    private var lastFrameHash: Int = 0

    /// Called with a downscaled frame whenever the window changes.
    var onFrameChanged: ((Data) -> Void)?

    func start(windowID: CGWindowID) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true
        )
        guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
            throw CaptureError.windowNotFound
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = 1280
        config.height = 800
        config.minimumFrameInterval = CMTime(value: 1, timescale: 5) // 5 fps is plenty for state diffs
        config.showsCursor = false

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        // TODO(Phase 0): add stream output, convert CMSampleBuffer ->
        // downscaled JPEG, hash it, and call onFrameChanged only when
        // the hash differs from lastFrameHash. This is the change
        // detection that keeps the observe/act loop cheap.
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
    }

    enum CaptureError: Error {
        case windowNotFound
    }
}
