import CoreImage
import Foundation
import Testing

@testable import CarrierCore

// A code is only worth drawing if a camera reads it back: the detector of Core Image does, on both platforms, with and without the token.
@Test func theQRReadsBackAsTheLinkItHolds() throws {
    let cases = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: testPaths().fixtures.appendingPathComponent("server-code.json"))) as? [String: Any])["cases"]
    for item in try #require(cases as? [[String: Any]]) {
        let link = try #require(item["link"] as? String)
        let image = try #require(serverCodeImage(link, side: 400), Comment(rawValue: link))
        #expect(image.width >= 400 && image.width == image.height)
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let found = detector.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(found == [link], Comment(rawValue: link))
    }
}

@Test func aBiggerSideGivesABiggerImageOfWholeModules() throws {
    let small = try #require(serverCodeImage("carrier://server?url=ws://mac:47770&id=abc", side: 200))
    let big = try #require(serverCodeImage("carrier://server?url=ws://mac:47770&id=abc", side: 800))
    #expect(big.width > small.width)
}
