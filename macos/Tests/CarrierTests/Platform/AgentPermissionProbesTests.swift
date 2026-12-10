import CarrierCore
import Foundation
import Testing

@testable import Carrier

@Test func screenRecordingIsWhatThePreflightSays() {
    #expect(AgentPermissionProbes.screenRecording(preflight: { true }) == .allowed)
    #expect(AgentPermissionProbes.screenRecording(preflight: { false }) == .notAllowed)
}

@Test func fullDiskAccessReadsTheFileItIsGiven() throws {
    let folder = (NSTemporaryDirectory() as NSString).appendingPathComponent("carrier-fda-\(UUID().uuidString)")
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let readable = (folder as NSString).appendingPathComponent("TCC.db")
    try Data("x".utf8).write(to: URL(fileURLWithPath: readable))
    #expect(AgentPermissionProbes.fullDiskAccess(files: [readable]) == .allowed)
    #expect(AgentPermissionProbes.fullDiskAccess(files: [(folder as NSString).appendingPathComponent("none.db")]) == .unknown)
    // a file the user may not open is refused, which is what macOS does to a protected one
    let locked = (folder as NSString).appendingPathComponent("locked.db")
    try Data("x".utf8).write(to: URL(fileURLWithPath: locked))
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
    #expect(AgentPermissionProbes.fullDiskAccess(files: [locked]) == (geteuid() == 0 ? .allowed : .notAllowed))
}

@Test func theFirstFileThatAnswersDecidesAndOneThatIsNotThereIsSkipped() throws {
    let folder = (NSTemporaryDirectory() as NSString).appendingPathComponent("carrier-fda-\(UUID().uuidString)")
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let none = (folder as NSString).appendingPathComponent("none")
    #expect(AgentPermissionProbes.fullDiskAccess(files: [none, folder]) == .allowed)
    #expect(AgentPermissionProbes.fullDiskAccess(files: [none]) == .unknown)
    #expect(AgentPermissionProbes.fullDiskAccess(files: []) == .unknown)
}

@Test func theProbeOfFullDiskAccessPointsAtFoldersEveryMacHasBehindIt() {
    let files = AgentPermissionProbes.defaultFullDiskAccessFiles
    #expect(files.first?.hasSuffix("/Library/Safari") == true)
    #expect(files.contains("/Library/Application Support/com.apple.TCC/TCC.db"))
}
