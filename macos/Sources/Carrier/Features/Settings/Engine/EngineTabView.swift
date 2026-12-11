import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The app's groups of Settings (docs/specs/engine-in-settings.md), drawn from `engineGroups` on the Server page (`ServerTabView`): Starting and stopping, and Programs.
/// The programs' versions are read once for the groups that show them, and again when a program or a detection changes.
struct EngineTabView: View {
    @ObservedObject var setup: SetupController
    @ObservedObject private var start = StartController.shared
    @AppStorage(Preference.serverStartOnOpen) private var serverStartOnOpen
    @AppStorage(Preference.engineStartOnOpen) private var startOnOpen
    @AppStorage(Preference.stopConfirm) private var confirmStop
    /// What `carrier --version` and `node --version` printed for the programs the page shows; nil while they are being read.
    @State private var versions: ProgramVersions?

    var body: some View {
        // inside the Server page's own container
        engine(notConfigured: engineNotConfiguredNotice(configExists: start.configExists))
    }

    /// Changes when a program the page shows does, and when a detection ends (an upgrade keeps the path), so the versions are read again.
    private var versionsKey: String { "\(setup.carrier ?? "")|\(setup.settings.node)|\(setup.settings.path)|\(setup.detecting)" }

    @ViewBuilder private func engine(notConfigured: String?) -> some View {
        let programs = EnginePrograms(
            carrier: setup.carrier, carrierSource: setup.source, hasEmbedded: setup.embeddedCarrier != nil, carrierVersion: versions?.carrier, setup: setup.settings, nodeVersion: versions?.node,
            carrierRuns: setup.carrierRuns, versionsRead: versions != nil
        )
        ForEach(engineGroups(configured: notConfigured == nil, programs: programs), id: \.title) { group in
            SettingsGroup(id: group.id, title: group.title) {
                ForEach(Array(group.rows.enumerated()), id: \.element.title) { index, row in
                    SettingsTabRow(id: row.id.rawValue, title: row.title, detail: row.detail, first: index == 0, note: row.note, problem: row.problem) {
                        switch row.id {
                        case .serverStartOnOpen: Toggle(row.title, isOn: $serverStartOnOpen).labelsHidden().toggleStyle(.switch)
                        case .startOnOpen: Toggle(row.title, isOn: $startOnOpen).labelsHidden().toggleStyle(.switch).disabled(notConfigured != nil)
                        case .confirmStop: Toggle(row.title, isOn: $confirmStop).labelsHidden().toggleStyle(.switch)
                        case .carrier: CarrierChoice(setup: setup, offersDefault: row.offersDefault)
                        case .node, .path, .orchestratorProfile: EmptyView()
                        case .lookAgain:
                            HStack(spacing: Tokens.Space.s8) {
                                // beside the button, so the button keeps its size and its name while it works
                                if setup.detecting { ProgressView().controlSize(.small).accessibilityLabel(Copy.engineDetecting()) }
                                Button { setup.detect(); Task { await start.refreshConfig() } } label: { Text(Copy.engineDetect()) }
                                    .buttonStyle(SecondaryCapsuleButtonStyle()).disabled(setup.detecting)
                            }
                            .onChange(of: setup.detecting) { _, detecting in
                                if detecting == false { AccessibilityNotification.Announcement(setup.message ?? Copy.engineDetectionFinished()).post() }
                            }
                        }
                    }
                }
            }
            // the versions are read by the group that shows them, and again when a program or a detection changes
            .task(id: group.id == "programs" ? versionsKey : "") {
                guard group.id == "programs" else { return }
                versions = nil
                versions = await ProgramVersions.read(setup)
            }
        }
    }
}
