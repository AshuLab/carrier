import AppKit
import CarrierCore
@testable import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

@MainActor @Test(arguments: [IconSet.tabler, .lucide])
func everyIconOfAnSVGSetComesAsATemplateImageWithASizeAtEveryWeight(set: IconSet) {
    for icon in AppIcon.allCases {
        for weight in [IconWeight.range.lowerBound, IconWeight.range.upperBound] {
            let image = IconImages.image(icon, set: set, weight: weight)
            #expect(image?.isTemplate == true && (image?.size.width ?? 0) > 0, Comment(rawValue: "\(set) \(icon) at \(weight)"))
        }
    }
}

@MainActor @Test(arguments: IconSet.allCases)
func theImageForAppKitIsNeverEmptyAndATemplateInEverySetAtEveryWeight(set: IconSet) {
    for icon in AppIcon.allCases {
        for (weight, bold) in [(IconWeight.range.lowerBound, false), (IconWeight.defaultWeight, true), (IconWeight.range.upperBound, false)] {
            let image = IconImages.image(icon, set: set, weight: weight, bold: bold)
            #expect(image.size.width > 0 && image.size.height > 0 && image.isTemplate, Comment(rawValue: "\(set) \(icon) at \(weight)"))
        }
    }
}

@Test func theSymbolWeightFollowsTheStrokeWeightInSevenSteps() {
    #expect(Font.Weight(strokeWeight: IconWeight.defaultWeight) == .regular)
    #expect(Font.Weight(strokeWeight: IconWeight.range.lowerBound) == .thin && Font.Weight(strokeWeight: IconWeight.range.upperBound) == .heavy)
    #expect(NSFont.Weight(strokeWeight: IconWeight.defaultWeight) == .regular)
}
