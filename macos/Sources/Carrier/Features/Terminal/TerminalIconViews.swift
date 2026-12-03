import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// What a row draws in place of its Auto icon: a built-in mark, or the uploaded image once its file was read. An image that is not there any more
/// (a deleted file, a hand-edited name) is nil, so the row is on Auto.
enum ResolvedTerminalIcon {
    case mark(AppIcon)
    case image(NSImage)

    @MainActor init?(_ content: TerminalIconChoice.Content?) {
        switch content {
        case .mark(let icon): self = .mark(icon)
        case .image(let name):
            guard let image = ProjectIconImageCache.image(named: name, in: .terminalIcons(folder: currentCarrierFolder())) else { return nil }
            self = .image(image)
        case nil: return nil
        }
    }
}

/// A custom icon at `size`: the mark in `tint`, or the image fitted in a square of its own corners.
struct TerminalIconMark: View {
    let icon: ResolvedTerminalIcon
    let size: CGFloat
    var tint: Color = .secondary

    var body: some View {
        switch icon {
        case .mark(let mark): Glyph(mark, size: size).foregroundStyle(tint)
        case .image(let image):
            Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        }
    }
}

/// Change Icon & Color… for a terminal or a group: `ProjectIconPopover` with an Auto cell, the colours of a group or a loose terminal, and Upload image….
/// Picking changes the row at once and the popover stays until Escape or a click outside; a refused upload says why under the button.
private struct TerminalIconPicker: View {
    let store: CarrierTerminalStore
    let target: TerminalIconTarget
    @State private var problem: String?

    private var choice: TerminalIconChoice.Content? { store.icon(of: target)?.content }
    private var mark: AppIcon? { if case .mark(let icon) = choice { icon } else { nil } }
    /// The uploaded image, when its file can still be read; otherwise the row is on Auto.
    private var image: NSImage? { if case .image(let image)? = ResolvedTerminalIcon(choice) { image } else { nil } }

    var body: some View {
        ProjectIconPopover(
            selectedColor: store.color(of: target),
            selectedMark: mark,
            hasImage: image != nil,
            setColor: { store.setColor($0, of: target) },
            setMark: { store.setIcon($0.map(TerminalIconChoice.init(mark:)), of: target) },
            chooseImage: upload,
            reset: { store.setIcon(nil, of: target) },
            showsColor: showsColor,
            auto: IconPickerAuto(name: Copy.terminalIconAuto(), glyph: auto, choose: { store.setIcon(nil, of: target) }),
            image: image,
            chooseImageTitle: Copy.terminalIconUpload(),
            note: Copy.terminalIconUploadNote(),
            problem: problem
        )
        .padding(Tokens.Space.s14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.terminalIconPickerLabel(name: name))
    }

    /// What the row is called: the group's name or the terminal's title.
    private var name: String {
        switch target {
        case .terminal(let id): store.standaloneTerminals().first { $0.id == id }?.title() ?? ""
        case .group(let id): store.sidebar.groups.first { $0.id == id }?.name ?? ""
        }
    }

    /// A terminal in a group wears its group's colour, so only a loose terminal and a group choose one.
    private var showsColor: Bool {
        if case .terminal(let id) = target { return store.sidebar.groupId(of: id) == nil }
        return true
    }

    /// The process icon for a terminal, the colour square for a group.
    private var auto: AnyView {
        switch target {
        case .terminal(let id):
            let summary = store.standaloneTerminals().first { $0.id == id }
            return AnyView(TerminalProcessIcon(process: summary.map { store.process.kind(of: $0) } ?? .shell, size: 15))
        case .group:
            return AnyView(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill((store.color(of: target) ?? .blue).swatch).frame(width: 11, height: 11))
        }
    }

    private func upload() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        panel.prompt = Copy.projectsChoose()
        panel.message = Copy.terminalIconChooseMessage()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.uploadIcon(from: url, to: target)
            problem = nil
        } catch let error as ProjectIconStoreError {
            problem = error.words()
        } catch {
            problem = Copy.projectsImageNotSaved(reason: error.localizedDescription)
        }
    }
}

extension View {
    /// The Change Icon & Color… popover of `target`, open while `picking` is that target.
    func terminalIconPopover(_ target: TerminalIconTarget, picking: Binding<TerminalIconTarget?>, store: CarrierTerminalStore) -> some View {
        popover(
            isPresented: Binding(
                get: { picking.wrappedValue == target },
                set: { if $0 == false, picking.wrappedValue == target { picking.wrappedValue = nil } }
            ),
            arrowEdge: .trailing
        ) { TerminalIconPicker(store: store, target: target) }
    }
}
