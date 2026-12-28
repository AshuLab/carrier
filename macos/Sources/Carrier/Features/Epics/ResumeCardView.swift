import CarrierCore
import CarrierUI
import SwiftUI

/// The notice of a stopped epic, the last element of its Agent output feed: the reason, what resuming does and, for an engine that can be
/// asked, the Resume button. Resume asks first in a sheet; the button reads "Resuming…" until the engine answers and the snapshot shows
/// the epic out of needs-human (`EpicStore.resuming`); a refusal stays under the words.
struct ResumeCardView: View {
    let card: ResumeCard
    let store: EpicStore
    let epic: EpicRef
    /// With words: a line and a small button, under a box that answers, where the agent's words are already there.
    var quietWords: String?
    @State private var confirming = false

    private var resuming: Bool { store.resuming.contains(epic) }

    var body: some View {
        notice.sheet(isPresented: $confirming) { confirmation.themed() }
    }

    @ViewBuilder private var notice: some View {
        if let quietWords {
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                HStack(spacing: Tokens.Space.s10) {
                    Text(quietWords).scaledFont(11.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    button.buttonStyle(.carrier(size: .small))
                }
                refusalLine
            }
        } else {
            AlertView(card.attention.alert, title: card.title, line: card.words)
                .actions { if card.showsButton { button } }
                .footer {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        if let detail = card.detail { Text(detail).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                        refusalLine
                    }
                }
        }
    }

    private var button: some View {
        Button { confirming = true } label: { Label(resuming ? Copy.epicsResuming() : Copy.epicsResume(), icon: .playFilled) }
            .labelStyle(.titleAndIcon).disabled(resuming)
    }

    @ViewBuilder private var refusalLine: some View {
        if let refusal = store.resumeRefusals[epic] { ProblemLine(text: refusal, size: 11.5) }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            Text(Copy.epicsResumeQuestion()).font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                ForEach(card.sheet, id: \.self) { line in Text("• " + line) }
            }
            HStack(spacing: Tokens.Space.s10) {
                Spacer()
                Button { confirming = false } label: { Label(Copy.epicsCancel(), icon: .close) }
                    .buttonStyle(CarrierButtonStyle()).keyboardShortcut(.cancelAction)
                Button {
                    confirming = false
                    resume()
                } label: { Label(Copy.epicsResume(), icon: .playFilled) }
                    .buttonStyle(CarrierButtonStyle(.primary)).keyboardShortcut(.defaultAction)
            }
            .labelStyle(.titleAndIcon).padding(.top, Tokens.Space.s10)
        }
        .padding(Tokens.Space.s20).frame(width: 420)
    }

    private func resume() {
        store.startResuming(epic)
        let (path, store, epic) = (controlSocketPath(), store, epic)
        DispatchQueue.global().async {
            let result = resumeEpic(socketPath: path, repo: epic.repo, issue: epic.issue)
            DispatchQueue.main.async { store.answeredResume(epic, refusal: resumeFailureWords(result)) }
        }
    }
}
