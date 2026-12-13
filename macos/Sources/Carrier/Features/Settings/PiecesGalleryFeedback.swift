import CarrierCore
import CarrierUI
import SwiftUI

/// The Feedback pieces of `CarrierUI/` in the states their catalog entries list.
struct PiecesGalleryFeedback: View {
    @Environment(\.pieceTheme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s22) {
            GalleryEntry("BannerView") {
                GalleryState(.error) { banner(.red, copy: true, retry: true) }
                GalleryState(.warning) { banner(.orange, copy: false, retry: true) }
                GalleryState(.record) { banner(.red, copy: true, retry: false) }
            }
            GalleryEntry("SkeletonRow", "SkeletonBar") {
                GalleryState(.loading) {
                    SettingsTabCard { ForEach(0..<2, id: \.self) { SkeletonRow(variant: $0).padding(.horizontal, Tokens.Space.s14) } }.frame(width: 420)
                }
            }
            GalleryEntry("EmptyLine") {
                GalleryState(.normal) { EmptyLine(sample(.detail)).frame(width: 320) }
                GalleryState(.loading) { EmptyLine(sample(.title), loading: true).frame(width: 320) }
            }
            GalleryEntry("EmptyStateView", "EmptyStateSize") {
                GalleryState(.empty) { EmptyStateView(icon: .archive, title: sample(.title), line: sample(.detail)).frame(width: 320, height: 210) }
                GalleryState(.withDetail) { EmptyStateView(icon: .lock, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), other: (sample(.cancel), {})).frame(width: 320, height: 250) }
                GalleryState(.withActions) {
                    EmptyStateView(icon: .archive, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), actionStyle: .secondary).frame(width: 320, height: 250)
                }
                GalleryState(.withIcon) {
                    EmptyStateView(icon: .archive, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), actionIcon: .plus, actionStyle: .glass).frame(width: 320, height: 250)
                }
                GalleryState(.small) {
                    EmptyStateView(icon: .archive, title: sample(.title), line: sample(.detail), action: (sample(.action), {}), size: .compact).frame(width: 420)
                }
                GalleryState(.loading) { EmptyStateView(loading: sample(.title), line: sample(.detail)).frame(width: 320, height: 210) }
                GalleryState(.danger) {
                    EmptyStateView(icon: .cloudOff, title: sample(.title), line: sample(.detail), size: .compact, tint: .red).frame(width: 420)
                }
            }
            GalleryEntry("FloatingActionBar") {
                GalleryState(.withActions) {
                    FloatingActionBar(
                        title: Copy.explorerLinesMany(count: 3, first: 36, last: 38), name: sample(.label),
                        actions: [.init(sample(.cancel)) {}, .init(sample(.action)) {}], closeName: sample(.label)
                    ) {}
                }
                GalleryState(.small) {
                    FloatingActionBar(title: Copy.explorerLinesOne(line: 36), name: sample(.label), actions: [.init(sample(.action)) {}], closeName: sample(.label)) {}
                }
            }
            GalleryEntry("Toast") {
                GalleryState(.normal) { Toast(Copy.explorerLineAttached()) }
                GalleryState(.long) { Toast(sample(.detail)).frame(width: 220) }
            }
            GalleryEntry("GlowEdge") {
                GalleryState(.working) { glow(waiting: false, moves: true) }
                GalleryState(.waiting) { glow(waiting: true, moves: true) }
                GalleryState(.still) { glow(waiting: false, moves: false) }
            }
            GalleryEntry("ProblemLine") {
                GalleryState(.error) { ProblemLine(text: sample(.problem), announces: false) }
            }
            GalleryEntry("RollingTitle") {
                GalleryState(.normal) { RollingTitle(text: sample(.title), waiting: false) }
                GalleryState(.waiting) { RollingTitle(text: sample(.title), waiting: true) }
            }
            GalleryEntry("Shimmer") {
                GalleryState(.normal) { Text(sample(.title)).foregroundStyle(.secondary).modifier(Shimmer(active: false)) }
                GalleryState(.working) { Text(sample(.title)).foregroundStyle(.secondary).modifier(Shimmer(active: true)) }
            }
        }
    }

    private func banner(_ tint: Color, copy: Bool, retry: Bool) -> some View {
        BannerView(
            title: sample(.title), detail: sample(.detail), hint: sample(.hint), tint: tint, copyDetails: copy ? {} : nil, retry: retry ? {} : nil
        )
        .frame(width: 520)
    }

    private func glow(waiting: Bool, moves: Bool) -> some View {
        GlowEdge(color: theme.accent, waiting: waiting, moves: moves).frame(width: 150, height: 54)
    }
}
