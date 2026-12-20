import Foundation
import Testing
@testable import CarrierCore

private let answer = """
    \(detectionBegin)
    node=/Users/ana/.nvm/versions/node/v26/bin/node
    path=/Users/ana/.nvm/versions/node/v26/bin:/usr/bin:/bin
    \(detectionEnd)
    """

@Test func anAliasOrAFunctionIsNotATool() {
    // `command -v` prints the word or the definition for those, not a path
    let output = "\(detectionBegin)\nnode=alias node=nvm\npath=/usr/bin\n\(detectionEnd)\n"
    #expect(parseDetection(output) == Detection(node: nil, path: "/usr/bin"))
}

@Test func aCarrierLineIsNotReadAnyMore() {
    let output = "\(detectionBegin)\ncarrier=/opt/x/carrier\nnode=/usr/bin/node\npath=/usr/bin\n\(detectionEnd)\n"
    #expect(parseDetection(output) == Detection(node: "/usr/bin/node", path: "/usr/bin"))
}

@Test func anEmptyOutputIsNoAnswer() {
    #expect(parseDetection("") == nil)
    #expect(parseDetection("\n\n") == nil)
}

@Test func aShellThatHitTheLimitIsNoAnswer() {
    // killed before it printed the end marker, or before it printed anything but the banner
    #expect(parseDetection("\(detectionBegin)\nnode=/usr/bin/node\n") == nil)
    #expect(parseDetection("Loading plugins...\n") == nil)
    #expect(parseDetection("\(detectionEnd)\n\(detectionBegin)\nnode=/usr/bin/node\n") == nil)
}

@Test func markersWithNothingInsideFindNothing() {
    #expect(parseDetection("\(detectionBegin)\n\(detectionEnd)\n") == Detection())
}

@Test func theScriptPrintsTheMarkersAndTheTwoLines() {
    #expect(detectionScript.contains(detectionBegin) && detectionScript.contains(detectionEnd))
    for key in ["node=", "path="] { #expect(detectionScript.contains(key)) }
    #expect(detectionScript.contains("carrier") == false)
}

@Test func noNodeLeavesThePathAsDetectedPlusHomebrew() {
    #expect(enginePath(detected: "/usr/bin:/bin", node: "") == "/usr/bin:/bin:/opt/homebrew/bin")
    #expect(enginePath(detected: "/usr/bin:/bin", node: "node") == "/usr/bin:/bin:/opt/homebrew/bin")
}

@Test func theEngineInsideTheAppComesBeforeHomebrewsAndAfterTheOverride() {
    let inside = "/Applications/Carrier.app/Contents/Resources/engine/carrier"
    #expect(carrierPath(override: "", embedded: inside, isExecutable: { _ in true }) == inside)
    #expect(carrierPath(override: "", embedded: inside, isExecutable: { _ in Issue.record("asked"); return false }) == inside)
    #expect(carrierPath(override: " /work/main.ts ", embedded: inside, isExecutable: { _ in true }) == "/work/main.ts")
    // a dev build has none: Homebrew's, else nothing
    #expect(carrierPath(override: "", embedded: nil, isExecutable: { $0 == homebrewCarrier }) == homebrewCarrier)
    #expect(carrierPath(override: "", embedded: nil, isExecutable: { _ in false }) == nil)
}

@Test func theEngineInsideTheAppIsFoundInItsResourcesFolderOnlyWhenItsExecutableIsThere() {
    let main = "/Applications/Carrier.app/Contents/Resources/engine/carrier"
    #expect(embeddedCarrierPath(resources: "/Applications/Carrier.app/Contents/Resources", fileExists: { $0 == main }) == main)
    #expect(embeddedCarrierPath(resources: "/Applications/Carrier.app/Contents/Resources/", fileExists: { $0 == main }) == main)
    #expect(embeddedCarrierPath(resources: "/Applications/Carrier.app/Contents/Resources", fileExists: { _ in false }) == nil)
    #expect(embeddedCarrierPath(resources: nil, fileExists: { _ in Issue.record("asked"); return true }) == nil)
    #expect(embeddedCarrierPath(resources: "", fileExists: { _ in Issue.record("asked"); return true }) == nil)
    // the Node folder of an older app is not the engine
    #expect(embeddedCarrierPath(resources: "/Applications/Carrier.app/Contents/Resources", fileExists: { $0.hasSuffix("main.js") }) == nil)
}

@Test func aScriptThePersonChoseRunsUnderNode() {
    #expect(carrierNeedsNode("/work/main.ts") && carrierNeedsNode("/work/main.js"))
}

@Test func theExecutableEngineInsideTheAppRunsWithNoNode() {
    let resources = "/Applications/Carrier.app/Contents/Resources"
    let executable = resources + "/engine/carrier"
    #expect(embeddedCarrierPath(resources: resources, fileExists: { _ in true }) == executable)
    #expect(carrierNeedsNode(executable) == false && carrierIsEmbeddedExecutable(executable))
    #expect(startMissing(SetupSettings(node: "", path: "/usr/bin"), carrier: executable).isEmpty)
    let command = startCommand(settings: SetupSettings(node: "/n/bin/node", path: "/usr/bin"), carrier: executable, environment: [:], home: "/Users/x")
    #expect(command?.program == executable)
    #expect(command?.node == nil) // the launcher has no node to check the version of
    let host = startSessionsHostCommand(settings: SetupSettings(node: "/n/bin/node", path: "/usr/bin"), carrier: executable, environment: [:], home: "/Users/x")
    #expect(host?.arguments == ["sessions-host"] && host?.node == nil)
}

@Test func whichCarrierIsInUseIsTheOwnTheEmbeddedOrHomebrews() {
    #expect(carrierSource(carrier: "/e/main.js", override: "", embedded: "/e/main.js") == .embedded)
    #expect(carrierSource(carrier: homebrewCarrier, override: "", embedded: nil) == .homebrew)
    #expect(carrierSource(carrier: homebrewCarrier, override: "", embedded: "/e/main.js") == .homebrew)
    #expect(carrierSource(carrier: "/e/main.js", override: "/e/main.js", embedded: "/e/main.js") == .own)
    #expect(carrierSource(carrier: "/x/carrier", override: " /x/carrier ", embedded: nil) == .own)
    #expect(carrierSource(carrier: nil, override: "", embedded: nil) == nil)
}

@Test func emptyShellValuesAreListedAsMissing() {
    #expect(SetupSettings().missing == ["node", "PATH"])
    #expect(SetupSettings(node: "/bin/node", path: "/bin").missing.isEmpty)
}

private func freshDefaults() -> (UserDefaults, String) {
    let name = "carrier-setup-test-\(UUID().uuidString.prefix(8))"
    return (UserDefaults(suiteName: name)!, name)
}

