import Foundation
import Network

/// Serves the MCP-style tool surface to Muse.
///
/// Transport plan (Phase 0):
///   - Listen on localhost only (127.0.0.1:8765).
///   - `tailscale serve` fronts it with HTTPS on the Mac's
///     MagicDNS name (publicly trusted certificate), so Muse's
///     custom connector can reach it with the API key held in
///     Muse's Secure Vault. The app itself never sees or stores
///     that key; it checks a local pairing token instead.
///   - Tools: screen.state, ui.act, session.stop, session.start,
///     overlay.annotate — same shapes as prototype/bridge.py,
///     which is the reference implementation and test oracle.
///
/// TODO(Phase 0): implement the HTTP listener + JSON-RPC dispatch
/// mirroring bridge.py's `handle()`. The Python policy guard's
/// rules must be ported (or the Python bridge run as a sidecar)
/// so ui.act is guarded on this side too — defence in depth.
final class BridgeServer {
    private var listener: NWListener?
    let port: UInt16 = 8765

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!
        )
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { connection in
            // TODO(Phase 0): parse one JSON-RPC request per
            // connection, dispatch to the session components,
            // reply with the tool result. Refuse everything while
            // the session is stopped except session.start.
            connection.cancel()
        }
        listener.start(queue: .main)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }
}
