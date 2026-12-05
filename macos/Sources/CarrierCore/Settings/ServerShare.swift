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

    public let running: Bool
    public let listen: Listen?
    public let tokenFile: String
    public let tailscale: Tailscale

    public init(running: Bool, listen: Listen?, tokenFile: String, tailscale: Tailscale) { (self.running, self.listen, self.tokenFile, self.tailscale) = (running, listen, tokenFile, tailscale) }
}

public func decodeServerShare(_ data: Data) -> ServerShareStatus? { try? JSONDecoder().decode(ServerShareStatus.self, from: data) }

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

/// The line that opens an SSH tunnel to the server: the port on the other Mac's side is this one, and the address behind it is where the server listens, so it holds whether it listens on loopback or on Tailscale.
/// `host` is how the other Mac reaches this one with SSH (its tailnet name, or its name on the network).
public func serverShareSSHCommand(user: String, host: String, listen: ServerShareStatus.Listen) -> String {
    "ssh -N -L \(listen.port):\(listen.host):\(listen.port) \(user)@\(host)"
}

/// What the Tailscale row says: its state in a word key for the page to say.
public enum ServerShareTailscale: Equatable, Sendable {
    case notInstalled, signedOut, stopped
    /// Running: this Mac's name on the tailnet (or its address).
    case running(name: String)

    public init(_ tailscale: ServerShareStatus.Tailscale) {
        guard tailscale.installed else { self = .notInstalled; return }
        switch tailscale.state {
        case "Running": self = .running(name: tailscale.dnsName ?? tailscale.ips?.first ?? "")
        case "NeedsLogin", "NeedsMachineAuth": self = .signedOut
        default: self = .stopped
        }
    }
}
