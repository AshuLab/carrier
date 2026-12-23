import Foundation

/// What the app may keep of sessions on disk (ADR 0094): the sizes Settings offers, in MB, and the one it starts with.
public enum CacheLimit {
    #if os(macOS)
    public static let options = [500, 1000, 2000, 5000]
    public static let standard = 1000
    #else
    public static let options = [100, 200, 500]
    public static let standard = 200
    #endif

    /// The stored choice, or the standard one for a value that is not offered (0: none chosen).
    public static func chosen(_ stored: Int) -> Int { options.contains(stored) ? stored : standard }

    public static func bytes(in defaults: UserDefaults = .standard) -> Int { chosen(defaults.integer(forKey: Preference.storageCacheLimit.name)) * 1_000_000 }

    /// A size as it is shown: "16 MB", "1 GB".
    public static func words(bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
}
