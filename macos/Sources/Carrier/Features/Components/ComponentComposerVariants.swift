#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentComposerSurfaceVariants: View {
    var body: some View {
        ComponentSection("1 · what holds a message") {
            ComponentSample("the parts 10 apart, inside the surface") {
                VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                    Quote(line: sample(.longDetail)) {}
                    Text(sample(.value))
                    ComposerChip([sample(.value)]) { ProviderMark(name: "claude", size: 14) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .composerSurface()
                .padding(Tokens.Space.s10)
            }
        }
    }
}

struct ComponentPhoneMessageBoxVariants: View {
    var body: some View {
        ComponentSection("1 · the iPhone's message box") {
            ComponentSample("chips: — New session, always two rows") {
                PhoneMessageBox(text: .constant(""), placeholder: sample(.value), canSend: false, send: {}) {
                    ComposerChip([sample(.value)]) { ProviderMark(name: "claude", size: 14) }
                }
                .frame(width: 360)
            }
            ComponentSample("plus:agent: — one row while the text fits") { chat("") }
            ComponentSample("plus:agent: — two once it wraps") { chat(sample(.longDetail) + " " + sample(.longDetail)) }
        }
    }

    private func chat(_ text: String) -> some View {
        PhoneMessageBox(text: .constant(text), placeholder: sample(.value), canSend: text.isEmpty == false, tray: EmptyView?.none, send: {}, stop: {}) {
            Button {} label: { Image(systemName: "plus") }.buttonStyle(.plain).frame(width: 44, height: 44)
        } agent: { twoRows in
            ComposerChip([sample(.value)], prominent: true, collapsed: twoRows == false) { ProviderMark(name: "claude", size: 14) }
        }
        .frame(width: 360)
    }
}

struct ComponentComposerChipVariants: View {
    var body: some View {
        ComponentSection("1 · what the message runs with") {
            ComponentSample("words: [model, reasoning, access]") { chip([sample(.value), sample(.value)]) }
            ComponentSample("account: set") { chip([sample(.value)], account: sample(.value)) }
            ComponentSample("long words are cut") { chip([sample(.longDetail), sample(.longDetail)]).frame(width: 260) }
        }
    }

    private func chip(_ words: [String], account: String? = nil) -> some View {
        ComposerChip(words, account: account) { ProviderMark(name: "claude", size: 14) }.padding(Tokens.Space.s10)
    }
}

struct ComponentQuoteVariants: View {
    var body: some View {
        ComponentSection("1 · what a message replies to") {
            ComponentSample("line: — in the box") { Quote(line: sample(.longDetail)) {}.padding(Tokens.Space.s10) }
            ComponentSample("sent:jump: — over the sent words, a click goes to the source") {
                Quote(sent: sample(.longDetail) + " " + sample(.longDetail), jump: {}).frame(maxWidth: 440).padding(Tokens.Space.s10)
            }
            ComponentSample("sent: — nowhere to go (iPhone)") { Quote(sent: sample(.longDetail)).padding(Tokens.Space.s10) }
        }
    }
}

struct ComponentReplyPillVariants: View {
    var body: some View {
        ComponentSection("1 · over words selected in an answer") {
            ComponentSample("reply:copy:more:") {
                ReplyPillView(reply: {}, copy: {}) { label in Button {} label: { label } }.padding(Tokens.Space.s10)
            }
        }
    }
}

struct ComponentHistoryRailVariants: View {
    var body: some View {
        ComponentSection("1 · where the walk through sent messages is") {
            ComponentSample("back: 0 — the newest") { rail(back: 0, count: 5) }
            ComponentSample("back: 6, count: 30 — scrolls inside the column") { rail(back: 6, count: 30) }
            ComponentSample("wordFits: false") { rail(back: 1, count: 3, wordFits: false) }
            ComponentSample("HistoryRailNote — no message starts like the text") {
                HistoryRailNote().padding(Tokens.Space.s10).frame(width: 260, alignment: .trailing).alignmentGuide(.leading) { _ in 0 }
            }
        }
    }

    private func rail(back: Int, count: Int, wordFits: Bool = true) -> some View {
        HistoryRail(back: back, count: count, wordFits: wordFits).padding(Tokens.Space.s10).frame(width: 140, alignment: .trailing)
    }
}
#endif
