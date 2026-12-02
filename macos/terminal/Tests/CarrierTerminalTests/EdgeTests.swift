import AppKit
@testable import CarrierTerminal
import Foundation
import Testing

/// The smaller pieces the review asked to pin down.
struct EdgeTests {
    @Test func aBarePathFromOsc9IsKeptAsIs() throws {
        #expect(TerminalEngine.path(fromPwd: "/Users/ana/x", localHost: "mac") == "/Users/ana/x")
        #expect(TerminalEngine.path(fromPwd: "file://mac/a%20b", localHost: "mac") == "/a b")
        #expect(TerminalEngine.path(fromPwd: "file://MAC/a", localHost: "mac") == "/a", "host names ignore case")
        #expect(TerminalEngine.path(fromPwd: "file:///a", localHost: "mac") == "/a")
        #expect(TerminalEngine.path(fromPwd: "file://server/a", localHost: "mac") == nil, "another machine's folder is not one here")
        #expect(TerminalEngine.path(fromPwd: "", localHost: "mac") == nil)
    }

    @Test func theIntegrationHandsTheUsersZdotdirBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let own = try ShellIntegration.install(in: folder, environment: ["ZDOTDIR": "/Users/ana/.config/zsh"])
        #expect(own["ZDOTDIR"] == folder.appendingPathComponent("zsh").path)
        #expect(own["CARRIER_TERM_USER_ZDOTDIR"] == "/Users/ana/.config/zsh")
        let none = try ShellIntegration.install(in: folder, environment: [:])
        #expect(none["CARRIER_TERM_USER_ZDOTDIR"] == nil)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("zsh/.zshenv").path))
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("zsh/carrier.zsh").path))
    }

    @Test func theLeftOrRightOptionKeySendsAlt() throws {
        func optionB(right: Bool) -> NSEvent {
            // Option is the device-independent flag; the right key adds the device bit NX_DEVICERALTKEYMASK.
            let flags = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | (right ? 0x40 : 0x20))
            return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                    context: nil, characters: "∫", charactersIgnoringModifiers: "b", isARepeat: false, keyCode: 11)!
        }
        let vt = try TerminalEngine(cols: 20, rows: 5)
        var configuration = TerminalConfiguration()
        configuration.behavior.optionAsAlt = .left
        vt.apply(configuration)
        #expect(vt.encode(KeyMapping.input(for: optionB(right: false), optionAsAlt: .left)) == Array("\u{1b}b".utf8))
        // The right Option still composes.
        #expect(vt.encode(KeyMapping.input(for: optionB(right: true), optionAsAlt: .left)) == Array("∫".utf8))
    }
}
