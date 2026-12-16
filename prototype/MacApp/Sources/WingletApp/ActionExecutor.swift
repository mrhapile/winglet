import AppKit

enum Action {
    case click(elementID: String)
    case typeText(elementID: String, text: String)
    case keyPress(keyCode: CGKeyCode, modifiers: CGEventFlags)
    case scroll(elementID: String, dx: Int32, dy: Int32)
}

struct ActionResult {
    let error: String?
    var ok: Bool { error == nil }
}

private struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

private func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
    return value
}

@MainActor
final class ActionExecutor {
    private let session: SessionState
    private let snapshot: ScreenState
    private let root: AXUIElement

    init(session: SessionState, state: ScreenState) {
        self.session = session
        snapshot = state
        root = AXUIElementCreateApplication(state.pid)
        AXUIElementSetMessagingTimeout(root, 0.25)
    }

    private func check() throws {
        guard session.active, !Task.isCancelled else { throw Failure("Session inactive or paused") }
        guard snapshot.pid > 0, NSWorkspace.shared.frontmostApplication?.processIdentifier == snapshot.pid
        else { throw Failure("Frontmost app changed") }
    }

    private func resolve(_ id: String) throws -> (AXUIElement, UIElementInfo) {
        guard let info = snapshot.elements.first(where: { $0.id == id }) else { throw Failure("Unknown element \(id)") }
        var node = root
        for component in id.split(separator: ".").dropFirst() {
            guard let i = Int(component), let children = attribute(node, kAXChildrenAttribute) as? [AXUIElement],
                  children.indices.contains(i) else { throw Failure("Stale path \(id)") }
            node = children[i]
        }
        guard attribute(node, kAXRoleAttribute) as? String == info.role,
              info.enabled, attribute(node, kAXEnabledAttribute) as? Bool != false
        else { throw Failure("Changed or disabled element \(id)") }
        return (node, info)
    }

    private func center(_ node: AXUIElement, _ info: UIElementInfo) throws -> CGPoint {
        var p = CGPoint.zero
        var s = CGSize.zero
        guard !info.frame.isEmpty,
              let pos = attribute(node, kAXPositionAttribute), CFGetTypeID(pos) == AXValueGetTypeID(),
              AXValueGetValue(pos as! AXValue, .cgPoint, &p),
              let size = attribute(node, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID(),
              AXValueGetValue(size as! AXValue, .cgSize, &s),
              CGRect(origin: p, size: s) == info.frame else { throw Failure("Missing or stale frame") }
        return CGPoint(x: info.frame.midX, y: info.frame.midY)
    }

    private func key(_ code: CGKeyCode, _ flags: CGEventFlags, text: [UniChar]? = nil) throws {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
        else { throw Failure("Cannot create keyboard events") }
        try check()
        for event in [down, up] {
            event.flags = flags
            if let text { event.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text) }
            event.postToPid(snapshot.pid)
        }
    }

    private func perform(_ action: Action) async throws {
        try check()
        switch action {
        case let .click(id):
            let (node, info) = try resolve(id)
            try check()
            if AXUIElementPerformAction(node, kAXPressAction as CFString) == .success { return }
            let point = try center(node, info)
            guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
                  let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
            else { throw Failure("Cannot create click") }
            try check()
            down.postToPid(snapshot.pid)
            up.postToPid(snapshot.pid)
        case let .typeText(id, text):
            let (node, info) = try resolve(id)
            guard info.role != "AXSecureTextField", attribute(node, kAXSubroleAttribute) as? String != "AXSecureTextField"
            else { throw Failure("Secure field refused") }
            try check()
            let status = AXUIElementSetAttributeValue(node, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            guard status == .success || attribute(node, kAXFocusedAttribute) as? Bool == true
            else { throw Failure("AX focus failed \(status.rawValue)") }
            for scalar in text.unicodeScalars {
                try await Task.sleep(for: .milliseconds(6))
                try check()
                guard let focused = attribute(root, kAXFocusedUIElementAttribute), CFEqual(node, focused)
                else { throw Failure("Focus changed") }
                try key(0, [], text: Array(String(scalar).utf16))
            }
        case let .keyPress(code, flags):
            try key(code, flags)
        case let .scroll(id, dx, dy):
            let (node, info) = try resolve(id)
            guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                      wheel1: dy, wheel2: dx, wheel3: 0) else { throw Failure("Cannot create scroll") }
            event.location = try center(node, info)
            try check()
            event.postToPid(snapshot.pid)
        }
    }

    func execute(_ actions: [Action]) async -> [ActionResult] {
        guard session.active else { return actions.map { _ in ActionResult(error: "Session inactive or paused") } }
        let previous = session.state
        session.state = .working
        defer { if session.state == .working { session.state = previous } }
        var results = [ActionResult]()
        for action in actions {
            do {
                try await Task.sleep(for: .milliseconds(15))
                try await perform(action)
                results.append(ActionResult(error: nil))
            } catch {
                results.append(ActionResult(error: error.localizedDescription))
                break
            }
        }
        return results
    }
}

extension ActionExecutor {
    static func testTextEdit(session: SessionState) async throws {
        guard session.active else { throw Failure("Start a session first") }
        let workspace = NSWorkspace.shared
        guard let editor = workspace.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
        else { throw Failure("TextEdit unavailable") }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Winglet-\(UUID()).txt")
        try Data().write(to: file, options: .withoutOverwriting)
        let app = try await workspace.open([file], withApplicationAt: editor, configuration: .init())
        let root = AXUIElementCreateApplication(app.processIdentifier)
        func testDocumentFocused() -> Bool {
            guard app.isActive, let window = attribute(root, kAXFocusedWindowAttribute),
                  CFGetTypeID(window) == AXUIElementGetTypeID(),
                  let name = attribute(window as! AXUIElement, kAXDocumentAttribute) as? String,
                  let url = URL(string: name) else { return false }
            return url.resolvingSymlinksInPath().path == file.resolvingSymlinksInPath().path
        }
        for _ in 0..<50 {
            guard session.active else { throw Failure("Paused") }
            if testDocumentFocused() { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        guard testDocumentFocused() else { throw Failure("Temporary TextEdit document not focused") }
        let before = await captureScreenState()
        guard before.pid == app.processIdentifier, testDocumentFocused() else { throw Failure("Document changed") }
        let executor = ActionExecutor(session: session, state: before)
        guard let focused = attribute(root, kAXFocusedUIElementAttribute),
              let area = before.elements.first(where: {
                  guard $0.role == "AXTextArea", let (node, _) = try? executor.resolve($0.id) else { return false }
                  return CFEqual(node, focused) && attribute(node, kAXValueAttribute) as? String == ""
              }) else { throw Failure("No focused blank AXTextArea") }
        let text = "Winglet test 123"
        let results = await executor.execute([.typeText(elementID: area.id, text: text)])
        guard results.first?.ok == true else { throw Failure(results.first?.error ?? "No result") }
        try await Task.sleep(for: .milliseconds(200))
        let after = await captureScreenState()
        guard testDocumentFocused(), after.pid == before.pid,
              let (node, _) = try? ActionExecutor(session: session, state: after).resolve(area.id),
              CFEqual(node, focused), attribute(node, kAXValueAttribute) as? String == text
        else { throw Failure("AX text read-back mismatch") }
    }
}
