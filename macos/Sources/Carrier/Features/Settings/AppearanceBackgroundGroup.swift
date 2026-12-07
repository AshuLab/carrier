import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// Settings > Appearance > Background: the picture behind the whole window and how it is drawn. Choosing copies the image into the Carrier folder
/// (`BackgroundImageStore`), so the original can move; the three sliders stay as they were while there is no picture and are disabled. The least blur and the
/// least veil that keep the text readable over this picture (`BackgroundLook`) raise the sliders' minimum and say so in the row's line, while what the person
/// chose is kept apart: a lighter picture, or the other scheme, gives their value back.
struct AppearanceBackgroundGroup: View {
    let page: AppearancePage
    @AppStorage(Preference.appearanceBackgroundImage) private var imageName
    @AppStorage(Preference.appearanceBackgroundBlur) private var blur
    @AppStorage(Preference.appearanceBackgroundVeil) private var veil
    @AppStorage(Preference.appearanceBackgroundSaturation) private var saturation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var picture: BackgroundPicture?
    /// Why the last image was refused, in words; gone with the next choice.
    @State private var problem: String?

    private var store: BackgroundImageStore { BackgroundImageStore(folder: currentCarrierFolder()) }

    var body: some View {
        let look = BackgroundLook(blur: blur, veil: veil, saturation: saturation, picture: picture, scheme: scheme, surfaces: theme.surfaces)
        let none = imageName == nil
        SettingsGroup(id: "background", title: page.background, footer: none == false && reduceTransparency ? page.backgroundHidden : nil) {
            SettingsTabRow(id: "image", title: page.backgroundImage.title, detail: page.backgroundImage.detail, first: true, problem: problem) {
                HStack(spacing: Tokens.Space.s8) {
                    Button(Copy.appearanceBackgroundChoose(), action: choose).buttonStyle(SecondaryCapsuleButtonStyle())
                    Button(Copy.appearanceBackgroundRemove(), action: remove).buttonStyle(SecondaryCapsuleButtonStyle()).disabled(none)
                }
            }
            SettingsTabRow(
                id: "blur", title: page.backgroundBlur.title,
                detail: look.minimumBlur > 0
                    ? Copy.appearanceBackgroundFloorBlur(detail: page.backgroundBlur.detail, points: Int(look.minimumBlur)) : page.backgroundBlur.detail
            ) {
                ValueSlider(
                    value: Binding(get: { look.shownBlur }, set: { blur = $0 }), range: look.blurSlider, step: BackgroundLook.blurStep,
                    shown: Copy.terminalLookPoints(points: String(Int(look.shownBlur))), name: page.backgroundBlur.title,
                    spoken: Copy.terminalLookPointsSpoken(points: String(Int(look.shownBlur)))
                )
                .frame(width: settingsSliderWidth).disabled(none)
            }
            SettingsTabRow(
                id: "veil", title: page.backgroundVeil.title,
                detail: look.veilFloor > 0
                    ? Copy.appearanceBackgroundFloorVeil(detail: page.backgroundVeil.detail, percent: percent(look.veilFloor)) : page.backgroundVeil.detail
            ) {
                ValueSlider(
                    value: Binding(get: { look.shownVeil }, set: { veil = $0 }), range: look.veilSlider, step: BackgroundLook.veilStep,
                    shown: Copy.terminalLookPercent(percent: String(percent(look.shownVeil))), name: page.backgroundVeil.title,
                    spoken: Copy.terminalPercentValue(percent: percent(look.shownVeil))
                )
                .frame(width: settingsSliderWidth).disabled(none)
            }
            SettingsTabRow(id: "saturation", title: page.backgroundSaturation.title, detail: page.backgroundSaturation.detail) {
                ValueSlider(
                    value: Binding(get: { look.saturation }, set: { saturation = $0 }), range: BackgroundLook.saturationRange, step: BackgroundLook.saturationStep,
                    shown: Copy.terminalLookPercent(percent: String(percent(look.saturation))), name: page.backgroundSaturation.title,
                    spoken: Copy.terminalPercentValue(percent: percent(look.saturation))
                )
                .frame(width: settingsSliderWidth).disabled(none)
            }
        }
        .task(id: imageName) { picture = await BackgroundPicture.load(named: imageName, in: store) }
    }

    private func percent(_ fraction: Double) -> Int { Int((fraction * 100).rounded()) }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        panel.prompt = Copy.projectsChoose()
        panel.message = Copy.appearanceBackgroundChooseMessage()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let (store, previous) = (store, imageName)
        Task {
            do {
                // reading and reducing a large picture takes a moment: not on the main thread
                imageName = try await Task.detached { try store.save(from: url, replacing: previous) }.value
                problem = nil
            } catch let error as BackgroundImageError {
                // `storageFailed` was logged where it happened; the others are the person's file
                problem = error.words()
            } catch {
                NSLog("Carrier: the background image could not be chosen: %@", String(describing: error))
                problem = Copy.appearanceBackgroundNotSaved(reason: error.localizedDescription)
            }
        }
    }

    private func remove() {
        store.delete(imageName)
        imageName = nil
        problem = nil
    }
}
