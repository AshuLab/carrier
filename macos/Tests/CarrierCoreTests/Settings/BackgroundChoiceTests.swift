import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CarrierCore

private func temporaryFolder() throws -> URL {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-choice-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

private func writePicture(to url: URL) throws {
    let context = try #require(CGContext(
        data: nil, width: 40, height: 25, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 40, height: 25))
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
}

@Suite struct BackgroundChoiceTests {
    @Test func aFileOfTheirOwnAndRemoveClearThePreset() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let own = sources.appendingPathComponent("mine.png")
        try writePicture(to: own)

        let preset = try BackgroundChoice(image: nil, preset: nil).choosing(try #require(BackgroundPreset.preset(id: "dawn")), in: store)
        let mine = try preset.choosing(file: own, in: store)
        #expect(mine.preset == nil && mine.chosenPreset == nil && mine.image != preset.image)
        #expect(store.fileURL(for: preset.image) == nil && store.fileURL(for: mine.image) != nil)

        let removed = mine.removing(from: store)
        #expect(removed == BackgroundChoice(image: nil, preset: nil))
        #expect(store.fileURL(for: mine.image) == nil)
    }

    @Test func everyPresetHasACounterpartOfTheOtherToneAndThePairingIsAnInvolution() {
        for preset in BackgroundPreset.all {
            #expect(preset.counterpart.tone != preset.tone, "\(preset.id) pairs with its own tone")
            #expect(preset.counterpart.counterpart == preset, "\(preset.id) -> \(preset.counterpart.id) is not undone")
        }
        #expect(Set(BackgroundPreset.all.map(\.counterpart.id)).count == 12)
    }

    @Test func aPresetOfTheWrongToneBecomesItsCounterpartAndOtherBackgroundsStay() {
        let dusk = BackgroundChoice(image: "a.jpg", preset: "dusk")
        #expect(dusk.presetFollowing(.light)?.id == "rose")
        #expect(dusk.presetFollowing(.dark) == nil)
        #expect(BackgroundChoice(image: "a.jpg", preset: "rose").presetFollowing(.dark)?.id == "dusk")
        #expect(BackgroundChoice(image: "a.jpg", preset: "rose").presetFollowing(.light) == nil)
        // their own file, no background, a preset whose copy is gone, an id no preset has
        #expect(BackgroundChoice(image: "a.jpg", preset: nil).presetFollowing(.light) == nil)
        #expect(BackgroundChoice(image: nil, preset: nil).presetFollowing(.light) == nil)
        #expect(BackgroundChoice(image: nil, preset: "dusk").presetFollowing(.light) == nil)
        #expect(BackgroundChoice(image: "a.jpg", preset: "nope").presetFollowing(.light) == nil)
    }

    @Test func everyPresetHasANameAndTheGroupsHaveTheirs() {
        let names = ["Dusk", "Midnight", "Lagoon", "Moss", "Ember", "Graphite", "Mist", "Lavender", "Mint", "Sand", "Rose", "Dawn"]
        let nombres = ["Anochecer", "Noche", "Laguna", "Musgo", "Brasa", "Grafito", "Niebla", "Lavanda", "Menta", "Arena", "Rosa", "Alba"]
        #expect(BackgroundPreset.all.map { $0.name(bundle: english.bundle, locale: english.locale) } == names)
        #expect(BackgroundPreset.all.map { $0.name(bundle: spanish.bundle, locale: spanish.locale) } == nombres)
        #expect(Copy.appearanceBackgroundNone(bundle: english.bundle, locale: english.locale) == "No background")
        #expect(Copy.appearanceBackgroundNone(bundle: spanish.bundle, locale: spanish.locale) == "Sin fondo")
        #expect(Copy.appearanceBackgroundPresets(bundle: spanish.bundle, locale: spanish.locale).isEmpty == false)
        #expect(Copy.appearanceBackgroundPresetsDetail(bundle: spanish.bundle, locale: spanish.locale) != Copy.appearanceBackgroundPresetsDetail(bundle: english.bundle, locale: english.locale))
    }
}
