@testable import CarrierCore
import Testing
@testable import Carrier

@MainActor @Test(arguments: [1, 2])
func theDownloadAlertIsWideAndItsFirstButtonDoesNothing(_ count: Int) {
    let missing = [CallModels.Missing(name: "Parakeet Ultra", hears: true, bytes: 632_000_000), .init(name: "Kokoro", hears: false, bytes: 90_000_000)]
    let alert = callDownloadAlert(Array(missing.suffix(count)), .en)
    alert.layout()
    #expect(alert.window.frame.width >= CallDownloadList.width)
    #expect(alert.buttons.map(\.title) == [Copy.alertCancel(), Copy.callsDownloadConfirm()])
    #expect(alert.messageText == Copy.callsDownloadTitle(count: count))
}
