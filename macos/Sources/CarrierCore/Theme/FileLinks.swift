import Foundation
import UniformTypeIdentifiers

/// Where a path an agent wrote is on this Mac: absolute, under `~`, or relative to the folder the session works from. Nil when there is no
/// such file or folder (or the session is of another host), so a name that only looks like one (a file the agent has not made, one of another machine) is no link.
public func resolvedFile(_ path: String, in folder: String?, host: String = ServerChoice.thisMacID, home: String = NSHomeDirectory(), exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> URL? {
    // a path of another host is not on this Mac's disk, whatever is there
    guard host == ServerChoice.thisMacID else { return nil }
    var text = path
    // `file.swift:42` is the file
    if let colon = text.firstIndex(of: ":"), text[text.index(after: colon)...].allSatisfy({ $0.isNumber || $0 == ":" || $0 == "-" }) { text = String(text[..<colon]) }
    guard text.isEmpty == false else { return nil }
    let full: String
    if text == "~" || text.hasPrefix("~/") {
        full = home + text.dropFirst()
    } else if text.hasPrefix("/") {
        full = text
    } else if let folder, folder.hasPrefix("/") {
        full = folder + "/" + text
    } else {
        return nil
    }
    let url = URL(fileURLWithPath: full).standardizedFileURL
    return exists(url.path) ? url : nil
}

/// What a click on a file the agent named does.
public enum FileClick: Equatable {
    /// Select it in Finder: the default, and all that is done to anything that could run.
    case reveal
    /// Open it: a folder in Finder, a file in the app the Mac has for it.
    case open
}

/// A plain click shows the file in Finder and ⌘-click opens it, but only what cannot run: a folder, and a file that is text, an image, a document, a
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
