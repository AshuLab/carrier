import Foundation

// What the Server page says about letting other devices connect to this Mac's server (docs/macos/settings-server.md): the answer of `carrier server status --json`, the command that
// starts or stops it, and the address, the SSH line and the words that follow from them. Pure; the model that runs the command is `ServerShareModel`.

/// `carrier server status --json`: whether the remote connection runs and where, the token file, and what Tailscale says of this Mac.
public struct ServerShareStatus: Decodable, Equatable, Sendable {
    public struct Listen: Decodable, Equatable, Sendable {
        public let host: String
        public let port: Int

        public init(host: String, port: Int) { (self.host, self.port) = (host, port) }
    }

    public struct Tailscale: Decodable, Equatable, Sendable {
        public let installed: Bool
        /// Tailscale's own state: "Running", "NeedsLogin", "Stopped"…; nil when it is not installed.
        public let state: String?
        public let ips: [String]?
        public let dnsName: String?

        public init(installed: Bool, state: String? = nil, ips: [String]? = nil, dnsName: String? = nil) { (self.installed, self.state, self.ips, self.dnsName) = (installed, state, ips, dnsName) }

        /// The IPv4 address `--listen` takes, when Tailscale is running and gave one.
        public var address: String? { state == "Running" ? ips?.first : nil }
    }

    /// The login job of `carrier server install`: its file is there, launchd has it loaded, and what it runs is gone (`stale`; nil from a `carrier` that does not say).
    public struct Startup: Decodable, Equatable, Sendable {
        public let installed: Bool
        public let loaded: Bool
        public let stale: Bool?

        public init(installed: Bool, loaded: Bool = false, stale: Bool? = nil) { (self.installed, self.loaded, self.stale) = (installed, loaded, stale) }
    }

    /// The server code (`ServerCode`): the address a phone reaches, and the link without the token. Nil while the server does not run or listens only on this Mac, which no phone reaches.
    public struct Code: Decodable, Equatable, Sendable {
        public let address: String
        public let link: String

        public init(address: String, link: String) { (self.address, self.link) = (address, link) }
    }

    /// A device that uses this server or used it in the last seven days (docs/adr/server/0109); times are milliseconds since 1970 and `connectedAt` is there while it is connected.
    public struct Device: Decodable, Equatable, Identifiable, Sendable {
        public let id: String
        /// Its Tailscale machine name; empty for the one entry of everyone who comes through an SSH tunnel.
        public let name: String
        public let dnsName: String?
        public let address: String?
        /// The system, as Tailscale says it ("iOS", "macOS", "linux"…).
        public let os: String?
        /// It came in with the token and not as an own device.
        public let token: Bool
        public let connectedAt: Double?
        public let lastSeenAt: Double

        public init(id: String, name: String, dnsName: String? = nil, address: String? = nil, os: String? = nil, token: Bool = false, connectedAt: Double? = nil, lastSeenAt: Double) {
            (self.id, self.name, self.dnsName, self.address, self.os, self.token, self.connectedAt, self.lastSeenAt) = (id, name, dnsName, address, os, token, connectedAt, lastSeenAt)
        }

        /// Everyone who comes through an SSH tunnel: nothing tells one from another, so it cannot be blocked.
        public var isTunnel: Bool { id == "tunnel" }
    }

    /// A device the person keeps out.
    public struct BlockedDevice: Decodable, Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let address: String?

