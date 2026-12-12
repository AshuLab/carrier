import CarrierCore
import CarrierUI
import SwiftUI

/// The Layout pieces of `CarrierUI/` in the states their catalog entries list.
struct PiecesGalleryLayout: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            GalleryEntry("FlowLayout") {
                GalleryState(.normal) {
                    FlowLayout(spacing: Tokens.Space.s6) { ForEach(PiecesGalleryData.chips, id: \.self) { StatusChip(text: $0, tint: .blue) } }.frame(width: 220, alignment: .leading)
                }
            }
            GalleryEntry("EqualWidthRow") {
                GalleryState(.normal) {
                    EqualWidthRow {
                        Text(sample(.label)).frame(maxWidth: .infinity).background(Color.primary.opacity(0.08))
                        Text(sample(.title)).frame(maxWidth: .infinity).background(Color.primary.opacity(0.08))
                    }
                }
            }
            GalleryEntry("TickingTimeline", "MovingTimeline", "LookingSchedule") {
                GalleryState(.working) {
                    HStack(spacing: Tokens.Space.s24) {
                        TickingTimeline(every: 1) { context in Text(context.date, format: .dateTime.hour().minute().second()).monospacedDigit() }
                        MovingTimeline { context in
                            Circle().fill(.tint).frame(width: 10, height: 10).offset(x: 30 * sin(context.date.timeIntervalSinceReferenceDate * 2)).frame(width: 80)
                        }
                    }
                }
                GalleryState(.still) {
                    // nobody can see the window: the clock shows its first tick and stays
                    TickingTimeline(every: 1) { context in Text(context.date, format: .dateTime.hour().minute().second()).monospacedDigit() }
                        .environment(Viewing())
                }
            }
            GalleryEntry("LayoutPreview") {
                GalleryState(.normal) { LayoutPreview(layout: LayoutMetrics(cards: true, border: true), glass: true) }
                GalleryState(.noBorder) { LayoutPreview(layout: LayoutMetrics(cards: true, border: false), glass: true) }
                GalleryState(.noCards) { LayoutPreview(layout: LayoutMetrics(cards: false, border: true), glass: true) }
                GalleryState(.flat) { LayoutPreview(layout: LayoutMetrics(cards: true, border: true), glass: false) }
            }
            GalleryEntry("PanelCard") {
                GalleryState(.normal) { PanelCardSample(layout: LayoutMetrics(cards: true, border: true)) }
                GalleryState(.noBorder) { PanelCardSample(layout: LayoutMetrics(cards: true, border: false)) }
                GalleryState(.noCards) { PanelCardSample(layout: LayoutMetrics(cards: false, border: true)) }
            }
            GalleryEntry("WindowHeader") {
                GalleryState(.normal) { HeaderSample(sidebarShown: true, title: sample(.title)) }
                GalleryState(.long) { HeaderSample(sidebarShown: false, title: String(repeating: sample(.title) + " ", count: 6)) }
            }
            GalleryEntry("SidebarSplit") {
                GalleryState(.normal) { SidebarSplitSample(shown: true, cards: true) }
                GalleryState(.noCards) { SidebarSplitSample(shown: true, cards: false) }
                GalleryState(.closed) { SidebarSplitSample(shown: false, cards: true) }
            }
            GalleryEntry("BackgroundImageLayer") {
                GalleryState(.normal) { BackgroundLayerSample(blur: 12, veil: 0.35, saturation: 1) }
                GalleryState(.plain) { BackgroundLayerSample(blur: 0, veil: 0, saturation: 1) }
                GalleryState(.quiet) { BackgroundLayerSample(blur: 24, veil: 0.8, saturation: 0.5) }
            }
            GalleryEntry("SettingsDivider") {
                GalleryState(.normal) { SettingsDivider().frame(width: 160) }
                GalleryState(.plain) { SettingsDivider(vertical: true).frame(height: 40) }
            }
            GalleryEntry("SettingsPageBody", "SettingsPreview") {
                GalleryState(.normal) {
                    SettingsPageBody {
                        SettingsGroup(title: sample(.group)) {
                            SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { EmptyView() }
                            SettingsPreview { Text(sample(.detail)) }
                        }
                    }
                    .frame(width: 420)
                }
            }
            GalleryEntry("SectionScreen") {
                GalleryState(.normal) {
                    SectionScreen(title: sample(.title), detail: sample(.detail), restore: {}) {
                        SettingsGroup(title: sample(.group)) { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { EmptyView() } }
                    }
                    .frame(width: 420)
                }
            }
            GalleryEntry("Breadcrumb") {
                GalleryState(.normal) { Breadcrumb(crumbs: PiecesGalleryData.crumbs, go: { _ in }).frame(width: 360, alignment: .leading) }
                GalleryState(.long) { Breadcrumb(crumbs: PiecesGalleryData.crumbsDeep, go: { _ in }).frame(width: 360, alignment: .leading) }
                GalleryState(.small) { Breadcrumb(crumbs: PiecesGalleryData.crumbsDeep, go: { _ in }).frame(width: 190, alignment: .leading) }
            }
            GalleryEntry("FineTuning") {
                GalleryState(.closed) { FineTuningSample(open: false).frame(width: 320) }
                GalleryState(.open) { FineTuningSample(open: true).frame(width: 320) }
            }
            GalleryEntry("UnderlineTabs") {
                GalleryState(.normal) { TabsSample(fill: false, extras: false) }
                GalleryState(.withIcon) { TabsSample(fill: false, extras: true) }
                GalleryState(.large) { TabsSample(fill: true, extras: false).frame(width: 320) }
            }
        }
    }
}

