import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Step 5: how the pieces fit together, in a line of boxes and two rows, and the way in. Where Node.js, git or every agent is missing it says so in the title and the line, and Start still works.
struct OnboardingDoneStep: View {
    let tools: OnboardingTools
    let start: () -> Void

    private var missing: [OnboardingMissing] {
        onboardingMissing(
            nodeReady: embeddedRunsWithoutNode || tools.rows.first { $0.id == .node }?.isReady == true, gitReady: tools.rows.first { $0.id == .git }?.isReady == true, agentReady: tools.rows.contains { $0.id.isAgent && $0.isReady }
        )
    }

    /// The executable inside the app (`CARRIER_ENGINE_AOT=1`) runs with no Node, so Node is not missing for it.
    private var embeddedRunsWithoutNode: Bool {
        embeddedCarrierPath(resources: Bundle.main.resourceURL?.path, fileExists: FileManager.default.fileExists(atPath:)).map(carrierIsEmbeddedExecutable) == true
    }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56, badge: true).onboardingRise(0)
            OnboardingHeading(title: onboardingDoneTitle(missing: missing), lead: onboardingDoneLead(missing: missing))
                .padding(.top, Tokens.Space.s20).onboardingRise(1)
            SettingsGroup(title: "") {
                OnboardingDiagram().padding(.vertical, Tokens.Space.s14)
                SettingsTabRow(title: Copy.onboardingOutlivesTitle(), detail: Copy.onboardingOutlivesDetail()) { EmptyView() }
                SettingsTabRow(title: Copy.onboardingMoreServersTitle(), detail: Copy.onboardingMoreServersDetail(page: Copy.settingsPageServers())) { EmptyView() }
            }
            .padding(.top, Tokens.Space.s14).onboardingRise(2)
            OnboardingMainButton(title: Copy.onboardingStart(), icon: .arrowRight, action: start).padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
    }
}

/// The app, the servers it talks to and the agents on each: Carrier app, then Server on this Mac and, dashed because it is optional, Server on another machine, then Agents.
private struct OnboardingDiagram: View {
    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            node(Copy.onboardingDiagramAppTitle(), Copy.onboardingDiagramAppDetail(), icon: true).fixedSize(horizontal: true, vertical: false)
            arrow
            VStack(spacing: Tokens.Space.s6) {
                node(Copy.onboardingDiagramServerTitle(), Copy.onboardingDiagramServerDetail())
                node(Copy.onboardingDiagramRemoteTitle(), Copy.onboardingDiagramRemoteDetail(), dashed: true)
            }
            .frame(maxWidth: .infinity)
            arrow
            node(Copy.onboardingDiagramAgentsTitle(), Copy.onboardingDiagramAgentsDetail()).fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    private var arrow: some View { Glyph(.arrowRight, size: 12).foregroundStyle(.tertiary).accessibilityHidden(true) }

    private func node(_ title: String, _ detail: String, icon: Bool = false, dashed: Bool = false) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            if icon { OnboardingIcon(size: 30) }
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(title).scaledFont(12.5, weight: .semibold)
                Text(detail).scaledFont(11.5).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s10)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.primary.opacity(dashed ? 0 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.control).strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: dashed ? [4, 3] : [])))
        .accessibilityElement(children: .combine)
    }
}