        public init(id: String, name: String, address: String? = nil) { (self.id, self.name, self.address) = (id, name, address) }
    }

    public let running: Bool
    public let listen: Listen?
    public let pid: Int?
    /// Milliseconds since 1970 when the server began to listen.
    public let startedAt: Double?
    public let serverId: String?
    public let version: String?
    public var startup: Startup?
    public let tokenFile: String
    public let tailscale: Tailscale
    public let code: Code?
    /// Nil from a `carrier` that does not say who connects.
    public var devices: [Device]?
    /// Nil when its file cannot be read, or from a `carrier` that does not say it (`devices` is nil too then).
    public var blocked: [BlockedDevice]?

    public init(
        running: Bool, listen: Listen?, pid: Int? = nil, startedAt: Double? = nil, serverId: String? = nil, version: String? = nil, startup: Startup? = nil, tokenFile: String, tailscale: Tailscale, code: Code? = nil, devices: [Device]? = nil, blocked: [BlockedDevice]? = nil
    ) {
        (self.running, self.listen, self.pid, self.startedAt, self.serverId, self.version, self.startup, self.tokenFile, self.tailscale, self.code, self.devices, self.blocked) = (running, listen, pid, startedAt, serverId, version, startup, tokenFile, tailscale, code, devices, blocked)
    }

    /// The same, with the login job as given.
    public func with(startup: Startup) -> ServerShareStatus {
        var copy = self
        copy.startup = startup
        return copy
    }
}

public func decodeServerShare(_ data: Data) -> ServerShareStatus? { try? JSONDecoder().decode(ServerShareStatus.self, from: data) }

/// The `carrier server` arguments that write again a login job whose program is gone, such as `node …/main.js` an older app installed (ADR 0108), for the app's `carrier`, where it listens.
/// A server that is up and not working for a person (`working`) is replaced now; one that is working is left until it is not; one that is down stays down, its job only rewritten for the next login.
public func serverJobInstall(_ status: ServerShareStatus, working: Bool) -> [String]? {
    guard status.startup?.installed == true, status.startup?.stale == true else { return nil }
    guard status.running else { return ["install", "--at-login"] }
    return working ? nil : ["install"]
}

/// Where the server listens when it is turned on: this Mac's Tailscale address when Tailscale runs (so a device on the tailnet reaches it from anywhere), else this Mac's loopback, which only an SSH tunnel reaches.
public func serverShareListen(_ tailscale: ServerShareStatus.Tailscale, port: Int = 47770) -> String { "\(tailscale.address ?? "127.0.0.1"):\(port)" }

/// The program and arguments of `carrier server <action>` (`--listen` for start, `--json` for status), run with `CARRIER_HOME` set to the Carrier folder; nil while `node` or `carrier` is missing.
public func serverShareCommand(settings: SetupSettings, carrier: String?, environment: [String: String], arguments: [String], home: String = NSHomeDirectory()) -> (program: String, arguments: [String], environment: [String: String])? {
    guard let carrier, startMissing(settings, carrier: carrier).isEmpty else { return nil }
    var environment = environment
    environment["PATH"] = enginePath(detected: settings.path, node: settings.node)
    environment["CARRIER_HOME"] = carrierFolder(environment: environment, home: home)
    let run = carrierProgram(carrier: carrier, node: settings.node, arguments: ["server"] + arguments)
    return (run.program, run.arguments, environment)
}

/// How another Mac adds this one: the name of this Mac on the tailnet when it has one (it follows the Mac when its address changes), else the address; with the port. Through SSH it is the loopback of the machine that opened the tunnel.
public func serverShareAddress(_ status: ServerShareStatus) -> String? {
    guard status.running, let listen = status.listen else { return nil }
    if status.tailscale.address == listen.host, let name = status.tailscale.dnsName { return "\(name):\(listen.port)" }
    return "\(listen.host):\(listen.port)"
}

/// The port the tunnel takes on the device that opens it: not the server's own (47770), so it does not clash with a Carrier server that device runs itself.
public let serverSSHLocalPort = 47771

/// What that device types in Add Remote Host once the tunnel is open.
public var serverShareSSHAddress: String { "127.0.0.1:\(serverSSHLocalPort)" }

/// The line that opens an SSH tunnel to the server: the port on the other device's side is `serverSSHLocalPort`, and the address behind it is where the server listens, so it holds whether it listens on
/// loopback or on Tailscale. `host` is how the other device reaches this Mac with SSH (its name on the network, its address, or its tailnet name).
public func serverShareSSHCommand(user: String, host: String, listen: ServerShareStatus.Listen) -> String {
    "ssh -N -L \(serverSSHLocalPort):\(listen.host):\(listen.port) \(user)@\(host)"
}