/// A card on the window's color with a few lines in it.
private struct PanelCardSample: View {
    let layout: LayoutMetrics

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                ForEach(0..<8, id: \.self) { _ in Text(sample(.rowDetail)).scaledFont(12) }
            }
            .padding(Tokens.Space.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .panelCard(layout)
        .padding(layout.gap)
        .frame(width: 280, height: 140)
        .background(Color.themeWindow)
    }
}

/// The window's header at 420 pt: ‹ ›, the title (cut when long) and two items at the right, with the room of the window's buttons and the sidebar's when the sidebar is hidden.
private struct HeaderSample: View {
    let sidebarShown: Bool
    let title: String

    var body: some View {
        WindowHeader(leadingInset: HeaderMetrics.leadingInset(sidebarShown: sidebarShown, fullScreen: false)) {
            HeaderNavigation { SeparatedButtons { IconButton(icon: .chevronLeft, name: sample(.label), large: true) {}; IconButton(icon: .chevronRight, name: sample(.label), enabled: false, large: true) {} } }
            HeaderTitle(title: title, subtitle: sample(.detail))
        } trailing: {
            ToolbarPillButton(title: sample(.action), icon: .refresh) {}
            ToolbarGlassIconButton(icon: .squareTerminal, tall: true, name: sample(.label)) {}.glassSurface(in: .capsule)
        }
        .frame(width: 420)
        .background(Color.themeWindow)
    }
}

/// The two columns at 640 by 160 pt: a sidebar of a few lines (280 pt, its least) and a card of the detail with the divider's gap between them, or only the card with the sidebar hidden.
private struct SidebarSplitSample: View {
    let shown: Bool
    let cards: Bool

    var body: some View {
        SidebarSplit(shown: shown, width: SidebarStore.widthRange.lowerBound, resized: { _ in }) {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                ForEach(0..<3, id: \.self) { _ in Text(sample(.row)).scaledFont(13) }
            }
            .padding(Tokens.Space.s12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } detail: {
            Text(sample(.title)).scaledFont(13)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panelCard(LayoutMetrics(cards: cards, border: true))
                .padding(LayoutMetrics.gap)
        }
        .frame(width: 640, height: 160)
        .background(Color.themeWindow)
    }
}

/// A picture of two colors and a disc, under the layer at the look given, over the window's color of the scheme showing.
private struct BackgroundLayerSample: View {
    let blur: Double
    let veil: Double
    let saturation: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        BackgroundImageLayer(
            image: Self.picture, look: BackgroundLook(blur: blur, veil: veil, saturation: saturation, picture: nil, scheme: scheme, surfaces: theme.surfaces)
        )
        .frame(width: 280, height: 140)
    }

    private static let picture: CGImage = {
        let side = 256
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { preconditionFailure("no bitmap for the gallery's picture") }
        context.setFillColor(red: 0.95, green: 0.45, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
        context.setFillColor(red: 0.1, green: 0.35, blue: 0.85, alpha: 1)
        context.fill(CGRect(x: 0, y: side / 2, width: side, height: side / 2))
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fillEllipse(in: CGRect(x: side / 4, y: side / 4, width: side / 2, height: side / 2))
        guard let image = context.makeImage() else { preconditionFailure("the gallery's picture could not be made") }
        return image
    }()
}

private struct FineTuningSample: View {
    @State var open: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            FineTuning(isOpen: $open) { Text(sample(.row)).scaledFont(12).padding(.vertical, Tokens.Space.s6) }
        }
    }

    init(open: Bool) { _open = State(initialValue: open) }
}

private struct TabsSample: View {
    let fill: Bool
    let extras: Bool
    @State private var selection = 0

    var body: some View {
        UnderlineTabs(
            items: [
                .init(id: 0, title: sample(.label), icon: extras ? .code : nil, count: extras ? "3" : nil),
                .init(id: 1, title: sample(.title), icon: extras ? .clock : nil, count: extras ? "12" : nil, countColor: .orange),
            ], selection: $selection, fill: fill)
    }
}
