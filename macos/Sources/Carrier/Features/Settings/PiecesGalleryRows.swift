import CarrierCore
import CarrierUI
import SwiftUI

/// The Rows of `CarrierUI/` in the states their catalog entries list.
struct PiecesGalleryRows: View {
    @Environment(\.pieceTheme) private var theme
    private let wide: CGFloat = 420

    private func tree(_ rows: [FileTreeRow], selected: String? = nil) -> some View {
        FileTree(rows: rows, selected: selected, click: { _ in }, press: { _ in }).frame(width: 260, height: 180)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            GalleryEntry("CodeView") {
                GalleryState(.normal) { CodeView(lines: PiecesGalleryData.codeLines, monospace: MonospaceSettings()).frame(width: 340, height: 130) }
                GalleryState(.long) { CodeView(lines: PiecesGalleryData.codeLinesLong, monospace: MonospaceSettings(wrapLongLines: false)).frame(width: 340, height: 140) }
                GalleryState(.selected) { CodeView(lines: PiecesGalleryData.codeLines, monospace: MonospaceSettings(), focus: LineFocus(line: 3, count: 1)).frame(width: 340, height: 130) }
                GalleryState(.selection) {
                    CodeView(
                        lines: PiecesGalleryData.codeLines, monospace: MonospaceSettings(), selection: LineSelection(anchor: 2, head: 3),
                        select: { _, _ in }, move: { _, _ in }, clear: {}, confirm: {}
                    )
                    .frame(width: 340, height: 130)
                }
                GalleryState(.withMatches) {
                    CodeView(lines: PiecesGalleryData.codeLines, monospace: MonospaceSettings(), matches: PiecesGalleryData.codeMatches, current: 1).frame(width: 340, height: 130)
                }
            }
            GalleryEntry("FileDiffView") {
                GalleryState(.normal) { FileDiffView(rows: PiecesGalleryData.diffRows, style: .unified, monospace: MonospaceSettings()).frame(width: 340, height: 160) }
                GalleryState(.split) { FileDiffView(rows: PiecesGalleryData.diffRows, style: .split, monospace: MonospaceSettings()).frame(width: 420, height: 160) }
                GalleryState(.long) { FileDiffView(rows: PiecesGalleryData.diffRows, style: .unified, monospace: MonospaceSettings(wrapLongLines: false)).frame(width: 340, height: 160) }
            }
            GalleryEntry("FileList") {
                GalleryState(.normal) { FileList(entries: PiecesGalleryData.folderEntries, open: { _ in }).frame(width: 420, height: 170) }
                GalleryState(.long) { FileList(entries: PiecesGalleryData.folderEntries, open: { _ in }).frame(width: 240, height: 170) }
            }
            GalleryEntry("FileTree") {
                GalleryState(.normal) { tree(PiecesGalleryData.fileTree) }
                GalleryState(.selected) { tree(PiecesGalleryData.fileTree, selected: "src/index.ts") }
                GalleryState(.loading) { tree(PiecesGalleryData.fileTreeLoading) }
                GalleryState(.long) { tree(PiecesGalleryData.fileTreeCut) }
                GalleryState(.withDetail) { tree(PiecesGalleryData.fileTreeChanged) }
                GalleryState(.withFooter) { tree(PiecesGalleryData.fileTreeFound) }
            }
            GalleryEntry("ImagePreview") {
                GalleryState(.image) {
                    if let image = PiecesGalleryData.image { ImagePreview(image: image, name: PiecesGalleryData.file).frame(width: 300, height: 190) }
                }
                GalleryState(.long) {
                    if let image = PiecesGalleryData.image { ImagePreview(image: image, name: PiecesGalleryData.file).frame(width: 120, height: 150) }
                }
            }
            GalleryEntry("HoverRow") {
                GalleryState(.normal) { HoverRow(action: {}) { _ in Text(sample(.row)).padding(Tokens.Space.s8) }.frame(width: 240) }
                GalleryState(.selected) { HoverRow(action: {}, fill: theme.accent.opacity(0.3)) { _ in Text(sample(.row)).padding(Tokens.Space.s8) }.frame(width: 240) }
                GalleryState(.disabled) { HoverRow(action: {}) { _ in Text(sample(.row)).padding(Tokens.Space.s8) }.frame(width: 240).disabled(true) }
            }
            GalleryEntry("MonoLines") {
                GalleryState(.normal) { MonoLines(lines: PiecesGalleryData.lines, monospace: MonospaceSettings()).codeFont(11.5).frame(width: 300) }
                GalleryState(.withDetail) { MonoLines(lines: PiecesGalleryData.lines, monospace: MonospaceSettings(wrapLongLines: false, lineNumbers: true)).codeFont(11.5).frame(width: 300) }
                GalleryState(.error) { MonoLines(lines: PiecesGalleryData.lines, redFirst: true, monospace: MonospaceSettings()).codeFont(11.5).frame(width: 300) }
            }
            GalleryEntry("NavigationRow") {
                GalleryState(.normal) { card { NavigationRow(title: sample(.row), detail: sample(.rowDetail), first: true, action: {}) { EmptyView() } } }
                GalleryState(.withIcon) {
                    card { NavigationRow(title: sample(.row), detail: sample(.rowDetail), leading: AccountMark(initials: PiecesGalleryData.initials, tint: .blue, size: 22), first: true, action: {}) { Text(sample(.label)).foregroundStyle(.secondary) } }
                }
                GalleryState(.error) { card { NavigationRow(title: sample(.row), detail: sample(.rowDetail), first: true, problem: sample(.problem), action: {}) { EmptyView() } } }
            }
            GalleryEntry("ServerBlock") {
                GalleryState(.normal) { ServerBlock(title: sample(.row), detail: sample(.rowDetail), dot: .green).frame(width: 220, alignment: .leading) }
                GalleryState(.working) { ServerBlock(title: sample(.row), detail: sample(.rowDetail), dot: .orange).frame(width: 220, alignment: .leading) }
                GalleryState(.idle) { ServerBlock(title: sample(.row), detail: sample(.rowDetail), dot: .red).frame(width: 220, alignment: .leading) }
            }
            GalleryEntry("SettingsTabRow") {
                GalleryState(.normal) { card { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { Toggle(sample(.label), isOn: .constant(true)).labelsHidden() } } }
                GalleryState(.withDetail) {
                    card { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true, note: PiecesGalleryData.path) { Toggle(sample(.label), isOn: .constant(false)).labelsHidden() } }
                }
                GalleryState(.withIcon) {
                    card { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true, leading: AnyView(AccountMark(initials: PiecesGalleryData.initials, tint: .blue, size: 22))) { EmptyView() } }
                }
                GalleryState(.withInfo) {
                    card {
                        SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true, titleAccessory: AnyView(IconButton(icon: .info, name: sample(.label), action: {}))) {
                            Toggle(sample(.label), isOn: .constant(true)).labelsHidden()
                        }
                    }
                }
                GalleryState(.error) {
                    card { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true, problem: sample(.problem)) { TextField(sample(.placeholder), text: .constant("")).settingsField(width: 120) } }
                }
                GalleryState(.disabled) { card { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { Toggle(sample(.label), isOn: .constant(true)).labelsHidden() } }.disabled(true) }
            }
            GalleryEntry("RestoreIcon", "SettingsRowRestore", "RestoreButton") {
                GalleryState(.normal) {
                    card { SettingsTabRow(id: "blink-cursor", title: sample(.row), detail: sample(.rowDetail), first: true) { Toggle(sample(.label), isOn: .constant(true)).labelsHidden() } }
                        .environment(\.settingsRestore, SettingsRowRestore(isModified: { _ in false }, restore: { _ in }))
                }
                GalleryState(.changes) {
                    card { SettingsTabRow(id: "blink-cursor", title: sample(.row), detail: sample(.rowDetail), first: true) { Toggle(sample(.label), isOn: .constant(false)).labelsHidden() } }
                        .environment(\.settingsRestore, SettingsRowRestore(isModified: { _ in true }, restore: { _ in }))
                }
            }
            GalleryEntry("SettingsStackedRow") {
                GalleryState(.normal) { card { SettingsStackedRow(title: sample(.row), detail: sample(.rowDetail), first: true) { TextField(sample(.placeholder), text: .constant("")).settingsField() } } }
            }
            GalleryEntry("SidebarSectionRow") {
                GalleryState(.normal) { SidebarSectionRow(title: sample(.group), icon: .archive, selected: false, action: {}).frame(width: 240) }
                GalleryState(.selected) { SidebarSectionRow(title: sample(.group), icon: .archive, selected: true, action: {}).frame(width: 240) }
                GalleryState(.withActions) {
                    SidebarSectionRow(
                        title: sample(.group), icon: .archive, selected: false, keepActions: true, action: {},
                        actions: { Text(PiecesGalleryData.count).foregroundStyle(.secondary) },
                        hoverActions: { IconButton(icon: .plus, name: sample(.label), action: {}) }
                    )
                    .frame(width: 240)
                }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ row: () -> Content) -> some View {
        SettingsTabCard { row() }.frame(width: wide)
    }
}
