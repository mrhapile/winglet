import Foundation
import Network

// One bounded HTTP request per connection. Never advertise a service or bind a wildcard.
final class BridgeServer {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "Winglet.HTTP")
    private let token: String
    private let bridge: Bridge

    init(bridge: Bridge) throws {
        self.bridge = bridge
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: 8765)
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters)
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true).appendingPathComponent("Winglet")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        // Rotate at launch. Keep the bootstrap key outside the checkout and out of logs.
        token = UUID().uuidString + UUID().uuidString
        let key = dir.appendingPathComponent("bridge.key")
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                guard let self else { return }
                do {
                    let temp = dir.appendingPathComponent(UUID().uuidString)
                    guard FileManager.default.createFile(atPath: temp.path, contents: Data(self.token.utf8),
                        attributes: [.posixPermissions: 0o600]), rename(temp.path, key.path) == 0
                    else { throw CocoaError(.fileWriteUnknown) }
                    print("Winglet bridge ready on 127.0.0.1:8765")
                } catch {
                    self.listener.cancel()
                    print("Winglet bridge: could not provision local key")
                }
            case .failed(let error): print("Winglet bridge listener failed: \(error)")
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { connection.cancel(); return }
            connection.start(queue: self.queue)
            self.queue.asyncAfter(deadline: .now() + 45) { [weak connection] in connection?.cancel() }
            self.receive(connection, Data())
        }
        listener.start(queue: queue)
    }

    private func receive(_ connection: NWConnection, _ previous: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] part, _, done, error in
            guard let self, error == nil, let part, !part.isEmpty else { connection.cancel(); return }
            let data = previous + part
            func more() {
                if done { connection.cancel() } else { self.receive(connection, data) }
            }
            guard let split = data.range(of: Data("\r\n\r\n".utf8)) else {
                if data.count > 8192 { self.send(connection, "413 Payload Too Large") } else { more() }
                return
            }
            guard split.lowerBound <= 8192, let head = String(data: data[..<split.lowerBound], encoding: .utf8)
            else { self.send(connection, "400 Bad Request"); return }
            let lines = head.components(separatedBy: "\r\n")
            guard ["POST / HTTP/1.1","POST /rpc HTTP/1.1","POST /mcp HTTP/1.1"].contains(lines.first ?? "")
            else { self.send(connection, "400 Bad Request"); return }
            var headers = [String:String]()
            for line in lines.dropFirst() {
                let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                guard pair.count == 2, headers[pair[0].lowercased()] == nil else {
                    self.send(connection, "400 Bad Request"); return
                }
                headers[pair[0].lowercased()] = pair[1].trimmingCharacters(in: .whitespaces)
            }
            guard ["127.0.0.1:8765","localhost:8765"].contains(headers["host"] ?? ""),
                  headers["origin"] == nil, headers["authorization"] == "Bearer " + self.token else {
                self.send(connection, "403 Forbidden"); return
            }
            guard headers["transfer-encoding"] == nil,
                  headers["content-type"]?.lowercased().split(separator: ";").first == "application/json",
                  let size = Int(headers["content-length"] ?? ""), (1...524288).contains(size)
            else { self.send(connection, "400 Bad Request"); return }
            let body = data[split.upperBound...]
            if body.count < size { more(); return }
            guard body.count == size, let request = (try? JSONSerialization.jsonObject(with: body)) as? Object else {
                self.send(connection, "400 Bad Request"); return
            }
            Task { @MainActor in
                let reply = await self.bridge.handle(request)
                self.send(connection, reply == nil ? "204 No Content" : "200 OK", reply)
            }
        }
    }

    private func send(_ connection: NWConnection, _ status: String, _ json: Object? = nil) {
        let body = json.flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data()
        let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
    }
}
