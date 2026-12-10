import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CarrierCore

@Suite struct BackgroundPresetTests {
    @Test func thereAreTwelveSixDarkThenSixLightWithUniqueIds() {
        let all = BackgroundPreset.all
        #expect(all.count == 12)
        #expect(all.prefix(6).allSatisfy { $0.tone == .dark } && all.suffix(6).allSatisfy { $0.tone == .light })
        #expect(Set(all.map(\.id)).count == 12)
    }

    @Test func aPresetIsFoundByItsIdAndNothingElseIs() {
        #expect(BackgroundPreset.preset(id: "ember")?.tone == .dark)
        #expect(BackgroundPreset.preset(id: "sand")?.tone == .light)
        #expect(BackgroundPreset.preset(id: "nope") == nil)
    }

    @Test func everyPresetIsABundledJPEGOf2560By1600() throws {
        for preset in BackgroundPreset.all {
            let url = try #require(preset.url, "\(preset.id) is not in the bundle")
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil), "\(preset.id) does not decode")
            #expect(image.width == 2560 && image.height == 1600, "\(preset.id) is \(image.width) x \(image.height)")
        }
    }

    @Test func everyPresetPassesThroughTheStore() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-presets-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = BackgroundImageStore(directory: folder)
        for preset in BackgroundPreset.all {
            let name = try store.save(from: #require(preset.url))
            #expect(store.fileURL(for: name) != nil, "\(preset.id) was not kept")
        }
    }
}

// `BackgroundPicture.load` keeps one picture for the whole process: the tests that load pictures are one serialized suite (`BackgroundPictureTests`), or another test's load would replace the one the other expects to find kept.
extension BackgroundPictureTests {
    @Test func theVeilFloorOfEveryPresetIsFiniteAndLeavesRoomForTheSlider() async throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-presets-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = BackgroundImageStore(directory: folder)
        for preset in BackgroundPreset.all {
            let name = try store.save(from: #require(preset.url))
            let picture = try #require(await BackgroundPicture.load(named: name, in: store), "\(preset.id) does not load")
            let legibility = try #require(picture.legibility, "\(preset.id) was not measured")
            for scheme in [ThemeScheme.dark, .light] {
                let window = BackgroundLook.opaqueWindow(themeSurfaces(.carrier, scheme: scheme, translucent: false), scheme: scheme)
                let look = BackgroundLook(blur: 0, veil: 0, saturation: 1, legibility: legibility, scheme: scheme, window: window)
                #expect(look.veilFloor.isFinite && look.veilFloor <= 0.9, "\(preset.id) in \(scheme): floor \(look.veilFloor)")
            }
        }
    }
}
