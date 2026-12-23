import CarrierCore
import CarrierUI
import SwiftUI

extension View {
    /// The screens a session opens over a tab's stack: the chat, a step's whole output, the background work and a subagent. For the root of the stack.
    func chatDestinations(servers: PhoneServers, list: SessionsList) -> some View {
        navigationDestination(for: SessionKey.self) { ChatScreen(key: $0, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: NewChatRoute.self) { ChatScreen(new: $0.chat, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: NewBranchRoute.self) { route in
                if let draft = route.chat.draft { BranchView(model: draft).toolbarVisibility(.hidden, for: .tabBar) }
            }
            .navigationDestination(for: StepRoute.self) { StepDetailScreen(route: $0).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: BackgroundRoute.self) { BackgroundPageScreen(route: $0, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
            .navigationDestination(for: SubagentRoute.self) { SubagentScreen(route: $0, servers: servers, list: list).toolbarVisibility(.hidden, for: .tabBar) }
    }

    /// How those screens are pushed on `path`, for the stack itself: the feed's cells cannot reach a `NavigationLink`, so the stack hands the way down.
    func opensChats(_ path: Binding<NavigationPath>) -> some View {
        environment(\.openSession, { path.wrappedValue.append($0) })
            .environment(\.openNewBranch, { path.wrappedValue.append($0) })
            .environment(\.openStep, { path.wrappedValue.append($0) })
            .environment(\.openBackground, { path.wrappedValue.append($0) })
            .environment(\.openSubagent, { path.wrappedValue.append($0) })
            .environment(\.popScreens, { path.wrappedValue.removeLast(min($0, path.wrappedValue.count)) })
    }
}

extension EnvironmentValues {
    /// Pushes the branch screen of a new session's draft.
    @Entry var openNewBranch: (NewBranchRoute) -> Void = { _ in }
}
