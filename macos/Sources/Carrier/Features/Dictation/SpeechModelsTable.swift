import CarrierCore
import CarrierUI
import SwiftUI

/// The speech models of the Dictation page, in the columns of the design (`dictation-settings-spec.html`): a radio on the downloaded rows, the
/// name over its recognizer and its licence (a link to the model's card), the size, the languages, how the text appears and the action of the
/// row's state. What each row shows and offers is `speechModelRows`; this only draws it.
struct SpeechModelsTable: View {
    /// The widths of the columns, the same in the header and in every row; Model takes what is left.
    fileprivate enum Column {
        static let radio: CGFloat = 18, size: CGFloat = 58, languages: CGFloat = 138, text: CGFloat = 96, action: CGFloat = 132
    }

    let rows: [SpeechModelRow]
    let choose: (String) -> Void
    let download: (String) -> Void
    let cancel: (String) -> Void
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
                Text(Copy.dictationColumnLanguages()).frame(width: Column.languages, alignment: .leading)
                Text(Copy.dictationColumnText()).frame(width: Column.text, alignment: .leading)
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
    let cancel: (String) -> Void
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
                    StatusChip(text: row.text, tint: row.live ? theme.accent : .secondary)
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
        case .downloading: action.frame(width: SpeechModelsTable.Column.action - 24)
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
            StatusChip(text: row.text, tint: row.live ? theme.accent : .secondary).frame(width: SpeechModelsTable.Column.text, alignment: .leading)
            action.frame(width: SpeechModelsTable.Column.action, alignment: .trailing)
        }
    }

    /// Always there so the column is the same on every row: lit on the model in use, plain on a model that is on disk, dim and dead on one that is not.
    private var radio: some View {
        Button { choose(row.id) } label: {
            RadioMark(on: row.radio == true)
        }
        .buttonStyle(.plain).disabled(row.radio == nil).opacity(row.radio == nil ? 0.35 : 1)
        .accessibilityLabel(Copy.dictationUseModel(model: row.name))
        .accessibilityAddTraits(row.radio == true ? .isSelected : [])
        .accessibilityValue(row.radio == true ? Copy.dictationStatusInUse() : "")
        // a model that is not on disk has nothing to choose yet: its row says so ("not downloaded") and its action is Download
        .accessibilityHidden(row.radio == nil)
    }

    @ViewBuilder private var action: some View {
        switch row.action {
        case .download:
            Button { download(row.id) } label: { Text(Copy.dictationDownload()).lineLimit(1).fixedSize() }.buttonStyle(SecondaryCapsuleButtonStyle())
        case .downloading(let percent):
            HStack(spacing: Tokens.Space.s6) {
                ProgressView(value: Double(percent), total: 100)
                Text("\(percent)%").scaledFont(11).foregroundStyle(.secondary).monospacedDigit()
                IconButton(icon: .close, name: Copy.dictationCancelDownload(model: row.name)) { cancel(row.id) }
            }
        case .failed(let cause):
            VStack(alignment: .trailing, spacing: Tokens.Space.s2) {
                Label(cause, icon: .warningFilled).scaledFont(11).foregroundStyle(.orange).multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                Button { download(row.id) } label: { Text(Copy.dictationRetry()) }.buttonStyle(SecondaryCapsuleButtonStyle())
            }
        case .delete:
            IconButton(icon: .trash, name: Copy.dictationDeleteModel(model: row.name)) { delete(row.id) }
        case .none:
            // a frame on an EmptyView collapses, and the whole row would slide a column to the right
            Color.clear.frame(height: 1)
        }
    }
}

/// A radio drawn as the system draws its own, in the theme's accent (a native one takes the Mac's): a clear ring at rest, and a disc of the accent with a
/// white dot on the model in use.
private struct RadioMark: View {
    @Environment(\.pieceTheme) private var theme
    let on: Bool

    var body: some View {
        ZStack {
            Circle().fill(on ? theme.accent : Color.primary.opacity(0.06))
            Circle().strokeBorder(Color.primary.opacity(on ? 0 : 0.55), lineWidth: 1.5)
            if on { Circle().fill(.white).frame(width: 6, height: 6) }
        }
        .frame(width: 16, height: 16)
    }
}
