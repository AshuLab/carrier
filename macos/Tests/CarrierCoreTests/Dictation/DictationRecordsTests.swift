import Foundation
import Testing
@testable import CarrierCore

private func folder() -> String { NSTemporaryDirectory() + "carrier-dictation-records-\(UUID().uuidString)" }

/// A history opened again from `folder`, once its file is read.
@MainActor private func reopened(_ folder: String, keep: Bool = true, calendar: Calendar = .current) async -> DictationRecords {
    let records = DictationRecords(carrierFolder: folder, keep: { keep }, calendar: calendar)
    await records.load()
    return records
}

private func entry(
    _ text: String, at seconds: TimeInterval = 0, outcome: DictationOutcome = .pasted, destination: String = "Notes", cleaned: String? = nil
) -> DictationEntry {
    DictationEntry(
        started: Date(timeIntervalSince1970: 1_700_000_000 + seconds), text: text, cleaned: cleaned, model: "Apple", transcription: 0.4, audio: 6,
        destination: destination, outcome: outcome)
}

@MainActor @Test func aTextWithNewlinesAndQuotesStaysOneLineAndComesBackTheSame() async {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = DictationRecords(carrierFolder: folder, keep: { true })
    let odd = entry("dijo \"hola\"\nluego / adiós", cleaned: "Dijo \"hola\".")
    records.record(odd)
    let reread = await reopened(folder)
    #expect(reread.entries == [odd])
}

@MainActor @Test func withTheSwitchOffNothingNewIsRecordedAndWhatThereIsStays() async {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    nonisolated(unsafe) var keep = true
    let records = DictationRecords(carrierFolder: folder, keep: { keep })
    let kept = entry("hola")
    records.record(kept)
    keep = false
    #expect(records.record(entry("adiós", at: 5)) == false)
    #expect(records.entries == [kept])
    let reread = await reopened(folder, keep: false)
    #expect(reread.entries == [kept])
    // a delete is the person's own, so it works with the switch off too
    await records.delete(kept.id)
    let rereadOff = await reopened(folder, keep: false)
    #expect(records.entries.isEmpty && rereadOff.entries.isEmpty)
}

@MainActor @Test func deletingAnEntryRemovesOnlyThatOneFromTheListAndTheFile() async throws {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = DictationRecords(carrierFolder: folder, keep: { true })
    let (a, b, c) = (entry("uno", at: 0), entry("dos", at: 10), entry("tres", at: 20))
    [a, b, c].forEach { records.record($0) }
    await records.delete(b.id)
    await records.delete(UUID())
    #expect(records.entries == [c, a])
    #expect(try FileManager.default.attributesOfItem(atPath: records.path)[.posixPermissions] as? Int == 0o600)
    let reread = await reopened(folder)
    #expect(reread.entries == [c, a])
    records.record(entry("cuatro", at: 30))
    let rereadLast = await reopened(folder)
    #expect(rereadLast.entries.map(\.text) == ["cuatro", "tres", "uno"])
}

@MainActor @Test func aLineThatDoesNotReadIsLeftOutAndTheRestLoads() async throws {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = DictationRecords(carrierFolder: folder, keep: { true })
    let good = entry("hola")
    records.record(good)
    let handle = try #require(FileHandle(forWritingAtPath: records.path))
    try handle.seekToEnd()
    try handle.write(contentsOf: Data("{\"id\":\"cut here".utf8))
    try handle.close()
    let reread = await reopened(folder)
    #expect(reread.entries == [good])
}

@Test func theSearchLooksAtTheTextTheCleanedTextAndTheDestinationInAnyCaseAndTheFilterAtTheOutcome() {
    let all = [
        entry("Revisa el PRESUPUESTO", at: 0, destination: "Notes"),
        entry("hola", at: 1, outcome: .copied, destination: DictationEntry.widgetOnly, cleaned: "Hola, presupuesto."),
        entry("adiós", at: 2, outcome: .cancelled, destination: "Slack"),
        entry("fallo", at: 3, outcome: .failed, destination: "Slack"),
    ]
    #expect(dictationEntries(all, matching: "", outcome: nil) == all)
    #expect(dictationEntries(all, matching: " presupuesto ", outcome: nil).map(\.text) == ["Revisa el PRESUPUESTO", "hola"])
    #expect(dictationEntries(all, matching: "slack", outcome: nil).map(\.text) == ["adiós", "fallo"])
    #expect(dictationEntries(all, matching: "widget", outcome: nil).map(\.text) == ["hola"])
    #expect(dictationEntries(all, matching: "slack", outcome: .failed).map(\.text) == ["fallo"])
    #expect(dictationEntries(all, matching: "", outcome: .pasted).map(\.text) == ["Revisa el PRESUPUESTO"])
    #expect(dictationEntries(all, matching: "nada", outcome: nil).isEmpty)
}

