import Foundation

/// What the menu bar icon draws, derived from the connection and the snapshot.
public struct IconState: Equatable {
    public var connected: Bool   // false when Carrier is stopped or an incompatible version
    public var working: Int      // epics with status running, written beside the logo when there are any
    public var attention: Int    // epics needing a person, plus 1 when the snapshot has a problem
    /// Chat sessions that need a person on a host that answers and is not muted (`sessionsNeedingYou`, the Dock badge's rule). They light the same orange dot; the count stays the epics'.
    public var sessionsWaiting = 0
    public var failed = false    // one of those epics stopped on an error: the dot is red
    public var animates: Bool    // whether the logo's trail may move
    public var awake = false     // the Mac is being kept awake (Keep awake), drawn as a small cup after the rest
    public var call: CallIcon?   // the voice call under way, drawn as a dark pill

    public init(connected: Bool = false, working: Int = 0, attention: Int = 0, sessionsWaiting: Int = 0, animates: Bool = true) {
        self.connected = connected
        self.working = working
        self.attention = attention
        self.sessionsWaiting = sessionsWaiting
        self.animates = animates
    }

    public init(_ state: ConnectionState, animates: Bool = true) {
        guard case .running(let snapshot) = state else {
            self.init(animates: animates)
            return
        }
        self.init(
            connected: true,
            working: snapshot.epics.filter { $0.status == .running }.count,
            attention: snapshot.epics.filter { $0.status == .needsHuman }.count + (snapshot.problem == nil ? 0 : 1),
            animates: animates
        )
        failed = snapshot.epics.contains { $0.status == .needsHuman && Attention(kind: $0.needsHumanKind) == .error }
    }

    /// The dot, orange or, with `failed`, red. A call that asks for permission is one of the sessions that wait, and does not light it while its orange pill is there to say so.
    public var dot: Bool { attention > 0 || sessionsWaiting > (call?.asks == true ? 1 : 0) }

    /// The two stripes of the logo's trail blink one after the other while epics run.
    public var trailMoves: Bool { animates && working > 0 }

    /// The handset blinks until the call is answered.
    public var phoneRings: Bool { animates && call.map { $0.time == nil && $0.asks == false } == true }

    /// What the picture says, for VoiceOver (after the app's name) and for the pointer; the pointer gets nothing while there is nothing to say.
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> (label: String, tip: String?) {
        func word(_ part: Copy.IconWords) -> String { Copy.iconWords(part: part, bundle: bundle, locale: locale) }
        var parts: [String] = []
        if working > 0 { parts.append(Copy.epicsByState(state: .running, count: working, bundle: bundle, locale: locale)) }
        if dot { parts.append(word(.needsYou)) }
        if let call { parts.append(word(call.asks ? .asks : call.time == nil ? .calling : .inCall)) }
        if awake { parts.append(word(.other)) }
        let said = parts.joined(separator: ", ")
        let name = Copy.appName(bundle: bundle, locale: locale)
        return parts.isEmpty ? (name, nil) : ("\(name), \(said)", said.prefix(1).uppercased() + said.dropFirst())
    }
}
