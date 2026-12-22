import CoreGraphics
import Foundation
import Testing
@testable import CarrierCore

private typealias Device = ServerShareStatus.Device
private typealias Blocked = ServerShareStatus.BlockedDevice

private let now = Date(timeIntervalSince1970: 1_000_000)
private func ago(_ minutes: Double) -> Double { (now.timeIntervalSince1970 - minutes * 60) * 1000 }

private func device(_ name: String, connected: Double? = 5, seen: Double = 0, token: Bool = false) -> Device {
    Device(id: "n-" + name, name: name, dnsName: name + ".tail1.ts.net", address: "100.64.0.9" + String(name.count), os: "iOS", token: token, connectedAt: connected.map(ago), lastSeenAt: ago(seen))
}

private func host(_ name: String, state: HostState = .connected, working: Int = 0, needsYou: Int = 0, at address: String? = nil) throws -> NetworkHost {
    NetworkHost(id: "h-" + name, name: name, url: try #require(URL(string: "ws://\(address ?? name + ".tail1.ts.net"):47770")), state: state, working: working, needsYou: needsYou)
}

@Test func aMachineThatDoesBothIsDrawnOnceUnderThisMacWithItsTwoLines() throws {
    let map = NetworkMap(devices: [device("phone"), device("mini")], blocked: [], hosts: [try host("mini"), try host("box")])
    #expect(map.left.map(\.id) == ["n-phone"] && map.right.map(\.id) == ["h-box"] && map.bottom.map(\.id) == ["h-mini"])
    #expect(map.bottom[0].incoming == .incoming && map.bottom[0].outgoing == .outgoing)
    let lines = NetworkMapLayout(map, width: 700).lines.filter { $0.machine == "h-mini" }
    #expect(lines.map(\.link) == [.incoming, .outgoing])
}

@Test func aHostIsRecognisedByTheAddressToo() throws {
    let phone = Device(id: "x", name: "other", address: "100.64.0.3", connectedAt: ago(1), lastSeenAt: ago(0))
    #expect(NetworkMap(devices: [phone], blocked: [], hosts: [try host("a", at: "100.64.0.3")]).bottom.count == 1)
    // everyone who comes through a tunnel is one entry, which is no machine in particular
    let tunnel = Device(id: "tunnel", name: "", address: "127.0.0.1", token: true, connectedAt: ago(1), lastSeenAt: ago(0))
    #expect(NetworkMap(devices: [tunnel], blocked: [], hosts: [try host("a", at: "127.0.0.1")]).left.map(\.id) == ["tunnel"])
}

@Test func aBlockedDeviceThatIsAlsoAHostIsOneMachineByItsName() throws {
    let map = NetworkMap(devices: [], blocked: [Blocked(id: "b", name: "mini"), Blocked(id: "c", name: "phone")], hosts: [try host("mini")])
    #expect(map.left.map(\.id) == ["c"] && map.left[0].incoming == .blocked && map.left[0].outgoing == nil)
    #expect(map.bottom.map(\.id) == ["h-mini"] && map.bottom[0].incoming == .blocked && map.bottom[0].outgoing == .outgoing)
}

@Test func moreThanThreeTwoWayMachinesStayInTheColumnWithTwoLinesEach() throws {
    let names = ["a", "bb", "ccc", "dddd"]
    let map = NetworkMap(devices: names.map { device($0) }, blocked: [], hosts: try names.map { try host($0) })
    #expect(map.bottom.isEmpty && map.left.isEmpty && map.right.count == 4)
    #expect(NetworkMapLayout(map, width: 700).lines.count == 8)
}

@Test func aLongColumnIsCutAndWhatNeedsThePersonGoesFirst() throws {
    let hosts = try (0..<9).map { try host("s\($0)", state: $0 == 7 ? .unreachable : .connected, needsYou: $0 == 8 ? 1 : 0) }
    let map = NetworkMap(devices: (0..<8).map { device("d\($0)") }, blocked: [], hosts: hosts)
    #expect(map.right.count == 7 && map.moreRight == 2 && map.right.prefix(2).map(\.id) == ["h-s7", "h-s8"])
    #expect(map.left.count == 8 && map.moreLeft == 0 && map.compact)
    #expect(map.right[0].outgoing == .down)
}

@Test func theDevicesHereNowComeBeforeTheOnesSeenAndTheBlockedFirst() {
    let map = NetworkMap(devices: [device("old", connected: nil, seen: 20), device("here")], blocked: [Blocked(id: "b", name: "kept")], hosts: [])
    #expect(map.left.map(\.incoming) == [.blocked, .incoming, .seen])
    #expect(map.left.map(\.outgoing) == [nil, nil, nil])
}

@Test(arguments: [500.0, 640, 760]) func nothingInTheMapOverlapsOrLeavesIt(width: CGFloat) throws {
    let both = ["mini", "studio", "laptop"]
    for count in [0, 1, 5, 12] {
        let map = NetworkMap(
            devices: (0..<count).map { device("d\($0)") } + both.map { device($0) }, blocked: [], hosts: try (0..<count).map { try host("s\($0)") } + both.map { try host($0) })
        let layout = NetworkMapLayout(map, width: width)
        let boxes = Array(layout.boxes.values) + [layout.center, layout.moreLeft, layout.moreRight].compactMap { $0 }
        let frame = CGRect(x: 0, y: 0, width: width, height: layout.height)
        for (index, box) in boxes.enumerated() {
            #expect(frame.insetBy(dx: -0.01, dy: -0.01).contains(box))
            for other in boxes[(index + 1)...] { #expect(box.intersects(other) == false) }
        }
    }
}

@Test func aLineRunsFromWhoConnectsToWhoAccepts() throws {
    let layout = NetworkMapLayout(NetworkMap(devices: [device("phone")], blocked: [], hosts: [try host("box")]), width: 700)
    let incoming = try #require(layout.lines.first { $0.link == .incoming }), outgoing = try #require(layout.lines.first { $0.link == .outgoing })
    #expect(incoming.from.x < incoming.to.x && incoming.to.x < layout.center.minX)
    #expect(outgoing.from.x > layout.center.maxX && outgoing.to.x > outgoing.from.x)
}

@Test func theSentenceSaysWhoSeesWhoseSessionsInBothLanguages() throws {
    let phone = NetworkMachine(device: device("phone")), box = NetworkMachine(host: try host("box")), both = NetworkMachine(device: device("mini"), host: try host("mini"))
    #expect(phone.sentence(mac: "Studio", bundle: english.bundle, locale: english.locale) == "phone sees and drives the sessions of Studio. Studio does not see its sessions.")
    #expect(box.sentence(mac: "Studio", bundle: english.bundle, locale: english.locale) == "Studio sees and drives the sessions of box. box does not see the ones of this Mac.")
    #expect(both.sentence(mac: "Studio", bundle: english.bundle, locale: english.locale) == "mini and Studio each see and drive the other’s sessions.")
    #expect(phone.sentence(mac: "Studio", bundle: spanish.bundle, locale: spanish.locale) == "phone ve y maneja las sesiones de Studio. Studio no ve las suyas.")
    #expect(NetworkMachine(blocked: Blocked(id: "b", name: "x")).sentence(mac: "Studio", bundle: spanish.bundle, locale: spanish.locale) == "x está bloqueado: no puede conectarse a este Mac.")
    // seen lately and not here now: it still has the way in
    let away = NetworkMachine(device: device("mini", connected: nil, seen: 9), host: try host("mini"))
    #expect(away.sentence(mac: "Studio", bundle: english.bundle, locale: english.locale).contains("each see and drive"))
}

@Test func theNoteOfAMachineSaysWhatGoesOnInIt() throws {
    func note(_ machine: NetworkMachine, _ language: (bundle: Bundle, locale: Locale)) -> String { machine.note(now: now, bundle: language.bundle, locale: language.locale) }
    #expect(note(.init(host: try host("a", working: 2, needsYou: 1)), english) == "2 working · 1 needs you")
    #expect(note(.init(host: try host("a", working: 1, needsYou: 2)), spanish) == "1 trabajando · 2 te necesitan")
    #expect(note(.init(host: try host("a", working: 2, needsYou: 1)), spanish) == "2 trabajando · 1 te necesita")
    #expect(note(.init(host: try host("a")), english) == "Idle")
    #expect(note(.init(host: try host("a", state: .blocked)), english) == "Not answering")
    #expect(note(.init(blocked: Blocked(id: "b", name: "x")), english) == "Blocked")
    #expect(note(.init(device: device("p", connected: nil, seen: 20)), english).hasPrefix("Seen "))
    #expect(note(.init(device: device("p")), english).hasPrefix("Tailscale · "))
}
