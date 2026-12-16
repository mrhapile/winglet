import AppKit
import ScreenCaptureKit

struct ScreenCapture {
    struct Metadata: Codable {
        let width: Int
        let height: Int
        let scale: Double
        let path: String
    }
    let png: Data
    let metadata: Metadata

    static func capture() async throws -> ScreenCapture {
        let id = CGMainDisplayID()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * CGFloat(filter.pointPixelScale))
        config.height = Int(CGFloat(display.height) * CGFloat(filter.pointPixelScale))
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Winglet-\(UUID()).png")
        try png.write(to: url, options: .atomic)
        return ScreenCapture(png: png, metadata: Metadata(width: image.width, height: image.height,
            scale: Double(image.width) / Double(display.width), path: url.path))
    }
}
