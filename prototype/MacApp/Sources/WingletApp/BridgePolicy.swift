import Foundation

typealias Object = [String: Any]

func norm(_ value: Any?) -> String {
    (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
}

func number(_ value: Any?) -> Double? {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
    return n.doubleValue
}

struct BridgePolicy {
    static let maxDurationMs = 30_000
    static let blockedApps: Set<String> = ["1password", "bitwarden", "dashlane", "keepassxc",
        "keychain access", "lastpass", "nordpass", "proton pass", "muse"]
    static let fragments = ["/.ssh/", "/.aws/", "/.gnupg/", "/keychains/", "id_rsa", "id_ed25519",
        ".env", "credentials", "secrets.", ".pem", ".key", ".netrc"]
    static let patterns = [
        #"\brm\s+-[a-z]*r[a-z]*f\b"#, #"\brm\s+-[a-z]*f[a-z]*r\b"#, #"\bsudo\b"#,
        #"\bmkfs\b"#, #"\bdd\s+.*\bof=/dev/"#, #"\bdiskutil\s+(erase|partition)"#,
        #"\bshutdown\b"#, #"\breboot\b"#, #"\bchmod\s+777\b"#, #":\(\)\s*\{"#,
        #">\s*/dev/(sd|disk)"#, #"\bformat\s+[a-z]:"#
    ]
    static let labels = ["send", "delete", "remove permanently", "purchase", "buy now", "pay now",
                         "checkout", "place order", "confirm order", "empty trash"]
    static let intents = ["send", "delete", "purchase", "pay", "submit_payment"]

    struct Verdict {
        var reasons: [String] = []
        var approval = false
        var rejection: Object? {
            reasons.isEmpty ? nil : ["ok": false, "blocked": reasons, "needs_approval": approval]
        }
    }

    static func valid(_ raw: Any?, length: Int) -> Bool {
        guard let raw, !(raw is NSNull) else { return true }
        guard let values = raw as? [Any], values.count == length else { return false }
        return values.allSatisfy { (0...1000).contains(number($0) ?? -1) }
    }

    static func annotation(_ a: Object) -> [String] {
        var reasons = [String]()
        if !["", "circle", "box", "arrow", "text", "label"].contains(norm(a["shape"])) ||
            (a["shape"] != nil && !(a["shape"] is String)) { reasons.append("unsupported annotation shape") }
        if !valid(a["rect"], length: 4) { reasons.append("rect must be [x, y, w, h] with each value in 0..1000") }
        let rect = a["rect"] as? [Any]
        let point = a["point"] as? [Any]
        if (a["rect"] == nil) == (a["point"] == nil) || (rect == nil && point == nil) {
            reasons.append("provide exactly one rect or point")
        }
        if let rect, rect.count == 4, (number(rect[2]) ?? 0) <= 0 || (number(rect[3]) ?? 0) <= 0 {
            reasons.append("rect requires positive width and height")
        }
        if let point, point.count != 2 || point.contains(where: { (number($0) ?? -1) < 0 }) {
            reasons.append("point must be [x, y] in screen points")
        }
        if let duration = a["durationMs"] {
            guard let ms = number(duration), ms > 0, Int(exactly: ms) != nil else {
                return reasons + ["durationMs must be a positive integer"]
            }
            if ms > Double(maxDurationMs) { reasons.append("durationMs must not exceed \(maxDurationMs)") }
        }
        if ["text", "label"].contains(norm(a["shape"])) && norm(a["text"]).isEmpty {
            reasons.append("label requires text")
        }
        if let text = a["text"], (text as? String)?.unicodeScalars.count ?? 201 > 200 {
            reasons.append("annotation text exceeds 200 characters")
        }
        if blockedApps.contains(norm(a["app"])) { reasons.append("app is blocklisted") }
        return reasons
    }

    static func kind(_ a: Object) -> String {
        norm(a["kind"]).isEmpty ? norm(a["action"]) : norm(a["kind"])
    }

    static func batch(_ actions: [Object]) -> Verdict {
        guard !actions.isEmpty else { return Verdict(reasons: ["batch must be a non-empty list"]) }
        guard actions.count <= 20 else { return Verdict(reasons: ["batch exceeds 20 actions"]) }
        var result = Verdict()
        for (i, a) in actions.enumerated() {
            func deny(_ message: String) { result.reasons.append("action \(i): " + message) }
            let k = kind(a)
            if !["click","type","key","scroll","fill","open_app","drag","wait"].contains(k) {
                deny("unsupported action kind")
            }
            if blockedApps.contains(norm(a["app"])) { deny("app is blocklisted") }
            let fields = a["fields"] as? [Object] ?? []
            if a["fields"] != nil && !(a["fields"] is [Object]) { deny("invalid fields") }
            let parts = ["text","value","file_path","path"].map { a[$0] } + fields.map { $0["value"] }
            if parts.compactMap({ $0 }).contains(where: { !($0 is String) && !($0 is NSNull) }) { deny("invalid text") }
            let text = parts.map { $0 as? String ?? "" }.joined(separator: "\n")
            let lower = text.lowercased()
            if let fragment = fragments.first(where: { lower.contains($0) }) {
                deny("credential path blocked: " + fragment)
            }
            if patterns.contains(where: { text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }) {
                deny("destructive text pattern blocked")
            }
            if text.unicodeScalars.count > 4096 { deny("text exceeds 4096 characters") }
            let label = [a["label"], a["element"], a["liveLabel"]].map(norm).joined(separator: "\n")
            let role = [a["role"], a["field_role"], a["liveRole"]].map(norm).joined(separator: "\n")
            if ["type","fill"].contains(k) && (role.contains("password") || role.contains("secure") || label.contains("password")) {
                deny("typing into a password field is blocked; the user types passwords")
            }
            if !valid(a["coordinate"], length: 2) { deny("coordinate must be [x, y] with each value in 0..1000") }
            if intents.contains(norm(a["intent"])) || labels.contains(where: { label.contains($0) }) {
                result.approval = true
                if let approved = a["approved"] as? NSNumber, CFGetTypeID(approved) == CFBooleanGetTypeID(), approved.boolValue {
                    continue
                }
                deny("send/delete/purchase class action requires approved=true")
            }
        }
        return result
    }

    private var stamps = [TimeInterval]()
    mutating func reserve(_ count: Int, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        stamps.removeAll { now - $0 >= 60 }
        guard stamps.count + count <= 60 else { return false }
        stamps.append(contentsOf: repeatElement(now, count: count))
        return true
    }
}
