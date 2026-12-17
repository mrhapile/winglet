import AppKit

@MainActor
final class Bridge {
    private let session: SessionState
    private let start: () -> Void
    private let busy: () -> Bool
    private var governor = BridgePolicy()
    private var last: ScreenState?
    private var executing = false
    private var stopped = false
    private let overlay: AnnotationOverlay

    init(session: SessionState, start: @escaping () -> Void, busy: @escaping () -> Bool) {
        overlay = AnnotationOverlay(session: session)
        self.session = session
        self.start = start
        self.busy = busy
    }

    private static let tools: [Object] = [
        ("screen.state", "Read the frontmost window, AX controls and permissions."),
        ("ui.act", "Click, scroll, type or fill by element_id, drag to to_element_id, key, wait (ms) or open_app (app name, last). Set approved=true per sensitive action."),
        ("session.start", "Start or resume input."),
        ("session.stop", "Pause input immediately."),
        ("overlay.annotate", "Draw a circle, arrow or label. Use rect [x,y,w,h] or point [x,y] in macOS points from the main display top-left. Default 4000 ms.")
    ].map { name, description in
        var schema: Object = ["type":"object", "properties": Object()]
        if name == "ui.act" {
            schema["properties"] = ["actions": ["type":"array", "items":["type":"object"], "maxItems":20] as Object]
            schema["required"] = ["actions"]
        } else if name == "overlay.annotate" {
            func coordinates(_ size: Int) -> Object {
                ["type":"array","items":["type":"number"],"minItems":size,"maxItems":size]
            }
            schema["properties"] = [
                "shape":["type":"string","enum":["circle","arrow","label","box","text"]] as Object,
                "text":["type":"string","maxLength":200] as Object,
                "rect":coordinates(4), "point":coordinates(2),
                "durationMs":["type":"integer","minimum":1,"maximum":BridgePolicy.maxDurationMs,"default":4000] as Object
            ] as Object
        }
        return ["name":name,"description":description,"inputSchema":schema]
    }

    func handle(_ request: Object) async -> Object? {
        var reply: Object = ["jsonrpc":"2.0","id":request["id"] ?? NSNull()]
        let params = request["params"] as? Object ?? [:]
        switch request["method"] as? String {
        case "notifications/initialized": return nil
        case "initialize":
            reply["result"] = ["protocolVersion":"2024-11-05",
                "serverInfo":["name":"muse-local-bridge-prototype","version":"0.1.0"],
                "capabilities":["tools":Object()]] as Object
        case "tools/list": reply["result"] = ["tools":Self.tools]
        case "tools/call":
            let result = await call(params["name"] as? String ?? "", params["arguments"] as? Object ?? [:])
            guard let data = try? JSONSerialization.data(withJSONObject: result) else {
                reply["error"] = ["code":-32603,"message":"Encoding failed"] as Object
                return reply
            }
            reply["result"] = ["content":[["type":"text","text":String(decoding: data, as: UTF8.self)]],
                               "isError":result["ok"] as? Bool == false] as Object
        default: reply["error"] = ["code":-32601,"message":"method not found"] as Object
        }
        return reply
    }

    private func denied(_ reason: String) -> Object { ["ok":false,"blocked":[reason]] }

    private func call(_ name: String, _ args: Object) async -> Object {
        switch name {
        case "session.stop":
            overlay.clear()
            stopped = true
            session.pause("Bridge stopped")
            last = nil
            return ["ok":true, "stopped":true]
        case "session.start":
            start()
            stopped = false
            return ["ok":true, "stopped":false]
        case "overlay.annotate":
            let errors = BridgePolicy.annotation(args)
            guard errors.isEmpty else { return ["ok":false,"blocked":errors] }
            guard !stopped, session.state != .paused else { return denied("Session paused") }
            guard overlay.show(args) else { return denied("Target outside main display") }
            return ["ok":true,"annotated":true,"stub":false]
        case "screen.state":
            last = nil
            guard let app = NSWorkspace.shared.frontmostApplication else { return denied("No frontmost application") }
            if let name = app.localizedName, BridgePolicy.blockedApps.contains(norm(name)) {
                return denied("App is blocklisted: \(name)")
            }
            let state = await captureScreenState(includeImage: false, focusedOnly: true)
            guard app.processIdentifier == state.pid, app.isActive,
                  !BridgePolicy.blockedApps.contains(norm(state.appName)) else { return denied("Frontmost app changed") }
            last = state
            let title = state.elements.first { $0.role == "AXWindow" }?.label ?? ""
            let bounds = CGDisplayBounds(CGMainDisplayID())
            let elements: [Object] = state.elements.map { e in
                let f = e.frame
                let frame = [f.minX / bounds.width, f.minY / bounds.height,
                             f.width / bounds.width, f.height / bounds.height].map { max(0, min(1000, $0 * 1000)) }
                return ["id":e.id, "role":e.role, "label":e.role == "AXSecureTextField" ? "" : e.label,
                        "enabled":e.enabled, "frame":frame]
            }
            return ["stub":false,"app":state.appName,"window":title,"window_title":title,
                    "elements":elements,"elapsedMs":state.elapsedMs,
                    "permissions":["accessibility":state.permissions.accessibility,
                                   "screenRecording":state.permissions.screenRecording]]
        case "ui.act": return await act(args["actions"] as? [Object] ?? [])
        default: return ["ok":false,"error":"unknown tool"]
        }
    }

