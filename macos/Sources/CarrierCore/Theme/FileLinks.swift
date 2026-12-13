import Foundation
import UniformTypeIdentifiers

/// What ⌘-click, and a click on a file outside the session's folder, does with a file on this Mac (`fileLinkAction`).
public enum FileClick: Equatable {
    /// Select it in Finder: the default, and all that is done to anything that could run.
    case reveal
    /// Open it: a folder in Finder, a file in the app the Mac has for it.
    case open
}

/// A click shows the file in Finder and ⌘-click opens it, but only what cannot run: a folder, and a file that is text, an image, a document, a
/// recording or data. Anything else (an app, a script, an installer, an archive) is shown in Finder whatever the click, since the agent wrote the name.
public func fileClick(_ url: URL, command: Bool) -> FileClick {
    guard command else { return .reveal }
    let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .contentTypeKey, .isExecutableKey])
    if values?.isPackage == true { return .reveal }
    if values?.isDirectory == true { return .open }
    guard values?.isExecutable != true, let type = values?.contentType else { return .reveal }
    let safe: [UTType] = [.text, .image, .pdf, .audiovisualContent, .json, .xml, .spreadsheet, .presentation]
    return safe.contains { type.conforms(to: $0) } && type.conforms(to: .executable) == false && type.conforms(to: .script) == false ? .open : .reveal
}
