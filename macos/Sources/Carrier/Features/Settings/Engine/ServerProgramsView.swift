import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Server › Programs sub-page: `carrier` (with `Use another…`), `node` while that `carrier` is a script that runs under it, Onboarding-style rows for `git` and `GitHub CLI`,
/// `Check again`, and `PATH` under Environment.
struct ServerProgramsView: View {
    @ObservedObject var setup: SetupController
    let tools: OnboardingTools
    @Binding var versions: ProgramVersions?
    @ObservedObject private var start = StartController.shared
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        let programs = EnginePrograms(
            carrier: setup.carrier, carrierSource: setup.source, hasEmbedded: setup.embeddedCarrier != nil, carrierVersion: versions?.carrier,
            setup: setup.settings, nodeVersion: versions?.node, carrierRuns: setup.carrierRuns, versionsRead: versions != nil
        )
        let carrierRow = carrierProgramRow(programs)
        let nodeRow = nodeProgramRow(programs)
        let pathRow = pathEnvironmentRow(setup.settings)

        SettingsGroup(id: "programs", title: Copy.engineGroupPrograms()) {
            SettingsTabRow(
                id: carrierRow.id.rawValue, title: carrierRow.title, detail: carrierRow.detail, first: true, note: carrierRow.note, problem: carrierRow.problem,
                leading: AnyView(OnboardingTile { Image(nsImage: BrandLogo.mark).renderingMode(.template).resizable().scaledToFit().frame(width: 18).foregroundStyle(theme.accent) })
            ) {
                HStack(spacing: Tokens.Space.s8) {
                    Badge(carrierReady(carrierRow) ? Copy.onboardingToolState(which: .ready) : Copy.onboardingToolState(which: .missing),
                        tone: carrierReady(carrierRow) ? .success : .warning
                    )
                    .lineLimit(1).fixedSize()
                    CarrierChoice(setup: setup, offersDefault: carrierRow.offersDefault)
                }
            }
            if setup.carrier.map(carrierNeedsNode) == true {
                SettingsTabRow(
                    id: nodeRow.id.rawValue, title: nodeRow.title, detail: nodeRow.detail, first: false, note: nodeRow.note, problem: nodeRow.problem,
                    leading: AnyView(OnboardingTile(filled: false) { FileIconView(path: "package.json", size: 26) })
                ) {
                    if setup.settings.node.isEmpty {
                        Badge(Copy.onboardingToolState(which: .missing), tone: .warning).lineLimit(1).fixedSize()
                    } else if nodeRow.problem != nil {
                        Badge(Copy.serverProgramsNeedsAttention(), tone: .warning).lineLimit(1).fixedSize()
                    } else {
                        Badge(Copy.onboardingToolState(which: .ready), tone: .success).lineLimit(1).fixedSize()
                    }
                }
            }
            ForEach(tools.programs) { row in
                OnboardingToolRowView(id: row.id.rawValue, row: row, first: false)
            }
        }
        .below {
            CheckAgainButton(checking: setup.detecting || tools.isChecking) {
                setup.detect()
                tools.refresh()
                Task { await start.refreshConfig() }
            }
            .onChange(of: setup.detecting) { _, detecting in
                if detecting == false { AccessibilityNotification.Announcement(setup.message ?? Copy.engineDetectionFinished()).post() }
            }
        }
        .buttonStyle(CarrierButtonStyle())

        SettingsGroup(id: "environment", title: Copy.engineGroupEnvironment()) {
            SettingsTabRow(
                id: pathRow.id.rawValue, title: pathRow.title, detail: pathRow.detail, first: true, note: pathRow.note,
                leading: AnyView(OnboardingTile { Glyph(.terminal, size: 15) })
            ) { EmptyView() }
        }
    }

    private func carrierReady(_ row: EngineRow) -> Bool {
        setup.carrier != nil && setup.carrierRuns && row.problem == nil
    }
}
