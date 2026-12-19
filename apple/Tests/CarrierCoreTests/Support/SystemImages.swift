import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Whether this system has the SF Symbol `name`: `NSImage` on the Mac, `UIImage` on the phone.
func hasSymbol(_ name: String) -> Bool {
    #if os(macOS)
    NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    #else
    UIImage(systemName: name) != nil
    #endif
}
