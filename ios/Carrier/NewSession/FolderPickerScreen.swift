import CarrierCore
import CarrierUI
import SwiftUI

/// Open folder, one folder of a server at a time (`FolderBrowserModel`, the Mac sheet's browser): the path at the top, the folders of this one (a tap goes into it; a repository or a
/// project has Use at once), and floating at the foot the button that takes the folder shown.
struct FolderPickerScreen: View {
    let browser: FolderBrowserModel
    /// The folder shown; nil while the first one is being worked out.
    let path: String?
    let serverName: String
    let enter: (String) -> Void
    /// A step of the path, or a shortcut: a folder that is not one of this one's.
    let go: (String) -> Void
    let use: (String) -> Void

    var body: some View {
        let level = path.map(browser.level) ?? .reading
        ThemedList {
            if let path { Section { crumbs(path) }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
            switch level {
            case .reading:
                Section { ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(Copy.projectsHostReading()) }
            case .failed(let words):
                Section {
                    AlertView(.error, line: words, action: (Copy.projectsBrowseTryAgain(), { Task { if let path { await browser.open(path) } } })).plain()
                }
            case .folders(let entries, let cut):
                if entries.isEmpty, let path, let line = browser.emptyLine(of: path) {
                    Section { Text(line).scaledFont(14).foregroundStyle(.secondary) }
                } else {
                    Section { ForEach(entries) { row($0) } } footer: {
                        if let cut { Text(Copy.explorerCut(count: cut)) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .floatingFoot {
            if let path {
                PickerMainButton(title: Copy.projectsBrowseUse(name: browser.name(of: path)), enabled: readable(level)) { use(path) }
            }
        }
        .navigationTitle(path.map(browser.name) ?? Copy.projectsOpenFolderTitle())
        .navigationSubtitle(serverName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { more } }
        .task(id: path) { if let path { await browser.open(path) } }
    }

    private func readable(_ level: FolderLevel) -> Bool {
        if case .folders = level { true } else { false }
    }

    /// The places to jump to (Home, where most projects are, the projects folder) and the hidden folders.
    private var more: some View {
        Menu {
            ForEach(browser.shortcuts) { place in
                Button(place.title) { go(place.path) }
            }
            Button(browser.showHidden ? Copy.projectsBrowseHideHidden() : Copy.projectsBrowseShowHidden()) { browser.toggleHidden() }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Copy.phoneChatMenu())
    }

    private func crumbs(_ path: String) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Tokens.Space.s6) {
                ForEach(browser.crumbs(to: path)) { crumb in
                    Button { if crumb.path != path { go(crumb.path) } } label: {
                        Text(crumb.title).scaledFont(13, weight: .medium).lineLimit(1)
                            .padding(.horizontal, Tokens.Space.s12).frame(minHeight: 32)
                            .background(Capsule().fill(Color.primary.opacity(crumb.path == path ? 0.16 : 0.07)))
                            .padding(.vertical, Tokens.Space.s6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(crumb.path == path ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        // the folder shown is the last step, and is the one to see; a short path still starts at the left
        .defaultScrollAnchor(.trailing, for: .initialOffset)
        .defaultScrollAnchor(.trailing, for: .sizeChanges)
    }

    private func row(_ entry: FolderEntry) -> some View {
        let takes = entry.note != nil
        return HStack(spacing: Tokens.Space.s8) {
            Button { enter(entry.path) } label: {
                HStack(spacing: Tokens.Space.s12) {
                    Glyph(.folder, size: 20).foregroundStyle(.secondary).frame(width: 28).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(entry.name).scaledFont(15, weight: .medium).foregroundStyle(entry.hidden ? .secondary : .primary).lineLimit(1).truncationMode(.middle)
                        if let note = entry.note { Text(note).scaledFont(12).foregroundStyle(.secondary) }
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                    Spacer(minLength: Tokens.Space.s4)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel([entry.name, entry.spokenNote ?? entry.note].compactMap { $0 }.joined(separator: ", "))
            if takes {
                Button { use(entry.path) } label: {
                    Badge(Copy.phoneNewSessionUse(), tone: .accent).scaleEffect(1.15).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Copy.projectsBrowseUse(name: entry.name))
            }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
    }
}
