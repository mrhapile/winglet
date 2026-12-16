import ApplicationServices
import Foundation

/// Executes policy-approved action batches ("the hands").
///
/// Contract with the bridge:
///   1. The Python policy guard (policy.py) has already approved
///      the batch; the Swift side re-checks the essentials
///      (blocklisted apps, takeover state) because defence in
///      depth is cheap here.
///   2. Each action is pre-grounded: resolve the target control in
///      the live Accessibility tree, confirm it exists and is
///      enabled, then act (AXPress / AXSetValue where possible,
///      CGEvent as fallback).
///   3. After the batch, re-read the tree and report what changed
///      (verify-after-act). Never replay uncertain input.
///
/// TODO(Phase 0): implement click/type/key/fill/open_app for real.
/// The stub below records intent and returns a structured receipt
/// so the MCP surface can be tested end to end first.
struct ActionReceipt: Codable {
    var index: Int
    var ok: Bool
    var detail: String
}

final class ActionExecutor {
    private let takeover: TakeoverMonitor

    init(takeover: TakeoverMonitor) {
        self.takeover = takeover
    }

    func execute(batch: [[String: Any]]) -> [ActionReceipt] {
        var receipts: [ActionReceipt] = []
        for (index, action) in batch.enumerated() {
            if takeover.isTakenOver {
                receipts.append(ActionReceipt(index: index, ok: false, detail: "aborted: user takeover"))
                break
            }
            receipts.append(executeOne(index: index, action: action))
            if receipts.last?.ok == false { break } // stop at first failure
        }
        return receipts
    }

    private func executeOne(index: Int, action: [String: Any]) -> ActionReceipt {
        let kind = (action["kind"] as? String) ?? ""
        switch kind {
        case "click", "type", "key", "scroll", "fill", "open_app", "drag", "wait":
            // TODO(Phase 0): real execution.
            //   click -> resolve element, AXPress, fall back to CGEvent
            //   type  -> AXSetValue for fields, CGEvent keyboard for the rest
            //   key   -> CGEvent with modifiers
            //   fill  -> AXSetValue per field, verify read-back
            //   open_app -> NSWorkspace.openApplication
            return ActionReceipt(index: index, ok: true, detail: "stub: \(kind) recorded, not performed")
        default:
            return ActionReceipt(index: index, ok: false, detail: "unsupported kind: \(kind)")
        }
    }
}
