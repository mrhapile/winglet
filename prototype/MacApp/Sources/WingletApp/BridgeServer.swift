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
        token = try Self.loadKey(dir.appendingPathComponent("bridge.key"))
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: print("Winglet bridge ready on 127.0.0.1:8765")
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

    private static func loadKey(_ url: URL) throws -> String {
        // Never replace an existing credential, even if another launch wins creation.
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        if fd >= 0 {
            let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            let key = UUID().uuidString + UUID().uuidString
            guard fchmod(fd, 0o600) == 0 else { throw CocoaError(.fileWriteNoPermission) }
            try file.write(contentsOf: Data(key.utf8))
            try file.close()
            return key
        }
        guard errno == EEXIST else { throw CocoaError(.fileWriteUnknown) }
        let existing = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard existing >= 0 else { throw CocoaError(.fileReadNoPermission) }
        let file = FileHandle(fileDescriptor: existing, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(existing, &info) == 0, info.st_uid == geteuid(), info.st_nlink == 1,
              info.st_mode & S_IFMT == S_IFREG, info.st_size == 72,
              (info.st_mode & 0o7777 == 0o600 || fchmod(existing, 0o600) == 0),
              let data = try file.read(upToCount: 72), data.count == 72,
              let key = String(data: data, encoding: .ascii),
              UUID(uuidString: String(key.prefix(36))) != nil,
              UUID(uuidString: String(key.suffix(36))) != nil
        else { throw CocoaError(.fileReadCorruptFile) }
        return key
    }

    private static func allowedHost(_ value: String) -> Bool {
        guard value.utf8.count <= 259, value.utf8.allSatisfy({ $0 < 128 }) else { return false }
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard parts[1].allSatisfy({ $0.isNumber }), let port = UInt16(parts[1]), port > 0 else { return false }
        } else if parts.count != 1 { return false }
        let host = parts[0].lowercased()
        if host == "127.0.0.1" || host == "localhost" { return true }
        guard host.count <= 253, host.hasSuffix(".ts.net") else { return false }
        return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            (1...63).contains(label.count) && label.first != "-" && label.last != "-" &&
                label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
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
            guard Self.allowedHost(headers["host"] ?? ""),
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
