import CarrierCore
import CarrierUI
import SwiftUI

/// The models of the Dictation page and of a call, in the columns of the design (`dictation-settings-spec.html`): a radio on the downloaded rows, the
/// name over its recognizer and its licence (a link to the model's card), the size, the languages, how the text appears and the action of the
/// row's state. What each row shows and offers is `speechModelRows`; this only draws it.
struct SpeechModelsTable: View {
    /// The widths of the columns, the same in the header and in every row; Model takes what is left.
    fileprivate enum Column {
        static let radio: CGFloat = 18, size: CGFloat = 58, languages: CGFloat = 138, text: CGFloat = 96, action: CGFloat = 132
    }

    let rows: [SpeechModelRow]
    /// What the two columns that are not the same for every model say: the languages and how the text appears, or what a call puts there.
    var titles = (languages: Copy.dictationColumnLanguages(), text: Copy.dictationColumnText())
    let choose: (String) -> Void
    let download: (String) -> Void
    /// Nil for a model whose download cannot be stopped.
    var cancel: ((String) -> Void)?
    let delete: (String) -> Void

    /// Below this width the columns do not leave the name room: each row is its name, what it says of the model under it, and its action.
    private static let narrow: CGFloat = 640
    @State private var width = CGFloat.infinity

    var body: some View {
        let compact = width < Self.narrow
        VStack(spacing: Tokens.Space.none) {
            if compact == false { header }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 || compact == false { SettingsDivider() }
                SpeechModelRowView(row: row, compact: compact, choose: choose, download: download, cancel: cancel, delete: delete)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var header: some View {
        VStack(spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s8) {
                // a height too: a color with none takes all the row has, and in a form that is a tall blank over the header
                Color.clear.frame(width: Column.radio, height: 1)
                Text(Copy.dictationColumnModel()).frame(maxWidth: .infinity, alignment: .leading)
                Text(Copy.dictationColumnSize()).frame(width: Column.size, alignment: .leading)
                Text(titles.languages).frame(width: Column.languages, alignment: .leading)
                Text(titles.text).frame(width: Column.text, alignment: .leading)
                Color.clear.frame(width: Column.action, height: 1)
            }
            .sectionLabel().padding(.vertical, Tokens.Space.s10)
            .accessibilityHidden(true)
        }
    }
}

private struct SpeechModelRowView: View {
    @Environment(\.pieceTheme) private var theme
    let row: SpeechModelRow
    let compact: Bool
    let choose: (String) -> Void
    let download: (String) -> Void
    let cancel: ((String) -> Void)?
    let delete: (String) -> Void

    private var nameAndLicence: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s1) {
            Text(row.name).scaledFont(13, weight: .medium).lineLimit(2)
            HStack(spacing: Tokens.Space.none) {
                Text(Copy.dictationRecognizerPrefix(recognizer: row.recognizer)).foregroundStyle(.secondary)
                // underlined: the accent alone does not say it is a link when it is pale or gray
                Link(destination: row.card) { Text(row.licence).underline() }.help(Copy.dictationOpenCard(model: row.name))
            }
            .scaledFont(11)
        }
    }

    var body: some View {
        Group { if compact { narrow } else { wide } }
            .padding(.vertical, Tokens.Space.s14)
            .contentShape(Rectangle())
            .onTapGesture { if row.radio != nil { choose(row.id) } }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(row.label)
            .accessibilityAddTraits(row.radio == true ? .isSelected : [])
    }

    /// The row of a narrow window: the size, the languages and how the text appears go under the name, the action stays at the end.
    private var narrow: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s8) {
            radio.frame(width: SpeechModelsTable.Column.radio)
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                nameAndLicence
                FlowLayout(spacing: Tokens.Space.s8) {
                    Text(row.size).scaledFont(12).monospacedDigit()
                    Text(row.detectsLanguage ? Copy.dictationLanguagesDetects(languages: row.languages) : row.languages).scaledFont(12).foregroundStyle(.secondary)
                    Badge(row.text, tone: row.live ? .accent : .neutral)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            narrowAction
        }
    }

    /// The action at the end of a narrow row: each takes what it needs and no more, and the cause of a failure wraps instead of pushing the name away.
    @ViewBuilder private var narrowAction: some View {
        switch row.action {
        case .none: EmptyView()
        case .download, .delete: action.fixedSize()
        case .downloading, .activating: action.frame(width: SpeechModelsTable.Column.action - 24)
        case .failed: action.frame(maxWidth: SpeechModelsTable.Column.action, alignment: .trailing)
        }
    }

    private var wide: some View {
        HStack(spacing: Tokens.Space.s8) {
            radio.frame(width: SpeechModelsTable.Column.radio)
            nameAndLicence
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.size).scaledFont(12).monospacedDigit().frame(width: SpeechModelsTable.Column.size, alignment: .leading)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(row.languages).scaledFont(12)
                if row.detectsLanguage { Text(Copy.dictationDetectsLanguage()).scaledFont(11).foregroundStyle(.secondary) }
            }
            .frame(width: SpeechModelsTable.Column.languages, alignment: .leading)
            Badge(row.text, tone: row.live ? .accent : .neutral).frame(width: SpeechModelsTable.Column.text, alignment: .leading)
            action.frame(width: SpeechModelsTable.Column.action, alignment: .trailing)
        }
    }

    /// Always there so the column is the same on every row: lit on the model in use, plain on a model that is on disk, dim and dead on one that is not.
    private var radio: some View {
        RadioButton(name: Copy.dictationUseModel(model: row.name), on: row.radio == true) { choose(row.id) }
        .disabled(row.radio == nil).opacity(row.radio == nil ? 0.35 : 1)
        // a chosen voice still to download is selected, not in use
        .accessibilityValue(row.radio == true && [.none, .delete, .activating].contains(row.action) ? Copy.dictationStatusInUse() : "")
        // a model that is not on disk has nothing to choose yet: its row says so ("not downloaded") and its action is Download
        .accessibilityHidden(row.radio == nil)
    }

    @ViewBuilder private var action: some View {
        switch row.action {
        case .download:
            Button { download(row.id) } label: { Text(Copy.dictationDownload()).lineLimit(1).fixedSize() }.buttonStyle(CarrierButtonStyle())
        case .downloading(let percent):
            HStack(spacing: Tokens.Space.s6) {
                ProgressLine(Double(percent) / 100, "\(percent)%")
                if let cancel { IconButton(icon: .close, name: Copy.dictationCancelDownload(model: row.name)) { cancel(row.id) } }
            }
        case .activating:
            HStack(spacing: Tokens.Space.s6) {
                ProgressView().controlSize(.small)
                Text(Copy.callsVoiceActivating()).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
            }
        case .failed(let cause):
            VStack(alignment: .trailing, spacing: Tokens.Space.s2) {
                Label(cause, icon: .warningFilled).scaledFont(11).foregroundStyle(.orange).multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                Button { download(row.id) } label: { Text(Copy.dictationRetry()) }.buttonStyle(CarrierButtonStyle())
            }
        case .delete:
            IconButton(icon: .trash, name: Copy.dictationDeleteModel(model: row.name)) { delete(row.id) }
        case .none:
            // a frame on an EmptyView collapses, and the whole row would slide a column to the right
            Color.clear.frame(height: 1)
        }
    }
}
