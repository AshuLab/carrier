import CarrierCore
import CarrierUI
import SwiftUI

extension View {
    /// The screens a session opens over a tab's stack: the chat, a step's whole output, the background work and a subagent. For the root of the stack.
    /// Each chat has its own identity: a session chosen in the sidebar takes the place of the one open, at the same depth, and must not take its state.
    /// `besideList` is for a chat that is the first screen beside the sidebar: it has no list under it to go back to.
    func chatDestinations(servers: PhoneServers, list: SessionsList, besideList: Bool = false) -> some View {
        navigationDestination(for: SessionKey.self) { ChatScreen(key: $0, servers: servers, list: list).id($0).toolbarVisibility(.hidden, for: .tabBar).navigationBarBackButtonHidden(besideList).saysWaitingBeside() }
            .navigationDestination(for: NewChatRoute.self) { ChatScreen(new: $0, servers: servers, list: list).id($0).toolbarVisibility(.hidden, for: .tabBar).navigationBarBackButtonHidden(besideList).saysWaitingBeside() }
            .navigationDestination(for: StepRoute.self) { StepDetailScreen(route: $0).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: BackgroundRoute.self) { BackgroundPageScreen(route: $0, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: SubagentRoute.self) { SubagentScreen(route: $0, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
    }

    /// How those screens are pushed on `path`, for the stack itself: the feed's cells cannot reach a `NavigationLink`, so the stack hands the way down.
    func opensChats(_ path: Binding<NavigationPath>) -> some View {
        environment(\.openSession, { path.wrappedValue.append($0) })
            .environment(\.openStep, { path.wrappedValue.append($0) })
            .environment(\.openBackground, { path.wrappedValue.append($0) })
            .environment(\.openSubagent, { path.wrappedValue.append($0) })
            .environment(\.popScreens, { path.wrappedValue.removeLast(min($0, path.wrappedValue.count)) })
            .modifier(DrawsDiagrams())
    }
}
