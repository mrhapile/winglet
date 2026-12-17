import AppKit

enum Action {
    case openApp(URL)
    case drag(from: String, to: String)
    case wait(milliseconds: Int)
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
    private let pauseCount: Int
    private var typingDelay: Duration = .milliseconds(6)
    private let snapshot: ScreenState
    private let root: AXUIElement

    init(session: SessionState, state: ScreenState) {
        self.session = session
        pauseCount = session.pauseCount
        snapshot = state
        root = AXUIElementCreateApplication(state.pid)
        AXUIElementSetMessagingTimeout(root, 0.25)
    }

    private func check() throws {
        guard session.active, session.pauseCount == pauseCount, !Task.isCancelled else { throw Failure("Session inactive or paused") }
        guard snapshot.pid > 0, NSWorkspace.shared.frontmostApplication?.processIdentifier == snapshot.pid
        else { throw Failure("Frontmost app changed") }
    }

    private var pinned = [String: AXUIElement]()

    // Preflight every target before the first event, then recheck on use.
    func preflight(_ actions: [Action]) throws {
        try check()
        for action in actions {
            switch action {
            case .click(let id), .typeText(let id, _), .scroll(let id, _, _):
                let (node, info) = try resolve(id)
                pinned[id] = node
                _ = try resolve(id)
                if case .scroll = action { _ = try center(node, info) }
            case let .drag(from, to):
                for id in [from, to] {
                    let (node, info) = try resolve(id)
                    pinned[id] = node
                    _ = try resolve(id)
                    _ = try center(node, info)
                }
            case .keyPress, .wait, .openApp: break
            }
        }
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
        if let original = pinned[id] {
            let title = attribute(node, kAXTitleAttribute) as? String ?? ""
            let value = attribute(node, kAXValueAttribute)
            let text = value as? String ?? (value as? NSNumber)?.stringValue ?? ""
            let description = attribute(node, kAXDescriptionAttribute) as? String ?? ""
            let label = [title, text, description].first { !$0.isEmpty } ?? ""
            guard CFEqual(node, original), label == info.label,
                  attribute(node, kAXSubroleAttribute) as? String != "AXSecureTextField"
            else { throw Failure("Target changed or secure") }
        }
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
        let point = CGPoint(x: info.frame.midX, y: info.frame.midY)
        var hit: AXUIElement?
        var pid: pid_t = 0
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x),
                                                Float(point.y), &hit) == .success,
              let hit, AXUIElementGetPid(hit, &pid) == .success, pid == snapshot.pid
        else { throw Failure("Target is obscured") }
        return point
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

    private func taggedSource() throws -> CGEventSource {
        guard let source = CGEventSource(stateID: .combinedSessionState) else {
            throw Failure("Cannot create tagged HID source")
        }
        source.userData = TakeoverMonitor.syntheticTag
        return source
    }

    private func perform(_ action: Action) async throws {
        try check()
        switch action {
        case let .openApp(url):
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        case let .drag(from, to):
            let (first, startInfo) = try resolve(from)
            let (last, endInfo) = try resolve(to)
            let start = try center(first, startInfo)
            let end = try center(last, endInfo)
            let source = try taggedSource()
            func mouse(_ type: CGEventType, _ point: CGPoint) throws -> CGEvent {
                guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                          mouseCursorPosition: point, mouseButton: .left)
                else { throw Failure("Cannot create drag") }
                return event
            }
            let down = try mouse(.leftMouseDown, start)
            let move = try mouse(.leftMouseDragged, end)
            let up = try mouse(.leftMouseUp, end)
            try check()
            down.post(tap: .cghidEventTap)
            move.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        case let .wait(milliseconds):
            try await Task.sleep(for: .milliseconds(milliseconds))
            try check()
        case let .click(id):
            let (node, info) = try resolve(id)
            try check()
            if AXUIElementPerformAction(node, kAXPressAction as CFString) == .success { return }
            let point = try center(node, info)
            let source = try taggedSource()
            guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
                  let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
            else { throw Failure("Cannot create click") }
            try check()
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        case let .typeText(id, text):
            let (node, info) = try resolve(id)
            guard info.role != "AXSecureTextField", attribute(node, kAXSubroleAttribute) as? String != "AXSecureTextField"
            else { throw Failure("Secure field refused") }
            try check()
            let status = AXUIElementSetAttributeValue(node, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            guard status == .success || attribute(node, kAXFocusedAttribute) as? Bool == true
            else { throw Failure("AX focus failed \(status.rawValue)") }
            for scalar in text.unicodeScalars {
                try await Task.sleep(for: typingDelay)
                try check()
                guard let focused = attribute(root, kAXFocusedUIElementAttribute), CFEqual(node, focused)
                else { throw Failure("Focus changed") }
                try key(0, [], text: Array(String(scalar).utf16))
            }
        case let .keyPress(code, flags):
            try key(code, flags)
        case let .scroll(id, dx, dy):
            let (node, info) = try resolve(id)
            guard let event = CGEvent(scrollWheelEvent2Source: try taggedSource(), units: .pixel, wheelCount: 2,
                                      wheel1: dy, wheel2: dx, wheel3: 0) else { throw Failure("Cannot create scroll") }
            event.location = try center(node, info)
            try check()
            event.post(tap: .cghidEventTap)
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
    static func testTextEdit(session: SessionState, slow: Bool = false) async throws {
        guard session.active else { throw Failure("Start a session first") }
        let workspace = NSWorkspace.shared
        guard let editor = workspace.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
        else { throw Failure("TextEdit unavailable") }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Winglet-\(UUID()).txt")
        // Give the slow test a scrollable document. Select this fixture before typing.
        let fixture = slow ? (1...200).map { "Winglet test line " + String($0) }.joined(separator: "\n") : ""
        try Data(fixture.utf8).write(to: file, options: .withoutOverwriting)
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
                  return CFEqual(node, focused) && attribute(node, kAXValueAttribute) as? String == fixture
              }) else { throw Failure("No matching focused AXTextArea") }
        if slow {
            try await executor.slowTest(area: area, fixture: fixture)
            return
        }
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

extension ActionExecutor {
    private func slowTest(area: UIElementInfo, fixture: String) async throws {
        let (node, _) = try resolve(area.id)
        func range(_ key: String) -> CFRange? {
            var result = CFRange()
            guard let value = attribute(node, key), CFGetTypeID(value) == AXValueGetTypeID(),
                  AXValueGetValue(value as! AXValue, .cfRange, &result) else { return nil }
            return result
        }
        func run(_ action: Action) async throws {
            let results = await execute([action])
            if let error = results.first?.error { throw Failure(error) }
            try await Task.sleep(for: .milliseconds(300))
            try check()
        }
        // A text area's full frame can extend far beyond the visible window.
        guard let viewport = snapshot.elements.last(where: {
            $0.role == "AXScrollArea" && area.id.hasPrefix($0.id + ".")
        }) else { throw Failure("Missing TextEdit scroll area") }
        let initial = range(kAXVisibleCharacterRangeAttribute)?.location
        try await run(.scroll(elementID: viewport.id, dx: 0, dy: -350))
        let moved = range(kAXVisibleCharacterRangeAttribute)?.location
        print("scroll visible start", initial as Any, moved as Any)
        let start = range(kAXSelectedTextRangeAttribute)?.location
        try await run(.click(elementID: viewport.id))
        let caret = range(kAXSelectedTextRangeAttribute)?.location
        print("click caret", start as Any, caret as Any)
        try await run(.keyPress(keyCode: 0, modifiers: .maskCommand))
        guard attribute(node, kAXSelectedTextAttribute) as? String == fixture else {
            throw Failure("Cmd+A failed to select the test fixture")
        }
        print("Cmd+A verified", fixture.count)
        typingDelay = .milliseconds(150)
        let text = String(repeating: "Winglet is typing slowly so you can pause it with a mouse movement or two quick presses of Escape. ", count: 6)
        session.lastAction = "Slow typing test"
        var atPause: String?
        let observation = session.$state.sink { state in
            if state == .paused { atPause = attribute(node, kAXValueAttribute) as? String }
        }
        defer { observation.cancel() }
        print("Typing started")
        fflush(stdout)
        let results = await execute([.typeText(elementID: area.id, text: text)])
        guard let error = results.first?.error else {
            throw Failure("Test completed without takeover")
        }
        guard let paused = atPause else { throw Failure(error) }
        try await Task.sleep(for: .seconds(1))
        let after = attribute(node, kAXValueAttribute) as? String
        print("executor=\(error) atPause=\(paused.count) after1s=\(after?.count ?? -1) unchanged=\(after == paused)")
        guard let initial, let moved, moved > initial, let start, let caret, start != caret else {
            throw Failure("Scroll or click not verified")
        }
        guard session.state == .paused, !paused.isEmpty, text.hasPrefix(paused), after == paused else {
            throw Failure("Takeover read-back failed")
        }
    }
}
