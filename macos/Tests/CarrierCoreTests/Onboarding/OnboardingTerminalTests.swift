import Foundation
import Testing

@testable import CarrierCore

@Suite struct OnboardingTerminalTests {
    private final class RecordingOpener: TerminalOpener {
        var texts: [String] = []
        var modes: [Int] = []

        func open(_ script: URL) throws {
            texts.append((try? String(contentsOf: script, encoding: .utf8)) ?? "")
            modes.append((try? FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? Int) ?? 0)
        }
    }

    private func scratch() throws -> String {
        let made = (NSTemporaryDirectory() as NSString).appendingPathComponent("carrier-onboarding-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: made, withIntermediateDirectories: true)
        return realpath(made, nil).map { String(cString: $0) }!
    }

    @Test func aRowWithACommandOpensOneExecutableFileInTerminal() throws {
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let opener = RecordingOpener()
        let url = try onboardingInTerminal(.codex, .notSignedIn, opener: opener, directory: folder)
        #expect(url?.pathExtension == "command")
        #expect(opener.modes == [0o700])
        #expect(opener.texts.first?.hasSuffix("\ncodex login\n") == true)
    }

    @Test func aRowWithNoCommandWritesAndOpensNothing() throws {
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let opener = RecordingOpener()
        #expect(try onboardingInTerminal(.git, .ready(OnboardingToolDetail()), opener: opener, directory: folder) == nil)
        #expect(opener.texts.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder).isEmpty)
    }
}
