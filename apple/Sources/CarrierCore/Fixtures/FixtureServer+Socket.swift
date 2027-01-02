import CoreGraphics
import Foundation

extension FixtureServer {
    public func stop() {
        lock.lock(); stopped = true; lock.unlock()
        try? FileManager.default.removeItem(atPath: home)
    }

    private var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    /// The engine goes off under the app, as Stop does: its socket closes, the sessions service goes on.
    public func stopEngine() {
        locked { engineStopped = true }
        try? FileManager.default.removeItem(atPath: socketPath)
    }

    private func isOver(sessions: Bool) -> Bool { locked { stopped || (sessions == false && engineStopped) } }

    static func listen(path: String) throws -> Int32 {
        var address = sockaddr_un()
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { throw FixtureError.socket("path too long: \(path)") }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw FixtureError.socket("socket() failed") }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, Darwin.listen(fd, 4) == 0 else {
            Darwin.close(fd)
            throw FixtureError.socket("cannot listen on \(path)")
        }
        return fd
    }

    func accept(_ listener: Int32, sessions: Bool) {
        while isOver(sessions: sessions) == false {
            var ready = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 50) > 0 else { continue }
            let fd = Darwin.accept(listener, nil, nil)
            guard fd >= 0 else { continue }
            Thread.detachNewThread { [self] in
                var on: Int32 = 1
                // refused for a client that already left: writing to it would end the app with SIGPIPE
                if setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0 { serve(fd, sessions: sessions) }
                Darwin.close(fd)
            }
        }
        Darwin.close(listener)
    }

    /// The hello, then one reply per line until the client leaves or the server stops.
    private func serve(_ fd: Int32, sessions: Bool) {
        locked { if sessions { sessionsConnected += 1 } else { engineConnected += 1 } }
        guard send(sessions ? sessionsHello : hello, to: fd) else { return }
        defer { live.drop(fd) }
        var pending = Data()
        while isOver(sessions: sessions) == false {
            var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 50) >= 0 else { return }
            guard ready.revents != 0 else { continue }
            var chunk = [UInt8](repeating: 0, count: 4096)
            let n = read(fd, &chunk, chunk.count)
            guard n > 0 else { return }
            pending.append(contentsOf: chunk[..<n])
            while let end = pending.firstIndex(of: 0x0A) {
                let line = pending[pending.startIndex..<end]
                pending.removeSubrange(pending.startIndex...end)
                // this thread lives as long as the connection, so each request frees what it autoreleases (the JSON of the request)
                let sent = autoreleasepool { send(sessions ? sessionsReply(to: Data(line), on: fd) : reply(to: Data(line)), to: fd) }
                guard sent else { return }
                if sessions { announceAfter(Data(line)) } else if let request = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any], request["cmd"] as? String == "subscribe" { live.subscribeEngine(fd) }
            }
        }
    }

    /// Tells the subscribed connections of the engine's socket that something changed, as the engine does.
    func announceEngine() {
        for fd in live.listeningToEngine { _ = send(Self.line(#"{"event":"changed","topic":"engine"}"#), to: fd) }
    }

    /// What the engine's socket was asked so far, by request name, and how many connections it accepted.
    var engineRequests: [String: Int] { locked { engineAsked } }
    var engineConnections: Int { locked { engineConnected } }

    func reply(to line: Data) -> Data {
        let request = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
        if let cmd = request?["cmd"] as? String { locked { engineAsked[cmd, default: 0] += 1 } }
        guard let id = request?["id"] as? Int else { return Self.refused(nil, "request.invalid", "invalid request") }
        guard let cmd = request?["cmd"] as? String else { return Self.refused(id, "request.invalid", "invalid request") }
        let shown = cmd == "snapshot" ? locked { shownSnapshot } : nil
        let own = shown ?? ((request?["issue"] ?? request?["executionId"]) as? CustomStringConvertible).flatMap { data["\(cmd):\($0)"] }
        if let body = own ?? data[cmd], body.isEmpty == false { return Self.line("{\"id\":\(id),\"ok\":true,\"data\":" + String(decoding: body, as: UTF8.self) + "}") }
        if Self.controls.contains(cmd) { return Self.line("{\"id\":\(id),\"ok\":true}") }
        return Self.refused(id, "request.invalid", "unknown request")
    }

    /// What the sessions socket was asked so far, by request name.
    var sessionsRequests: [String: Int] { locked { sessionsAsked } }

    /// How many `send` requests carried `steer: true`.
    var sessionsSteers: Int { locked { sessionsSteered } }

    /// Configures a refusal code (`"session.notSteerable"` or `"request.invalid"`) for `send` with `steer: true`, or clears it with nil.
    func setSteerRefusal(_ code: String?) { locked { fixtureSteerRefusal = code } }

    /// How many connections the sessions socket has accepted so far.
    var sessionsConnections: Int { locked { sessionsConnected } }

    func locked<Value>(_ body: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// The row of a listed session, or the one of a provider run (a child a listed session holds in `children`, which the list leaves out as the host's does) with its parent named. Call it with the lock held.
    func listedOrChild(_ session: String) -> [String: Any]? {
        if let listed = chatSessions.first(where: { $0["id"] as? String == session }) { return listed }
        for parent in chatSessions {
            guard var child = (parent["children"] as? [[String: Any]])?.first(where: { $0["id"] as? String == session }) else { continue }
            child["parentSessionId"] = parent["id"]
            child["live"] = true
            child["archived"] = false
            return child
        }
        return nil
    }

    static func line(_ text: String) -> Data { Data((text + "\n").utf8) }

    func send(_ data: Data, to fd: Int32) -> Bool {
        live.writing.lock()
        defer { live.writing.unlock() }
        var sent = 0
        while sent < data.count {
            let n = data.withUnsafeBytes { write(fd, $0.baseAddress! + sent, data.count - sent) }
            if n > 0 { sent += n } else if n < 0 && errno == EINTR { continue } else { return false }
        }
        return true
    }
}