    private func act(_ batch: [Object]) async -> Object {
        guard !stopped, session.active else { return ["ok":false,"error":"session is stopped; call session.start first"] }
        if let rejection = BridgePolicy.batch(batch).rejection { return rejection }
        guard !executing, !busy(), session.state == .listening else { return denied("Session busy") }
        guard let state = last, state.permissions.accessibility,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == state.pid,
              !BridgePolicy.blockedApps.contains(norm(state.appName)) else { return denied("Call screen.state first") }
        var planned = [Action]()
        var checked = [Object]()
        for (index, action) in batch.enumerated() {
            let kind = BridgePolicy.kind(action)
            if kind == "open_app" {
                // No caller paths or aliases. Only exact installed app names, after all current-window work.
                guard index == batch.count - 1, let name = action["app"] as? String,
                      !name.isEmpty, !name.contains("/"), !name.contains("\0"),
                      let url = ["/System/Applications", "/Applications", "/System/Applications/Utilities"]
                        .map({ URL(fileURLWithPath: $0).appendingPathComponent(name + ".app") })
                        .first(where: { FileManager.default.fileExists(atPath: $0.path) }),
                      url.resolvingSymlinksInPath().lastPathComponent == name + ".app",
                      let bundle = Bundle(url: url), bundle.bundleIdentifier != nil
                else { return denied("Unknown application or open_app is not last") }
                let names = [name, bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
                             bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String]
                guard !names.contains(where: { BridgePolicy.blockedApps.contains(norm($0)) })
                else { return denied("app is blocklisted") }
                planned.append(.openApp(url))
                checked.append(action)
                continue
            }
            guard norm(action["app"]).isEmpty || norm(action["app"]) == norm(state.appName)
            else { return denied("Target app mismatch") }
            if kind == "wait" {
                guard let ms = integer(action["ms"]), (0...1000).contains(ms) else { return denied("Invalid wait") }
                planned.append(.wait(milliseconds: ms))
            } else if kind == "key" {
                guard let key = safeKey(action) else { return denied("Unsupported key or modifiers") }
                planned.append(key)
            } else {
                guard ["click","type","scroll","fill","drag"].contains(kind) else { return denied("Unsupported executor action") }
                let fields = kind == "fill" ? action["fields"] as? [Object] ?? [action] : [action]
                guard !fields.isEmpty, planned.count + fields.count <= 20 else { return denied("Invalid fill size") }
                for var field in fields {
                    guard let element = target(field, state), element.enabled else { return denied("Unknown or ambiguous target") }
                    field["liveLabel"] = element.label
                    field["liveRole"] = element.role
                    field["kind"] = kind
                    if kind == "fill" { field["approved"] = action["approved"] }
                    if kind == "drag" {
                        guard let to = field["to_element_id"] as? String,
                              let end = state.elements.first(where: { $0.id == to }), end.enabled
                        else { return denied("Invalid drag destination") }
                        field["liveLabel"] = element.label + "\n" + end.label
                        planned.append(.drag(from: element.id, to: end.id))
                        checked.append(field)
                        continue
                    }
                    checked.append(field)
                    switch kind {
                    case "click": planned.append(.click(elementID: element.id))
                    case "scroll":
                        guard let x = integer(field["dx"] ?? 0), let y = integer(field["dy"] ?? 0),
                              let dx = Int32(exactly: x), let dy = Int32(exactly: y) else { return denied("Invalid scroll") }
                        planned.append(.scroll(elementID: element.id, dx: dx, dy: dy))
                    default:
                        guard let text = (field["text"] ?? field["value"]) as? String else { return denied("Missing text") }
                        planned.append(.typeText(elementID: element.id, text: text))
                    }
                }
                continue
            }
            checked.append(action)
        }
        if let rejection = BridgePolicy.batch(checked).rejection { return rejection }
        let executor = ActionExecutor(session: session, state: state)
        do { try executor.preflight(planned) } catch { return denied("Stale, disabled or secure target") }
        guard governor.reserve(planned.count) else { return denied("rate governor: more than 60 actions per minute") }
        executing = true
        defer { executing = false }
        let results = await executor.execute(planned)
        let count = results.prefix(while: { $0.ok }).count
        if count != planned.count { return ["ok":false,"executed":count,"error":"Execution interrupted or target changed"] }
        return ["ok":true,"executed":count,"stub":false]
    }

    private func integer(_ raw: Any?) -> Int? {
        guard let value = number(raw) else { return nil }
        return Int(exactly: value)
    }

    private func target(_ action: Object, _ state: ScreenState) -> UIElementInfo? {
        if let id = action["element_id"] ?? action["elementID"] ?? action["id"] {
            return state.elements.first { $0.id == id as? String }
        }
        if let id = action["element"] as? String, let match = state.elements.first(where: { $0.id == id }) { return match }
        let label = norm(action["label"] ?? action["element"])
        let matches = state.elements.filter { !label.isEmpty && norm($0.label) == label }
        return matches.count == 1 ? matches[0] : nil
    }

    // Do not give callers an unrestricted shortcut path around the approval checks.
    private func safeKey(_ a: Object) -> Action? {
        let mods = a["modifiers"] as? [String] ?? []
        guard a["modifiers"] == nil || a["modifiers"] is [String] else { return nil }
        let name = norm(a["key"])
        if (name == "a" || integer(a["keyCode"]) == 0) && (mods == ["command"] || mods == ["cmd"]) {
            return .keyPress(keyCode: 0, modifiers: .maskCommand)
        }
        let keys = ["escape":53,"tab":48,"left":123,"right":124,"down":125,"up":126]
        guard mods.isEmpty, let code = keys[name] ?? integer(a["keyCode"]), keys.values.contains(code) else { return nil }
        return .keyPress(keyCode: CGKeyCode(code), modifiers: [])
    }
}
