import CarrierCore
import Darwin
import Foundation
import Testing

@testable import Carrier

/// The libproc reading itself, once, on a real pty: a shell that is the session leader of a pty, a listening child of it, and the sampler finding the port,
/// the child and the shell by the tty alone. Everything it starts is of this test and is ended by the pid captured here.
struct SystemProcessSamplerTests {
    private func freePort() throws -> Int {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) } }
        try #require(bound == 0 && named == 0)
        return Int(UInt16(bigEndian: address.sin_port))
    }

    @Test func findsTheListeningPortAndTheProgramsOfAPtyByItsTTY() async throws {
        let port = try freePort()
        let master = posix_openpt(O_RDWR | O_NOCTTY)
        try #require(master >= 0 && grantpt(master) == 0 && unlockpt(master) == 0)
        defer { close(master) }
        let slave = try #require(ptsname(master).map { String(cString: $0) })

        // a shell that is the leader of a session of its own, with the pty as its controlling terminal, that starts a listener and waits for it
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        for descriptor in 0...2 { posix_spawn_file_actions_addopen(&actions, Int32(descriptor), slave, O_RDWR, 0) }
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))
        var pid: pid_t = 0
        let arguments = ["sh", "-c", "/usr/bin/nc -l 127.0.0.1 \(port); true"]
        let argv = arguments.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        try #require(posix_spawn(&pid, "/bin/sh", &actions, &attributes, argv, environ) == 0)
        // the session's process group is the shell's pid: end it, and only it
        defer { kill(-pid, SIGKILL); var status: Int32 = 0; waitpid(pid, &status, 0) }

        let tty = slave.replacingOccurrences(of: "/dev/", with: "")
        var found: TTYProcesses?
        for _ in 0..<100 where found?.ports.contains(port) != true {
            try await Task.sleep(for: .milliseconds(50))
            found = try SystemProcessSampler().sample(ttys: [tty])[tty]
        }
        let sampled = try #require(found)
        #expect(sampled.ports == [port])
        #expect(sampled.commands.contains("nc"))
        // the shell is `sh` as it was started and bash or sh by its executable, and the job it started is in the foreground with it
        let shell = try #require(sampled.processes.first { $0.arguments.first == "sh" })
        #expect(shell.foreground && sampled.processes.first { $0.name == "nc" }?.foreground == true)
        #expect(sampled.processes.allSatisfy { $0.startedAt > Date().addingTimeInterval(-60) && $0.startedAt <= Date() })
        // the foreground job's argv comes with it, the program first
        #expect(sampled.processes.first { $0.name == "nc" }?.arguments == ["/usr/bin/nc", "-l", "127.0.0.1", String(port)])
        // a tty nobody has, and one that does not exist, give nothing and no error
        #expect(try SystemProcessSampler().sample(ttys: ["ttys999", "nope"]).isEmpty)
    }
}