@MainActor @Test func aMessageBoxEndsAsPastedWhenStoppedAndKeepsItsOtherEndings() {
    #expect(boxOutcome(.stopped) == .pasted && boxOutcome(.cancelled) == .cancelled && boxOutcome(.failed) == .failed)
}

@Test func theEntryOfACleanedTakeHasTheRawAndTheCleanedTextAndTheCleanupModelAndTime() {
    let take = DictationTake(
        owner: "box", started: Date(timeIntervalSince1970: 1), text: "um hola", model: "m", audio: 2, transcription: 0.5, ending: .stopped,
        cleaned: "Hola.", cleanupSeconds: 1.5)
    let entry = DictationEntry(take, outcome: .pasted, destination: DictationEntry.carrier, cleanupModel: "qwen")
    #expect(entry.text == "um hola" && entry.cleaned == "Hola." && entry.cleanupModel == "qwen" && entry.cleanupSeconds == 1.5 && entry.shown == "Hola.")
    // a take that was not cleaned has no cleanup model, whatever the preference says now
    let raw = DictationEntry(
        DictationTake(owner: "box", started: .now, text: "hola", model: "m", audio: 1, transcription: 0, ending: .stopped, cleaned: nil, cleanupSeconds: nil),
        outcome: .pasted, destination: DictationEntry.carrier, cleanupModel: "qwen")
    #expect(raw.cleaned == nil && raw.cleanupModel == nil)
}

// The audio of the history: a temporary folder and a clock the tests set.

private let day = 86_400.0
private let clip = AudioClip(samples: [0, 0.5, -0.5, 1], sampleRate: 16_000)

@MainActor private final class Clock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

@MainActor private func records(_ folder: String, _ clock: Clock, audio: Bool = true, days: Int = 30) -> DictationRecords {
    DictationRecords(carrierFolder: folder, keep: { true }, keepAudio: { audio }, audioDays: { days }, now: { clock.now })
}

@MainActor private func recordedAgo(_ days: Double, _ text: String, in records: DictationRecords, _ clock: Clock) -> DictationEntry {
    let old = DictationEntry(
        started: clock.now.addingTimeInterval(-days * day), text: text, model: "Apple", transcription: 0.4, audio: 1, destination: "Notes", outcome: .pasted)
    records.record(old, audio: clip)
    return old
}

@MainActor @Test func withKeepAudioOnADictationSavesItsAudioAsAFileNextToTheHistoryAndAfterARelaunchItIsStillThere() throws {
    let folder = folder(), clock = Clock()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = records(folder, clock)
    let saved = recordedAgo(0, "hola", in: records, clock)
    let url = try #require(records.audioURL(of: saved.id))
    #expect(url.path == folder + "/app/state/audio/\(saved.id.uuidString).wav")
    #expect(try Data(contentsOf: url) == wavData(clip))
    #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
    #expect(records.audioBytes == wavData(clip).count && records.audioIDs == [saved.id])
    #expect(DictationRecords(carrierFolder: folder, keep: { true }).audioIDs == [saved.id])
}

@MainActor @Test func deleteAllAudioDeletesEveryFileAndKeepsEveryTranscript() async {
    let folder = folder(), clock = Clock()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = records(folder, clock)
    let kept = [recordedAgo(0, "uno", in: records, clock), recordedAgo(2, "dos", in: records, clock)]
    records.deleteAllAudio()
    #expect(records.audioIDs.isEmpty && records.audioBytes == 0)
    #expect(((try? FileManager.default.contentsOfDirectory(atPath: folder + "/app/state/audio")) ?? []).isEmpty)
    #expect(Set(records.entries.map(\.id)) == Set(kept.map(\.id)))
    let reread = await reopened(folder)
    #expect(reread.entries.count == 2)
}

