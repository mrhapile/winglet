import ApplicationServices
import CoreGraphics

enum Permissions {
    struct Status: Codable {
        let accessibility: Bool
        let screenRecording: Bool
    }

    private static func accessibility(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    static func status() -> Status {
        Status(accessibility: accessibility(prompt: false),
               screenRecording: CGPreflightScreenCaptureAccess())
    }

    static func requestAccessibility() { _ = accessibility(prompt: true) }
    static func requestScreenRecording() { _ = CGRequestScreenCaptureAccess() }
}
