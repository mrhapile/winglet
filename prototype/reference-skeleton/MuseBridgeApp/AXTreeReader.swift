import ApplicationServices
import Foundation

/// Reads the macOS Accessibility tree of a window into a compact,
/// Codable structure ("structure before pixels").
///
/// Muse receives this first: roles, labels, enabled state, and
/// frames for the controls in the selected window. Most actions
/// resolve from this tree locally in milliseconds, which is how the
/// bridge closes much of Skydive's latency gap without a video
/// model. Screenshots are the fallback, not the default.
///
/// Requires the Accessibility permission (already granted on
/// akash's Mac).
struct AXNode: Codable {
    var role: String
    var label: String?
    var value: String?
    var enabled: Bool
    var frame: [Double]? // [x, y, w, h] in window points
    var children: [AXNode]
}

enum AXTreeReader {
    /// Snapshot the focused window of the frontmost application.
    static func snapshotFocusedWindow(maxDepth: Int = 12) -> AXNode? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedApp: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedApplicationAttribute as CFString, &focusedApp
        ) == .success, let app = focusedApp else {
            return nil
        }
        var focusedWindow: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            app as! AXUIElement, kAXFocusedWindowAttribute as CFString, &focusedWindow
        ) == .success, let window = focusedWindow else {
            return nil
        }
        return node(from: window as! AXUIElement, depth: 0, maxDepth: maxDepth)
    }

    private static func node(from element: AXUIElement, depth: Int, maxDepth: Int) -> AXNode {
        func string(_ attribute: String) -> String? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
            else { return nil }
            return value as? String
        }
        func bool(_ attribute: String) -> Bool {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
            else { return false }
            return (value as? Bool) ?? false
        }

        var children: [AXNode] = []
        if depth < maxDepth {
            var rawChildren: CFTypeRef?
            if AXUIElementCopyAttributeValue(
                element, kAXChildrenAttribute as CFString, &rawChildren
            ) == .success, let list = rawChildren as? [AXUIElement] {
                children = list.map { node(from: $0, depth: depth + 1, maxDepth: maxDepth) }
            }
        }

        return AXNode(
            role: string(kAXRoleAttribute) ?? "unknown",
            label: string(kAXTitleAttribute) ?? string(kAXDescriptionAttribute),
            value: string(kAXValueAttribute),
            enabled: bool(kAXEnabledAttribute),
            frame: nil, // TODO(Phase 0): read kAXPosition/kAXSize into window points
            children: children
        )
    }
}