@MainActor @Test func deletingAnEntryDeletesItsAudioAndOnlyItsAudio() async {
    let folder = folder(), clock = Clock()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = records(folder, clock)
    let (gone, stays) = (recordedAgo(0, "uno", in: records, clock), recordedAgo(1, "dos", in: records, clock))
    await records.delete(gone.id)
    #expect(records.audioIDs == [stays.id] && records.audioURL(of: gone.id) == nil)
    #expect(FileManager.default.fileExists(atPath: folder + "/app/state/audio/\(gone.id.uuidString).wav") == false)
}

@Test func theWavFileHasTheHeaderOfASixteenBitMonoClipAndItsSamples() {
    let data = wavData(clip)
    #expect(data.count == 44 + 8 && String(decoding: data.prefix(4), as: UTF8.self) == "RIFF" && String(decoding: data[8..<12], as: UTF8.self) == "WAVE")
    #expect(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 24, as: UInt32.self) } == 16_000)
    #expect(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 44 + 6, as: Int16.self) } == Int16.max)
    // a sample that is not a number is silence, not a crash
    #expect(wavData(AudioClip(samples: [.nan, .infinity], sampleRate: 8_000)).count == 48)
}

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

@MainActor @Test func aCancelledFailedOrEmptyDictationIsNotCounted() {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = DictationRecords(carrierFolder: folder, keep: { true }, calendar: utc)
    records.record(entry("uno", outcome: .cancelled))
    records.record(entry("dos", outcome: .failed))
    records.record(entry("  ", outcome: .pasted))
    #expect(records.counts.isEmpty && FileManager.default.fileExists(atPath: records.statisticsPath) == false)
}

@MainActor @Test func resetStatisticsDeletesTheCountersAndLeavesTheHistory() async {
    let folder = folder()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let records = DictationRecords(carrierFolder: folder, keep: { true }, calendar: utc)
    records.record(entry("uno dos"))
    records.resetStatistics()
    #expect(records.counts.isEmpty && records.entries.count == 1)
    #expect(DictationRecords(carrierFolder: folder, keep: { true }, calendar: utc).counts.isEmpty)
    let reread = await reopened(folder, calendar: utc)
    #expect(reread.entries.count == 1)
}

// MARK: the work of grouping

/// Noon of 15 November 2026, UTC: a day's dictations a second apart do not cross midnight.
private let noon = Date(timeIntervalSince1970: 1_794_744_000)

@Test func theHistoryCountsWhatMatchesNotWhatItDraws() {
    // the fixture's destination is "Slack" or Carrier, so "slack" matches two of every three entries
    let entries = longDictationEntries(count: 600, perDay: 600, newest: noon)
    let found = dictationHistory(entries, matching: "slack", outcome: nil, limit: dictationHistoryPage, calendar: utc)
    let matching = dictationEntries(entries, matching: "slack", outcome: nil)
    #expect(matching.count == 400 && found.matched == 400)
    #expect(found.days.flatMap(\.entries) == Array(matching.prefix(dictationHistoryPage)))
}

// MARK: loading the history off the main thread

/// A history of `count` dictations on disk, in `folder`, newest first as `entries` lists them.
@MainActor private func writtenHistory(_ folder: String, count: Int) -> [DictationEntry] {
    let writer = DictationRecords(carrierFolder: folder, keep: { true })
    let all = (0..<count).map { entry("dictado \($0) uno", at: Double($0) * 10) }
    all.forEach { writer.record($0) }
    return all.reversed()
}

@MainActor @Test func theAudioSweepBeforeTheLoadReadsTheAgesInTheFileAndDeletesNothingElse() async {
    let folder = folder(), clock = Clock()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let before = records(folder, clock, days: 30)
    let (recent, old) = (recordedAgo(5, "reciente", in: before, clock), recordedAgo(40, "viejo", in: before, clock))
    let relaunched = records(folder, clock, days: 30)
    #expect(relaunched.entries.isEmpty && relaunched.audioIDs == [recent.id, old.id])
    await relaunched.deleteOldAudio()
    #expect(relaunched.audioIDs == [recent.id] && Set(relaunched.entries.map(\.id)) == [recent.id, old.id])
}

@MainActor @Test func aSweepWithNoLimitLeavesTheHistoryUnread() async {
    let folder = folder(), clock = Clock()
    defer { try? FileManager.default.removeItem(atPath: folder) }
    _ = recordedAgo(400, "viejo", in: records(folder, clock, days: 0), clock)
    let relaunched = records(folder, clock, days: 0)
    await relaunched.deleteOldAudio()
    #expect(relaunched.loaded == false && relaunched.audioIDs.count == 1)
}

