import CarrierCore
import CarrierUI
import SwiftUI

/// What Watching says when the engine read the saved file and refused it, as an alert: the words (`refusalBanner`), the engine's own kept
/// folded, and the way to mend it.
struct RefusalBannerView: View {
    let banner: RefusalBanner
    let fix: (SettingsPage) -> Void
    @State private var showingRaw = false
    private let reloaded = ReloadStatus.shared

    var body: some View {
        AlertView(.warning, title: banner.title, line: [banner.detail, banner.consequence].compactMap { $0 }.joined(separator: " "))
            .actions {
                if let page = banner.fix, let title = banner.fixTitle { Button(title) { fix(page) } }
                AskAgainButton(pending: reloaded.pending) { reloaded.ask() }
            }
            .footer {
                DisclosureGroup(Copy.watchingRawLabel(), isExpanded: $showingRaw) {
                    Text(banner.raw).scaledFont(11, design: .monospaced).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, Tokens.Space.s4)
                }
                .scaledFont(11.5).foregroundStyle(.secondary)
            }
            .announcesReloadProblems(answers: reloaded.answers, isProblem: reloaded.isProblem, words: reloaded.words())
    }
}
