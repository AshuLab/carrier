import CarrierCore
import SwiftUI

extension View {
    /// The question a message that names a host raises, and why that host could not be had (`HostPermissions`). Around each box, with the permissions of its window: the Mac's window root, the iPhone's chat screen. The notice outlives the box that asked.
    @MainActor public func hostPermissionAlerts(_ permissions: HostPermissions) -> some View {
        modifier(HostPermissionAlerts(permissions: permissions)).environment(permissions)
    }
}

private struct HostPermissionAlerts: ViewModifier {
    @Bindable var permissions: HostPermissions

    func body(content: Content) -> some View {
        content
            .onDisappear { permissions.close() }
            .alert(
                permissions.question.map { Copy.chatHostAllowTitle(server: $0.server, host: $0.host) } ?? "",
                isPresented: Binding(get: { permissions.question != nil }, set: { _ in }), presenting: permissions.question
            ) { _ in
                Button(Copy.chatHostAllow()) { permissions.answer(.allow) }
                // Return asked for the message to go: a second one must not give a machine away
                Button(Copy.chatHostSendWithout()) { permissions.answer(.decline) }.keyboardShortcut(.defaultAction)
                Button(Copy.chatHostCancel(), role: .cancel) { permissions.answer(.cancel) }
            } message: { asked in
                Text(Copy.chatHostAllowMessage(server: asked.server, host: asked.host))
            }
            .alert(
                permissions.failure.map { Copy.chatHostFailedTitle(server: $0.server, host: $0.hosts) } ?? "",
                isPresented: Binding(get: { permissions.failure != nil && permissions.question == nil }, set: { if $0 == false { permissions.failure = nil } }), presenting: permissions.failure
            ) { _ in
                Button(Copy.chatHostFailedOk()) { permissions.failure = nil }
            } message: { failure in
                Text(failure.words)
            }
    }
}
