import CarrierCore
import CarrierUI
import SwiftUI

/// The sessions, the most recent first, and the message box under them: a tap chooses who gets it, and Send sends it from here.
struct ShareSheet: View {
    @Bindable var model: ShareModel
    /// Whether it was sent.
    let close: (Bool) -> Void
    let remove: (AttachedFile) -> Void
    @State private var selection: TextSelection?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.shown) { target in
                        Button { model.chosen = target.id } label: { ShareRow(target: target, host: model.hosts.count > 1, chosen: model.chosen == target.id) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.chosen == target.id ? .isSelected : [])
                    }
                } footer: {
                    if model.silent.isEmpty == false { Text(model.silent.map { Copy.phoneNoticeHostOffline(name: $0) }.joined(separator: "\n")).scaledFont(12).foregroundStyle(.secondary) }
                }
                .listSectionSeparator(.hidden)
            }
            .listStyle(.plain)
            .overlay { empty }
            .searchable(text: $model.search, placement: .navigationBarDrawer(displayMode: .always), prompt: Copy.sessionsSearch())
            .navigationTitle(Copy.phoneShareTitle())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(Copy.serversCancel()) { close(false) } } }
            .safeAreaInset(edge: .bottom) { if model.hosts.isEmpty == false { message } }
        }
        .disabled(model.sending)
        .interactiveDismissDisabled(model.sending)
    }

    @ViewBuilder private var empty: some View {
        if model.hosts.isEmpty {
            ContentUnavailableView(Copy.phoneShareNoHostTitle(), systemImage: "desktopcomputer", description: Text(Copy.phoneShareNoHostLine()))
        } else if model.shown.isEmpty {
            if model.reading {
                ProgressView()
            } else if model.search.isEmpty, model.silent.isEmpty == false {
                ContentUnavailableView(Copy.phoneNoServerAnswersTitle(count: model.silent.count), systemImage: "wifi.slash", description: Text(Copy.phoneNoServerAnswersLine()))
            } else {
                ContentUnavailableView(Copy.emptyNoResultsTitle(), systemImage: "magnifyingglass")
            }
        }
    }

    private var message: some View {
        VStack(spacing: Tokens.Space.s8) {
            if let problem = model.problem {
                Text(problem).scaledFont(13).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Tokens.Space.s20)
            }
            PhoneMessageBox(
                text: $model.text, selection: $selection, placeholder: Copy.phoneMessagePlaceholder(), canSend: model.canSend, sending: model.sending,
                tray: model.files.isEmpty ? nil : ShareTray(files: model.files) { remove($0) },
                send: { Task { if await model.send() { close(true) } } }, stop: {}, plus: { EmptyView() }, agent: { _ in EmptyView() })
        }
    }
}

private struct ShareTray: View {
    let files: [AttachedFile]
    let remove: (AttachedFile) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Space.s4) { ForEach(files) { file in AttachmentThumbnail(file: file, remove: { remove(file) }, retry: {}) } }
                .padding(.horizontal, Tokens.Space.s6)
        }
        .scrollClipDisabled()
    }
}

private struct ShareRow: View {
    let target: ShareModel.Target
    let host: Bool
    let chosen: Bool

    var body: some View {
        HStack(spacing: Tokens.Space.s12) {
            ProjectIcon(initials: projectInitials(target.project), color: color, side: 38, solid: true).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(target.title).scaledFont(15, weight: .medium).lineLimit(1)
                Text(host ? "\(target.project) · \(target.host.name)" : target.project).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: Tokens.Space.s4)
            if chosen { Glyph(.check, size: 18).foregroundStyle(.tint) } else { Text(target.age).scaledFont(12).monospacedDigit().foregroundStyle(.tertiary) }
        }
        .padding(.vertical, Tokens.Space.s2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var color: Color { ProjectIcon.palette[projectColorIndex(projectColorKey(target.folder), count: ProjectIcon.palette.count)] }
}
