import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Asks before the models of a call are downloaded: which ones, what each is for and its size, and where what is said goes.
@MainActor func callDownloadAlert(_ missing: [CallModels.Missing], _ language: CallLanguage) -> NSAlert {
    let name = Locale.current.localizedString(forLanguageCode: language.rawValue) ?? language.rawValue
    let question = Question(title: Copy.callsDownloadTitle(count: missing.count), message: Copy.callsDownloadOnce(language: name), confirm: Copy.callsDownloadConfirm())
    let alert = alert(of: question, destructive: false)
    // an alert has no width of its own to set: it grows to hold this
    let list = NSHostingView(rootView: CallDownloadList(missing: missing))
    list.frame.size = list.fittingSize
    alert.accessoryView = list
    return alert
}

/// What the alert holds under its line.
struct CallDownloadList: View {
    static let width: CGFloat = 380
    let missing: [CallModels.Missing]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            VStack(spacing: Tokens.Space.none) {
                ForEach(missing) { model in
                    if model != missing.first { SettingsDivider() }
                    HStack(spacing: Tokens.Space.s12) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                            Text(model.name)
                            Text(model.hears ? Copy.callsDownloadHears() : Copy.callsDownloadSpeaks()).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(formatModelSize(model.bytes)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .padding(.horizontal, Tokens.Space.s12)
                    .padding(.vertical, Tokens.Space.s8)
                    .accessibilityElement(children: .combine)
                }
            }
            .settingsCard()
            // the alert starts its own words this much further in than what it holds
            Text(Copy.callsDownloadPrivacy()).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Tokens.Space.s6)
        }
        .frame(width: Self.width, alignment: .leading)
    }
}
