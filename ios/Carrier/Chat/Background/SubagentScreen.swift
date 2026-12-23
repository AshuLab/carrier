import CarrierCore
import CarrierUI
import SwiftUI

/// A subagent's view, pushed over the page that lists it, as the Mac's is (`SubagentView`): what that subagent did, read only, in the order it did it: the brief it was given, its steps as the chat's runs are drawn, what it said and what it returned. The bar says what
/// it is: its title and "Explore · Subagent of <chat>", and its capsule holds how it stands (Running with its timer, Finished · 0:51) and, while it runs and the host can stop it, Stop, which stops that subagent and nothing else. What it launched itself is in the capsule's own segments, one level deep.
/// While it is open the conversation reads as the subagent's (`ConversationModel.show(subagent:)`), so its lists are the subagent's; leaving gives the conversation back.
struct SubagentScreen: View {
    let route: SubagentRoute
    let servers: PhoneServers
    let list: SessionsList
    @State private var flipped: Set<String> = []
    @State private var briefOpen = false
    @Environment(\.openBackground) private var openBackground
    @Environment(\.popScreens) private var popScreens

    private var model: ConversationModel { route.model }
    private var chatTitle: String { list.row(for: model.key)?.title ?? model.hostTitle ?? "" }

    @AppStorage(Preference.chatShowReasoning) private var showsReasoning

    var body: some View {
        Group {
            if let work = model.openSubagent, model.openCall == route.call {
                flow(work)
                    .navigationTitle(work.header.title)
                    .navigationSubtitle(work.header.subtitle(of: chatTitle))
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            BackgroundCapsuleView(
                                capsule: BackgroundCapsule(subagents: model.subagents, processes: model.processesCard, handed: .empty), subagent: work.header,
                                stop: work.header.canStop ? { Task { await model.stopOpenSubagent() } } : nil, stopOff: servers.connections.connection(for: model.key.host)?.downSince != nil,
                                open: { openBackground(BackgroundRoute(model: model, kind: $0, levels: route.levels + 1)) })
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, Tokens.Space.s40)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .connectionCapsule(servers, only: model.key.host)
        .onAppear { model.show(subagent: route.call) }
        // a screen over this one (a page of what it launched) leaves it open; going back to the page that listed it gives the conversation back
        .onDisappear { if model.openCall == route.call { model.show(subagent: nil) } }
    }

    private func flow(_ work: SubagentWork) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s12) {
                if let brief = work.brief { briefCard(brief) }
                ForEach(visibleFlow(work.items, mode: .collapsed, showsReasoning: showsReasoning)) { item in view(of: item) }
                if let result = work.result { resultCard(result) }
            }
            .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s12)
        }
        .themedWindowBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AlertView(icon: .lock, title: Copy.chatSubagentReadOnly(), action: (Copy.chatSubagentBackToChat(), { popScreens(route.levels) }), actionIcon: .chevronLeft)
                .padding(.horizontal, Tokens.Space.s12).padding(.bottom, Tokens.Space.s6)
        }
    }

    @ViewBuilder private func view(of item: FlowItem) -> some View {
        switch item {
        case .message(let id, let text):
            PhoneMarkdownView(text: text, key: "sub-\(id)")
        case .note(_, let text):
            Text(text).scaledFont(13).foregroundStyle(.secondary)
        case .error(_, let text):
            Text(text).scaledFont(14).foregroundStyle(.red)
        case .tools(let id, let group, let live):
            ChatToolGroupView(id: "sub-\(id)", group: group, live: live, flipped: $flipped).environment(\.feedRowId, "sub-\(id)")
        case .skill, .slice:
            EmptyView()
        }
    }

    /// What it was given: "Brief" over the text, three lines until opened.
    private func briefCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack {
                Text(Copy.chatSubagentBrief()).scaledFont(13, weight: .bold).foregroundStyle(.secondary)
                Spacer()
                Button(briefOpen ? Copy.chatSubagentBriefShowLess() : Copy.chatSubagentBriefShowMore()) { briefOpen.toggle() }
                    .scaledFont(13, weight: .medium).buttonStyle(.borderless)
                    .accessibilityLabel(briefOpen ? Copy.chatSubagentBriefCollapseSpoken() : Copy.chatSubagentBriefExpandSpoken())
            }
            Text(text).scaledFont(15).lineLimit(briefOpen ? nil : 3).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color.themeRaised))
    }

    /// What it returned, or "Failed" with why.
    private func resultCard(_ result: SubagentResult) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack {
                Text(Copy.chatSubagentResult()).scaledFont(13, weight: .bold).foregroundStyle(result.failed ? Color.red : .secondary)
                Spacer()
                if result.failed { Text(Copy.chatFailed()).scaledFont(13, weight: .medium).foregroundStyle(.red) }
            }
            if let text = result.text { PhoneMarkdownView(text: text, key: "sub-result") }
        }
        .padding(Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityElement(children: .contain)
    }
}
