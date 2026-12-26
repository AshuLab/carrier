import CarrierCore
import CarrierUI
import SwiftUI

/// The Speech models group of the page: the recognizer filter and the table, and the confirmation of a delete.
struct SpeechModelsGroup: View {
    var dictation = DictationController.shared
    // the chosen model is the controller's; this makes the table redraw when it changes, Reset included
    @AppStorage(Preference.dictationModel) private var savedModel
    @State private var filter: RecognizerID?
    /// The id of the model the trash asked to delete, while the confirmation is open.
    @State private var deleting: String?

    var body: some View {
        // SwiftUI redraws for a stored value only when the body reads it
        _ = savedModel
        return SettingsGroup(id: "speech-models", title: Copy.dictationGroupModels(), footer: Copy.dictationModelsFooter(), accessory: {
            SegmentedChoice(options: [(value: RecognizerID?.none, title: Copy.dictationFilterAll(), icon: nil)] + RecognizerID.allCases.map { (value: Optional($0), title: $0.title(), icon: nil) }, selection: $filter)
                .accessibilityLabel(Copy.dictationRecognizerName())
        }, content: {
            SpeechModelsTable(
                rows: dictation.rows(filter: filter), choose: { id in dictation.models.first { $0.id == id }.map(dictation.choose(model:)) },
                download: dictation.store.download, cancel: dictation.store.cancel, delete: { deleting = $0 }
            )
        })
        // another model listens until the chosen one is back: said under the table it can be downloaded from
        .problem(speechModelChoice(models: dictation.models, chosen: dictation.chosenModel, state: dictation.store.state(of:)).missing.map { Copy.dictationModelMissing(model: $0.name) })
        .alert(
            deleting.flatMap(modelNamed).map { Copy.dictationDeleteModelTitle(model: $0) } ?? Copy.dictationDeleteModelTitleGeneric(), isPresented: Binding(get: { deleting != nil }, set: { if $0 == false { deleting = nil } })
        ) {
            Button(Copy.dictationCancel(), role: .cancel) { deleting = nil }
            Button(Copy.dictationDelete(), role: .destructive) {
                if let id = deleting, dictation.store.delete(id) { CallModels.shared.forget(id) }
                deleting = nil
            }
        } message: {
            Text([Copy.dictationDeleteModelMessage(), deleting == CallModels.ear.id ? Copy.callsUsesModelToo() : nil].compactMap(\.self).joined(separator: " "))
        }
    }

    private func modelNamed(_ id: String) -> String? { dictation.models.first { $0.id == id }?.name }
}
