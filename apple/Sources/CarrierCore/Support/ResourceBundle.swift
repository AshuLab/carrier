import Foundation

/// CarrierCore's resource bundle (the file and provider icons). SwiftPM's `Bundle.module` looks next to the `.app`, not in
/// `Contents/Resources` where `build-app.sh` puts it, and it traps when it finds nothing, so the packaged app crashed on
/// the first icon. Look in `Contents/Resources` first; `Bundle.module` stays the answer for `swift run` and the tests.
let carrierResources: Bundle = {
    let main = Bundle.main
    // the Mac's extension (`Contents/PlugIns/FleetActivity.appex`) has a copy of its own, with the words and the mark only; the iPhone's (`Carrier.app/PlugIns/Share.appex`) has none and reads the app's
    let app = main.bundleURL.pathExtension == "appex" ? main.bundleURL.deletingLastPathComponent().deletingLastPathComponent() : nil
    for folder in [main.resourceURL, app].compactMap({ $0 }) {
        if let bundle = Bundle(url: folder.appendingPathComponent("Apple_CarrierCore.bundle")) { return bundle }
    }
    return Bundle.module
}()
