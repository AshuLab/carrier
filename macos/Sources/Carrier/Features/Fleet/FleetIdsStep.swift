import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Step 2, Bots only: the identity each role signs as. The list says what the host offers and which roles use each; with no bot found, a card says how to make one (or to go on as Me), and
/// with one it is a link under the roles. The Lead reviewer's switch is here, where its identity is chosen.
struct FleetIdsStep: View {
    let facts: FleetFacts
    @Binding var draft: FleetDraft
    let nav: FleetNav
    let looking: Bool
    let checkAgain: () -> Void
    /// The card of how to make a bot, shown by "Create a bot" even when there are bots.
    @State private var helper = false
    /// "Continue with Me for now": no bot is wanted yet, so the roles are chosen from the person's own login.
    @State private var escaped = false

    private var showsHelper: Bool { (facts.bots.isEmpty && escaped == false) || helper }

    var body: some View {
        FleetStepFrame(icon: .users, title: Copy.fleetSetupIdsTitle(), lead: Copy.fleetSetupIdsLead(), tip: Copy.fleetTipIds(), nav: nav) {
            VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                available
                if showsHelper { FleetBotsCard(facts: facts, looking: looking, checkAgain: checkAgain, escape: escape) } else { roles }
            }
        }
        // a bot that came (the person made one and came back) closes the card
        .onChange(of: facts.bots) { _, bots in if bots.isEmpty == false { helper = false; escaped = false } }
    }

    private func escape() {
        escaped = true
        helper = false
        (draft.idAuthor, draft.idReviewer, draft.idLead) = (.gh, .gh, .gh)
    }

    private var available: some View {
        SettingsGroup(title: Copy.fleetSetupIdsAvailable(), accessory: { InfoTip(text: Copy.fleetTipFound()) }) {
            SettingsTabRow(
                title: facts.option(.gh), detail: facts.login == nil ? Copy.fleetSetupIdsNotFound() : Copy.rolesIdentityGh(), first: true,
                leading: AnyView(OnboardingTile { Glyph(.user, size: 14) })
            ) { Text(draft.roles(of: .gh)).foregroundStyle(.secondary) }
            ForEach(facts.forge.agents, id: \.name) { bot in
                SettingsTabRow(
                    title: bot.name, detail: bot.appId.map { Copy.identitiesAppId(id: $0) } ?? "", leading: AnyView(OnboardingTile { Glyph(.cpu, size: 14) })
                ) { Text(draft.roles(of: .bot(bot.name))).foregroundStyle(.secondary) }
            }
        }
    }

    private var roles: some View {
        let options = facts.identities.map { (value: $0, title: facts.option($0)) }
        return VStack(alignment: .leading, spacing: Tokens.Space.none) {
            SettingsGroup(title: "") {
                row(Copy.fleetSetupRoleAuthor(), Copy.fleetSetupRoleAuthorDetail(), $draft.idAuthor, options, first: true)
                row(Copy.fleetSetupRoleReviewer(), Copy.fleetSetupRoleReviewerDetail(), $draft.idReviewer, options)
                FleetLeadSwitch(lead: $draft.lead)
                if draft.lead { row(Copy.fleetSetupLeadTitle(), Copy.fleetSetupLeadDetail(), $draft.idLead, options) }
            }
            if draft.sameIdentity {
                FleetCaption(
                    text: Copy.rolesSharedSame(profile: facts.name(of: draft.idAuthor)), tip: Copy.fleetTipSame(),
                    link: facts.bots.count < 2 ? (Copy.fleetSetupCreateBotLink(), { helper = true }) : nil)
            } else if facts.bots.count < 2 {
                FleetCaption(text: "", link: (Copy.fleetSetupCreateAnotherBotLink(), { helper = true }))
            }
            if draft.leadSignsAsAuthor { FleetCaption(text: Copy.fleetSetupLeadAsAuthor(), tip: Copy.fleetTipLeadid()) }
        }
    }

    private func row(_ title: String, _ detail: String, _ identity: Binding<FleetIdentity>, _ options: [(value: FleetIdentity, title: String)], first: Bool = false) -> some View {
        SettingsTabRow(title: title, detail: detail, first: first) { ChoicePopUp(label: title, options: options, selection: identity) }
    }
}

/// "Create your bots": the four things to do in order (Agent Forge installed, a bot made in Terminal, installed on the owner of the repositories, the list read again), with what Fleet can check of each.
struct FleetBotsCard: View {
    let facts: FleetFacts
    let looking: Bool
    let checkAgain: () -> Void
    let escape: () -> Void
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            SettingsGroup(title: Copy.fleetSetupBotsCardTitle(), accessory: { InfoTip(text: Copy.fleetTipCreatebots()) }) {
                step(1, Copy.fleetSetupBotsCardAgentForge(), note: facts.forge.installed ? nil : "pnpm add -g @ashulab/agent-forge", first: true) {
                    StatusChip(text: facts.forge.installed ? Copy.fleetSetupBotsCardInstalled() : Copy.fleetSetupBotsCardNotInstalled(), tint: facts.forge.installed ? .green : .secondary)
                }
                step(2, Copy.fleetSetupBotsCardCreate()) {
                    Text(Copy.fleetSetupBotsCardFound(count: facts.bots.count)).scaledFont(12).foregroundStyle(.secondary)
                    Button(action: createBot) { Text(Copy.fleetSetupBotsCardCreateButton()) }.disabled(facts.forge.installed == false)
                }
                step(3, Copy.fleetSetupBotsCardInstall(), tip: Copy.fleetTipOwner()) {
                    Button { NSWorkspace.shared.open(githubAppGuideURL) } label: { Label(Copy.fleetSetupBotsCardGuide(), icon: .externalLink).labelStyle(.titleAndIcon) }
                }
                step(4, Copy.fleetSetupBotsCardRefresh()) { CheckAgainButton(checking: looking, action: checkAgain) }
            }
            FleetCaption(text: failure ?? Copy.fleetSetupBotsCardHint(), tip: failure == nil ? Copy.fleetTipWhysep() : nil, link: (Copy.fleetSetupBotsCardEscape(), escape))
        }
    }

    private func step<Control: View>(_ number: Int, _ title: String, note: String? = nil, tip: String? = nil, first: Bool = false, @ViewBuilder control: () -> Control) -> some View {
        SettingsTabRow(
            title: title, detail: "", first: first, note: note, leading: AnyView(OnboardingTile { Text("\(number)").scaledFont(12, weight: .semibold).foregroundStyle(.secondary) }),
            titleAccessory: tip.map { AnyView(InfoTip(text: $0)) }
        ) { HStack(spacing: Tokens.Space.s8) { control() } }
    }

    private func createBot() {
        do {
            _ = try createBotInTerminal(opener: fleetTerminalOpener())
            failure = nil
        } catch {
            NSLog("Carrier: create a bot in Terminal failed: %@", String(describing: error))
            failure = Copy.rolesCouldNotOpenTerminal()
        }
    }
}
