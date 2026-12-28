import CarrierCore
import CarrierUI
import SwiftUI

/// The agent new sessions start with, of the ones on this Mac. One that is not signed in has the command that does it; the ones that are not here are behind a row, each with how its maker says it is installed.
/// Nothing here stops the flow: without an agent the button says so.
struct OnboardingAgentsStep: View {
    let tools: OnboardingTools
    let choices: OnboardingChoices
    let back: () -> Void
    let next: () -> Void
    @State private var showsAll = false
    @State private var filter = ""

    /// How many of the ones that are not here show when there is nothing else to see.
    private static let firstOthers = 5
    /// How many ready ones show whole; a longer list scrolls inside its card, so the way on stays in sight.
    private static let fits = 6
    private var agents: OnboardingAgents { tools.agents }
    private var chosen: String? { choices.shown(in: agents) }

    private var others: [ProviderTool] {
        guard showsAll else { return agents.situation == .install ? Array(agents.others.prefix(Self.firstOthers)) : [] }
        return filter.isEmpty ? agents.others : agents.others.filter { $0.title.localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            OnboardingIcon(size: 56).onboardingRise(0)
            OnboardingHeading(title: agents.title(), lead: agents.lead()).padding(.top, Tokens.Space.s16).onboardingRise(1)
            groups.padding(.top, Tokens.Space.s16).onboardingRise(2)
            OnboardingNav(title: chosen == nil ? Copy.onboardingAgentsSkip() : Copy.onboardingContinue(), blocked: choices.isSaving, back: back, next: go)
                .padding(.top, Tokens.Space.s22).onboardingRise(3)
        }
        .buttonStyle(CarrierButtonStyle())
        .task { await choices.load() }
    }

    private var groups: some View {
        VStack(spacing: Tokens.Space.s14) {
            if agents.ready.isEmpty == false {
                SettingsGroup(title: Copy.onboardingAgentsReady()) {
                    if agents.ready.count > Self.fits { ScrollView { readyRows }.frame(height: 300) } else { readyRows }
                }
                .problem(choices.problem)
            }
            if agents.signedOut.isEmpty == false {
                SettingsGroup(title: Copy.onboardingAgentsSignIn()) {
                    ForEach(Array(agents.signedOut.enumerated()), id: \.element.id) { index, tool in OnboardingSignInRow(tool: tool, first: index == 0) }
                }
            }
            if agents.servers.isEmpty == false {
                SettingsGroup(title: Copy.onboardingLocalGroup()) {
                    ForEach(Array(agents.servers.enumerated()), id: \.element.id) { index, server in
                        OnboardingAgentLine(title: server.title, detail: onboardingLocalDetail(), first: index == 0) {
                            Glyph(server.id == "ollama" ? .server : .desktop, size: 15)
                        } trailing: {
                            Text(server.status()).scaledFont(11.5).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let git = tools.programs.first(where: { $0.id == .git && $0.status == .missing }) {
                SettingsGroup(title: Copy.onboardingGitGroup()) { OnboardingToolRowView(row: git, first: true) }
            }
            if agents.others.isEmpty == false { othersGroup }
            HStack { Spacer(); CheckAgainButton(checking: tools.isChecking, failed: agents.situation == .noAnswer) { tools.refresh() } }
        }
    }

    private var readyRows: some View {
        VStack(spacing: Tokens.Space.none) {
            ForEach(Array(agents.ready.enumerated()), id: \.element.id) { index, tool in
                OnboardingAgentChoice(tool: tool, selected: tool.id == chosen, first: index == 0) { choices.agent = tool.id }
            }
        }
    }

    private var othersGroup: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if showsAll { GlassSearchField(text: $filter, prompt: Copy.onboardingAgentsFind()) }
            if others.isEmpty == false {
                SettingsGroup(title: Copy.onboardingAgentsOthers(), footer: Copy.providersInstallFooter()) {
                    if showsAll {
                        ScrollView { otherRows }.frame(height: 260).scrollBounceBehavior(.basedOnSize)
                    } else {
                        otherRows
                    }
                }
            } else if showsAll {
                Text(Copy.providersNothingMatches(filter: filter)).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
            Button(showsAll ? Copy.pieceFoldShowLess() : Copy.onboardingAgentsMore(count: agents.others.count - others.count)) {
                showsAll.toggle()
                filter = ""
            }
            .buttonStyle(CarrierButtonStyle(.ghost))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var otherRows: some View {
        LazyVStack(spacing: Tokens.Space.none) {
            ForEach(Array(others.enumerated()), id: \.element.id) { index, tool in OnboardingInstallRow(tool: tool, first: index == 0) }
        }
    }

    private func go() {
        Task { if await choices.saveAgent(from: agents) { next() } }
    }
}
