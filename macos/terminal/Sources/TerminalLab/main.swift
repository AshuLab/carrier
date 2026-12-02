import AppKit
import CarrierTerminal
import SwiftUI

/// The project folder: everything the lab writes stays in `<project>/.run`.
let projectRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let runDirectory = projectRoot.appendingPathComponent(".run", isDirectory: true)
let integrationDirectory = runDirectory.appendingPathComponent("shell", isDirectory: true)

if CommandLine.arguments.contains("--selftest") {
    // Top-level code runs on the main thread; the session lives there.
    exit(MainActor.assumeIsolated { SelfTest.run() } ? 0 : 1)
} else {
    LabApp.main()
}
