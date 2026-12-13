import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import UniformTypeIdentifiers

/// Full-size center detail view when an individual standalone terminal instance (and its group of tabs) is selected from Terminal.
struct TerminalDetailView: View {
    let store: CarrierTerminalStore
    let terminalId: UUID
    let newTerminal: () -> Void

    private var owner: TerminalOwner { .terminal(terminalId) }
    private var tabs: [TerminalTab] { store.tabs(for: owner) }
    private var activeTab: TerminalTab? { store.activeTab(for: owner) ?? tabs.first }

    var body: some View {
        Group {
            if let tab = activeTab {
                // the terminal's card and the tab bar are a plain column under the window's header, on the window's surface (the page is not a card); the terminal is sized by the column, not by the page's scroll
                GeometryReader { proxy in
                    let tabBarTotalHeight = TerminalTabBarView<EmptyView>.height + LayoutMetrics.gap
                    VStack(spacing: LayoutMetrics.gap) {
                        TerminalSplitLayoutView(
                            store: store,
                            tab: tab,
                            autoFocus: true,
                            onSelectTab: { store.selectTab($0, for: owner) }
                        )
                        .id(tab.id)
                        .frame(
                            width: proxy.size.width,
                            height: max(0, proxy.size.height - tabBarTotalHeight)
                        )

                        TerminalTabBarView(
                            store: store,
                            tabs: tabs,
                            activeTabId: tab.id,
                            addTabLabel: Copy.terminalAddTabIn(folder: abbreviatedTerminalPath(tab.workingDirectory)),
                            onSelectTab: { store.selectTab($0, for: owner) },
                            onAddTab: {
                                _ = store.openTab(for: owner, workingDirectory: tab.workingDirectory)
                            },
                            onCloseTab: { id in
                                Task { _ = await store.closeTab(id: id) }
                            },
                            onCloseOtherTabs: { keepingId in
                                Task { _ = await store.closeOtherTabs(except: keepingId, for: owner) }
                            }
                        )
                    }
                }
                // the header rests on the window here and the terminal's card is below it: the header's own 8 pt more, so the buttons have as much room under them (to the card) as over them (to the window's top)
                .padding(.top, HeaderMetrics.edge)
                .windowHeaderTrailing {
                    Button(action: newTerminal) { buttonWords(Copy.terminalNewButton(), icon: .plus, size: 11) }.buttonStyle(.carrier(.glass, size: .regular))
                        .help(Copy.terminalNewHelp())
                }
            } else {
                EmptyStateView(
                    state: .noTerminals,
                    action: (Copy.terminalNewButton(), newTerminal),
                    actionIcon: .plus,
                    actionStyle: .glass
                )
            }
        }
    }
}
