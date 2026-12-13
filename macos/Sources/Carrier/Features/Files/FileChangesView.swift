import CarrierCore
import CarrierUI
import SwiftUI

/// The Changes tab of the preview: how the open file differs from the folder before the session's first message, unified or side by side, or why there is nothing to draw
/// (docs/macos/files.md). It never reads: the model has the host's answer.
struct FileChangesView: View {
    let model: FileExplorerModel
    let path: String
    @AppStorage(Preference.chatDiffStyle) private var diffStyle

    private var name: String { (path as NSString).lastPathComponent }

    var body: some View {
        switch model.diffContent {
        case .loading:
            EmptyStateView(loading: Copy.explorerDiffLoadingTitle(), line: Copy.explorerDiffLoadingLine())
        case .problem(let problem):
            // alone, never beside an empty state
            FilesProblemView(problem: problem, file: true, diff: true, alone: true)
        case .noChanges:
            EmptyStateView(icon: .check, title: Copy.explorerDiffNoChangesTitle(), line: Copy.explorerDiffNoChangesLine(name: name))
        case .binary:
            EmptyStateView(icon: .fileText, title: Copy.explorerDiffBinaryTitle(), line: Copy.explorerDiffBinaryLine())
        case .tooBig:
            EmptyStateView(icon: .fileText, title: Copy.explorerDiffTooBigTitle(), line: Copy.explorerDiffTooBigLine())
        case .secret:
            EmptyStateView(icon: .lock, title: Copy.explorerDiffSecretTitle(), line: Copy.explorerDiffSecretLine(name: name), action: (title: Copy.explorerSecretShow(), run: { _ = Task { await model.showDiffSecret() } }))
        case .rows(let cut):
            VStack(spacing: Tokens.Space.none) {
                if let problem = model.diff.problem { FilesProblemView(problem: problem, file: true, diff: true) }
                toolbar
                if cut { SectionNotice(icon: .info, text: Copy.explorerDiffCut(), buttons: [], compact: true).padding(.horizontal, Tokens.Space.s10).padding(.bottom, Tokens.Space.s8) }
                FileDiffView(rows: model.diff.rows, style: diffStyle, monospace: MonospaceStyle.shared.settings).accessibilityLabel(name)
                    // another file starts at its top
                    .id(path)
            }
        }
    }

    /// How many lines changed, and whether they read one under the other or side by side.
    private var toolbar: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let change = model.changeOfOpenFile {
                HStack(spacing: Tokens.Space.s4) {
                    Text("+\(change.added)").foregroundStyle(Color(Tokens.Status.done))
                    Text("−\(change.removed)").foregroundStyle(Color(Tokens.Status.failed))
                }
                .monospacedDigit().scaledFont(11)
            }
            Spacer(minLength: Tokens.Space.none)
            SegmentedChoice(options: DiffStyle.allCases.map { (value: $0, title: $0.title(), icon: nil) }, selection: $diffStyle)
        }
        .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
    }
}