/// The names under which another device can reach this Mac with SSH, the first being the one to offer: its Bonjour name, its address on the local network and, when Tailscale runs, its tailnet name.
public func serverShareSSHHosts(localName: String?, lanAddress: String?, tailnetName: String?) -> [String] {
    var hosts: [String] = []
    for candidate in [localName.map(bonjourName), lanAddress, tailnetName] {
        if let candidate, candidate.isEmpty == false, hosts.contains(candidate) == false { hosts.append(candidate) }
    }
    return hosts
}

/// What `carrier server` is asked to turn the remote connection on: with the login job installed the job decides where it listens and `--listen` is refused, so it is left out.
public func serverShareStartArguments(_ status: ServerShareStatus) -> [String] {
    status.startup?.installed == true ? ["start"] : ["start", "--listen", serverShareListen(status.tailscale)]
}

/// A host name as Bonjour says it: with `.local` at the end unless it is already a dotted name.
public func bonjourName(_ name: String) -> String { name.isEmpty || name.contains(".") ? name : name + ".local" }

/// The command that checks the tunnel and the token from the other device: it answers 200 and the server's id.
public func serverShareTestCommand(token: String) -> String { "curl -i --oauth2-bearer \(token) http://\(serverShareSSHAddress)/info" }

/// What the Tailscale row says: its state in a word key for the page to say.
public enum ServerShareTailscale: Equatable, Sendable {
    case notInstalled, signedOut, stopped
    /// Running; the name and address to give another device are `serverShareAddress`'s.
    case running

    public init(_ tailscale: ServerShareStatus.Tailscale) {
        guard tailscale.installed else { self = .notInstalled; return }
        switch tailscale.state {
        case "Running": self = .running
        case "NeedsLogin", "NeedsMachineAuth": self = .signedOut
        default: self = .stopped
        }
    }
}

/// How long the server has been up and since when: "Running for 3 h 12 min, since 15:04", with the day when it started on another one. Under a minute it says so.
public func serverUptime(since started: Date, now: Date = Date(), bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.day, .hour, .minute]
    formatter.unitsStyle = .abbreviated
    formatter.maximumUnitCount = 2
    var calendar = Calendar.current
    calendar.locale = locale
    formatter.calendar = calendar
    let seconds = max(0, now.timeIntervalSince(started))
    let duration = seconds < 60 ? Copy.serverUptimeJustNow(bundle: bundle, locale: locale) : (formatter.string(from: seconds) ?? "")
    var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
    if calendar.isDate(started, inSameDayAs: now) == false { style = style.month(.abbreviated).day() }
    let time = started.formatted(style)
    return Copy.serverUptime(duration: duration, time: time, bundle: bundle, locale: locale)
}

/// What the Startup row says: the login job is not there, it is and the server runs, or it is and the server is not listening (waiting for Tailscale to come up, or failing).
public enum ServerStartupState: Equatable, Sendable {
    case off, on, waitingForTailscale, notRunning

    public init(_ status: ServerShareStatus) {
        guard status.startup?.installed == true else { self = .off; return }
        if status.running { self = .on; return }
        self = status.tailscale.installed && status.tailscale.state != "Running" ? .waitingForTailscale : .notRunning
    }
}

/// Where the login job listens: Tailscale's address, whatever it is when the Mac starts, when Tailscale is on this Mac, else the loopback for an SSH tunnel.
public func serverStartupListen(_ tailscale: ServerShareStatus.Tailscale, port: Int = 47770) -> String { tailscale.installed ? "tailscale:\(port)" : "127.0.0.1:\(port)" }

/// The popover of the server's row: its process, version, where it listens, its id and its log.
public func serverDetailsText(_ status: ServerShareStatus, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard status.running, let listen = status.listen else { return nil }
    let folder = (status.tokenFile as NSString).deletingLastPathComponent
    return Copy.serverDetails(
        pid: status.pid.map(String.init) ?? "?", version: status.version ?? "?", address: "\(listen.host):\(listen.port)", id: status.serverId ?? "?",
        log: folder.isEmpty ? "" : folder + "/server/logs/server.log", bundle: bundle, locale: locale)
}
