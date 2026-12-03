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
                    SectionScreen(title: sample(.title), detail: sample(.detail)) {
                        SettingsGroup(title: sample(.group)) { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { EmptyView() } }
                    }
                    .frame(width: 420)
                }
                GalleryState(.withActions) {
                    SectionScreen(title: sample(.title), detail: sample(.detail), restore: (enabled: true, action: {})) {
                        SettingsGroup(title: sample(.group)) { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { EmptyView() } }
                    }
                    .frame(width: 420)
                }
                GalleryState(.disabled) {
                    SectionScreen(title: sample(.title), detail: sample(.detail), restore: (enabled: false, action: {})) {
                        SettingsGroup(title: sample(.group)) { SettingsTabRow(title: sample(.row), detail: sample(.rowDetail), first: true) { EmptyView() } }
                    }
                    .frame(width: 420)
                }
            }
            GalleryEntry("PinnedPreview") {
                GalleryState(.open) { PinnedPreviewSample(collapsed: false).frame(width: 420) }
                GalleryState(.closed) { PinnedPreviewSample(collapsed: true).frame(width: 420) }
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

private struct PinnedPreviewSample: View {
    @State var collapsed: Bool
    @State private var simulated = false
    @State private var mode = 0

    var body: some View {
        PinnedPreview(name: sample(.title), collapsed: $collapsed, height: 80) {
            RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 240)
        } controls: {
            Toggle(sample(.row), isOn: $simulated)
        } header: {
            SegmentedChoice(options: [(0, sample(.label), nil), (1, sample(.title), nil)], selection: $mode)
        }
    }

    init(collapsed: Bool) { _collapsed = State(initialValue: collapsed) }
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
