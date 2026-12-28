import Foundation

// The models of the audio core, fixed like the other recognizers' (src/audio/models/catalog.ts); `AudioContractTests` fails when the two differ.

public enum AudioCatalog {
    public struct Voice: Equatable, Sendable {
        public let id: String
        public let name: String
        public let female: Bool
        /// What it is like, as the core names it.
        public let trait: String
    }

    private static let european: Set<String> = [
        "bg", "hr", "cs", "da", "nl", "en", "et", "fi", "fr", "de", "el", "hu", "it", "lv", "lt", "mt", "pl", "pt", "ro", "sk", "sl", "es", "sv", "ru", "uk",
    ]

    public static let hearing: [SpeechModel] = [
        entry("parakeet-ultra", "Parakeet Ultra", 671_607_441, european, .chunked, "CC-BY-4.0", "moondream/parakeet-ultra"),
        entry("parakeet-tdt-v3", "Parakeet TDT v3", 671_607_391, european, .chunked, "CC-BY-4.0", "nvidia/parakeet-tdt-0.6b-v3"),
        entry(
            "whisper-turbo", "Whisper large v3 turbo", 1_036_613_791, european.union(["ar", "ca", "gl", "he", "hi", "id", "ja", "ko", "no", "tr", "vi", "zh"]), .atTheEnd, "MIT",
            "openai/whisper-large-v3-turbo"),
    ]

    /// The ones fast enough to answer in a call.
    public static let callHearing: [SpeechModel] = Array(hearing.prefix(2))

    public static let speakingID = "supertonic-3"
    public static let speakingName = "Supertonic 3"
    public static let speakingBytes: Int64 = 145_295_768
    public static let speakingLicence = "OpenRAIL-M"
    public static let speakingCard = URL(string: "https://huggingface.co/Supertone/supertonic-3")!
    public static let voices = [
        Voice(id: "f1", name: "Sarah", female: true, trait: "mellow"),
        Voice(id: "f2", name: "Lily", female: true, trait: "playful"),
        Voice(id: "f3", name: "Jessica", female: true, trait: "announcer"),
        Voice(id: "f4", name: "Olivia", female: true, trait: "confident"),
        Voice(id: "f5", name: "Emily", female: true, trait: "gentle"),
        Voice(id: "m1", name: "Alex", female: false, trait: "dynamic"),
        Voice(id: "m2", name: "James", female: false, trait: "deep"),
        Voice(id: "m3", name: "Robert", female: false, trait: "polished"),
        Voice(id: "m4", name: "Sam", female: false, trait: "youthful"),
        Voice(id: "m5", name: "Daniel", female: false, trait: "gentle"),
    ]

    /// The name the core knows a model of the app's list by.
    public static func coreID(_ model: SpeechModel) -> String { String(model.id.dropFirst("carrier.".count)) }

    /// Whether a model is whole in the core's folder, read from the disk with no core running: one that hears needs the speech detector too.
    public static func isThere(_ coreID: String, hears: Bool, in models: URL) -> Bool {
        (hears ? [coreID, "silero-vad"] : [coreID]).allSatisfy { FileManager.default.fileExists(atPath: models.appending(path: "\($0)/complete").path) }
    }

    private static func entry(_ id: String, _ name: String, _ bytes: Int64, _ languages: Set<String>, _ partial: PartialText, _ licence: String, _ card: String) -> SpeechModel {
        SpeechModel(
            id: "carrier.\(id)", recognizer: .carrier, name: name, bytes: bytes, languages: languages, detectsLanguage: true, partial: partial, licence: licence,
            card: URL(string: "https://huggingface.co/\(card)")!)
    }
}
