import Foundation
import Testing

@testable import CarrierCore

// The server code's link is a contract: `server-code.json` is written by src/terminal/cli/commands/server-status.test.ts (UPDATE_FIXTURES=1) from the parts the server joins,
// and the app reads the same link back to the same parts, and joins the same parts to the same link.
private struct Golden {
    let cases: [[String: Any]]
    let refused: [[String: Any]]

    init() throws {
        let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("server-code.json"))
        let file = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        cases = try #require(file["cases"] as? [[String: Any]])
        refused = try #require(file["refused"] as? [[String: Any]])
    }
}

@Test func theLinkTheServerJoinsIsReadBackToItsAddressIdAndToken() throws {
    let golden = try Golden()
    #expect(golden.cases.count >= 4)
    for item in golden.cases {
        let name = try #require(item["name"] as? String), link = try #require(item["link"] as? String)
        let (address, id) = (try #require(item["address"] as? String), try #require(item["id"] as? String))
        let token = item["token"] as? String
        let code = try #require(ServerCode(link: link), Comment(rawValue: name))
        #expect(code == ServerCode(url: "ws://" + address, id: id, token: token), Comment(rawValue: name))
        #expect(code.link == link, Comment(rawValue: name))
    }
}

@Test func aCodeWithoutTheTokenHasNoneAndOneWithItKeepsIt() throws {
    let cases = try Golden().cases
    let without = try #require(cases.first { $0["token"] is NSNull })
    let withoutLink = try #require(without["link"] as? String)
    let withoutCode = try #require(ServerCode(link: withoutLink))
    #expect(withoutCode.token == nil)
    let with = try #require(cases.first { $0["token"] is String })
    let withLink = try #require(with["link"] as? String)
    let withCode = try #require(ServerCode(link: withLink))
    #expect(withCode.token == with["token"] as? String)
}

@Test func aLinkThatIsNotAServerCodeIsRefused() throws {
    let refused = try Golden().refused
    #expect(refused.count >= 5)
    for item in refused {
        let (name, link) = (try #require(item["name"] as? String), try #require(item["link"] as? String))
        #expect(ServerCode(link: link) == nil, Comment(rawValue: name))
    }
    #expect(ServerCode(link: "") == nil)
    #expect(ServerCode(link: "carrier://server?url=ws://mac:47770&id=") == nil)
}

@Test func aScannedLinkWithSpacesAroundItIsStillRead() throws {
    #expect(ServerCode(link: " carrier://server?url=ws://mac:47770&id=abc\n") == ServerCode(url: "ws://mac:47770", id: "abc"))
}
