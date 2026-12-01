import CarrierCore
import Darwin
import Foundation

/// What runs on a terminal's tty, read with libproc and no child process: the processes whose controlling terminal is the tty (`stat(tty).st_rdev`,
/// `proc_listpids(PROC_TTY_ONLY)`), each one's start and executable, the foreground ones' argv (`KERN_PROCARGS2`) and the TCP listening sockets among their
/// file descriptors. About 0.3 ms for twelve terminals, against 18 ms for the `ps` this replaces and 387 ms for an `lsof` each
/// ([research](../../../../../docs/research/terminal-git-ports-and-remote-detection.md)).
/// `libproc.h` calls its interfaces private and subject to change: this is the only file that uses them, and a process it cannot read is left out.
struct SystemProcessSampler: ProcessSampler {
    struct Unreadable: Error {}

    func sample(ttys: [String]) throws -> [String: TTYProcesses] {
        var found: [String: TTYProcesses] = [:]
        for tty in ttys {
            var info = stat()
            guard stat("/dev/" + tty, &info) == 0 else { continue }
            var processes: [SampledProcess] = []
            var ports: Set<Int> = []
            for pid in try pids(on: info.st_rdev) {
                var bsd = proc_bsdinfo()
                guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, Int32(MemoryLayout<proc_bsdinfo>.size)) == MemoryLayout<proc_bsdinfo>.size,
                      bsd.pbi_status != 5 // SZOMB: ended, not yet reaped
                else { continue }
                let foreground = bsd.e_tpgid == bsd.pbi_pgid
                processes.append(SampledProcess(
                    name: name(of: pid, comm: bsd.pbi_comm),
                    startedAt: Date(timeIntervalSince1970: TimeInterval(bsd.pbi_start_tvsec) + TimeInterval(bsd.pbi_start_tvusec) / 1_000_000),
                    foreground: foreground, arguments: foreground ? arguments(of: pid) : [], pid: pid))
                ports.formUnion(listeningPorts(of: pid))
            }
            if processes.isEmpty == false { found[tty] = TTYProcesses(processes: processes, ports: ports.sorted()) }
        }
        return found
    }

    /// The pids of the tty, lowest first so that a job's leader comes before what it starts.
    private func pids(on device: dev_t) throws -> [pid_t] {
        let tty = UInt32(bitPattern: device)
        let needed = proc_listpids(UInt32(PROC_TTY_ONLY), tty, nil, 0)
        guard needed >= 0 else { throw Unreadable() }
        // room for what starts between the two calls
        var pids = [pid_t](repeating: 0, count: Int(needed) / MemoryLayout<pid_t>.size + 8)
        let used = proc_listpids(UInt32(PROC_TTY_ONLY), tty, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard used >= 0 else { throw Unreadable() }
        return pids.prefix(Int(used) / MemoryLayout<pid_t>.size).filter { $0 > 0 }.sorted()
    }

    /// The executable's name from its path; a login shell's `argv[0]` is `-zsh` and this is `zsh`. The kernel's short name when the path is not readable.
    private func name(of pid: pid_t, comm: (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar)) -> String {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        if proc_pidpath(pid, &path, UInt32(path.count)) > 0 {
            return URL(fileURLWithPath: String(cString: path)).lastPathComponent
        }
        return withUnsafeBytes(of: comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// The process's argv, program first: `argc`, the executable's path, padding NULs, then `argc` strings.
    private func arguments(of pid: pid_t) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        let argc = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        let strings = buffer[MemoryLayout<Int32>.size..<size].split(separator: 0, omittingEmptySubsequences: true)
        // the first string is the executable's path
        return strings.dropFirst().prefix(argc).map { String(decoding: $0, as: UTF8.self) }
    }

    private func listeningPorts(of pid: pid_t) -> [Int] {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / MemoryLayout<proc_fdinfo>.size + 8)
        let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &descriptors, Int32(descriptors.count * MemoryLayout<proc_fdinfo>.size))
        guard used > 0 else { return [] }
        return descriptors.prefix(Int(used) / MemoryLayout<proc_fdinfo>.size).compactMap { descriptor in
            guard descriptor.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) else { return nil }
            var socket = socket_fdinfo()
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &socket, Int32(MemoryLayout<socket_fdinfo>.size)) == MemoryLayout<socket_fdinfo>.size,
                  socket.psi.soi_kind == Int32(SOCKINFO_TCP), socket.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
            else { return nil }
            // the port is in network order in the low 16 bits
            return Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: socket.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport)))
        }
    }
}
