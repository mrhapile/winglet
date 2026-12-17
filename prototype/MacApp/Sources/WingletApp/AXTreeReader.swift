import ApplicationServices
import Foundation

struct UIElementInfo: Codable {
    let id: String
    let role: String
    let label: String
    let frame: CGRect
    let enabled: Bool
}

enum AXTreeReader {
    static func read(pid: pid_t, focusedOnly: Bool = false) -> [UIElementInfo] {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.25)
        var focused: CFTypeRef?
        if focusedOnly {
            guard AXUIElementCopyAttributeValue(root, kAXFocusedWindowAttribute as CFString, &focused) == .success,
                  focused != nil else { return [] }
        }
        var result = [UIElementInfo]()
        var visited = 0

        func walk(_ node: AXUIElement, _ path: String, _ depth: Int) {
            visited += 1
            func attr(_ key: String) -> CFTypeRef? {
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
                return value
            }
            func text(_ key: String) -> String {
                let value = attr(key)
                return (value as? String) ?? (value as? NSNumber)?.stringValue ?? ""
            }
            let role = text(kAXRoleAttribute)
            let secure = role == "AXSecureTextField" || (role == "AXTextField" && text(kAXSubroleAttribute) == "AXSecureTextField")
            var label = text(kAXTitleAttribute)
            if label.isEmpty && !secure { label = text(kAXValueAttribute) }
            if label.isEmpty { label = text(kAXDescriptionAttribute) }
            var point = CGPoint.zero
            var size = CGSize.zero
            if let position = attr(kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID() {
                AXValueGetValue(position as! AXValue, .cgPoint, &point)
            }
            if let dimensions = attr(kAXSizeAttribute), CFGetTypeID(dimensions) == AXValueGetTypeID() {
                AXValueGetValue(dimensions as! AXValue, .cgSize, &size)
            }
            let frame = CGRect(origin: point, size: size)
            if !label.isEmpty || !frame.isEmpty {
                result.append(UIElementInfo(id: path, role: secure ? "AXSecureTextField" : role, label: label, frame: frame,
                    enabled: attr(kAXEnabledAttribute) as? Bool ?? true))
            }
            guard !secure, depth < 12, visited < 400,
                  let children = attr(kAXChildrenAttribute) as? [AXUIElement] else { return }
            for (index, child) in children.enumerated() {
                if visited >= 400 { break }
                if depth == 0, let focused, !CFEqual(child, focused) { continue }
                walk(child, "\(path).\(index)", depth + 1)
            }
        }
        walk(root, "0", 0)
        return result
    }
}
