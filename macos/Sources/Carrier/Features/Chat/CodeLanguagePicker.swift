import CarrierCore
import CarrierUI
import SwiftUI

/// The languages a block of code in the message box can be in, to search and pick, with a check on the one it has: what it shows under the block's name.
struct CodeLanguagePicker: View {
    /// The language the block has now, as `codeLanguage` names it (nil for plain text).
    let current: String?
    var pick: (String) -> Void
    @State private var query = ""
    @FocusState private var searching: Bool

    private var matches: [(fence: String, name: String, file: String)] {
        let all = codeLanguageChoices()
        let words = query.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(words) || $0.fence.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            HStack(spacing: Tokens.Space.s6) {
                Glyph(.search, size: 12).foregroundStyle(.secondary)
                TextField(Copy.composerLanguageSearch(), text: $query).textFieldStyle(.plain).focused($searching)
                    .onSubmit { if let first = matches.first { pick(first.fence) } }
            }
            .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s6)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    ForEach(matches, id: \.fence) { choice in
                        Button { pick(choice.fence) } label: {
                            HStack(spacing: Tokens.Space.s8) {
                                FileIconView(path: choice.file, size: 16)
                                Text(choice.name)
                                Spacer(minLength: Tokens.Space.s8)
                                if codeLanguage(choice.fence) == current, choice.fence.isEmpty == false || current == nil {
                                    Glyph(.check, size: 11, bold: true).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 220)
        }
        .padding(Tokens.Space.s6).frame(width: 220)
        .onAppear { searching = true }
    }
}
