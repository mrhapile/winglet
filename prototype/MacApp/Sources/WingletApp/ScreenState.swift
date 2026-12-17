import AppKit

struct ScreenState: Codable {
    let timestamp: Date
    let appName: String
    let bundleID: String
    let pid: pid_t
    let permissions: Permissions.Status
    let screenshotPath: String?
    let screenshot: ScreenCapture.Metadata?
    let elements: [UIElementInfo]
    let elapsedMs: Int

    func save() throws {
        let manager = FileManager.default
        let directory = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                         appropriateFor: nil, create: true).appendingPathComponent("Winglet")
        try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(self).write(to: directory.appendingPathComponent("last_screen_state.json"), options: .atomic)
    }
}

func captureScreenState(includeImage: Bool = true, focusedOnly: Bool = false) async -> ScreenState {
    let start = ContinuousClock.now
    let timestamp = Date()
    let app = NSWorkspace.shared.frontmostApplication
    let permissions = Permissions.status()
    async let image = includeImage && permissions.screenRecording ? try? ScreenCapture.capture() : nil
    let elements = permissions.accessibility ? app.map { AXTreeReader.read(pid: $0.processIdentifier, focusedOnly: focusedOnly) } ?? [] : []
    let metadata = await image?.metadata
    let elapsed = start.duration(to: .now).components
    return ScreenState(timestamp: timestamp, appName: app?.localizedName ?? "", bundleID: app?.bundleIdentifier ?? "", pid: app?.processIdentifier ?? -1,
                       permissions: permissions, screenshotPath: metadata?.path, screenshot: metadata,
                       elements: elements, elapsedMs: Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000))
}
