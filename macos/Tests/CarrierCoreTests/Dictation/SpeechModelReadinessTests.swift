import Foundation
import Testing
@testable import CarrierCore

private let start = Date(timeIntervalSince1970: 1_000_000)

private func step(
    dictation: Bool = true, keepReady: Bool = true, releaseAfter: Int = 15, loaded: Bool, idle minutes: Double = 0
) -> SpeechModelStep {
    speechModelStep(
        dictation: dictation, keepReady: keepReady, releaseAfter: releaseAfter, loaded: loaded, idleSince: start, now: start.addingTimeInterval(minutes * 60)
    )
}

private actor Counter {
    var value = 0
    func next() -> Int { value += 1; return value }
}

@Test func aSlotLoadsOneModelOnceAndAsksAgainOnlyAfterARelease() async throws {
    let slot = ModelSlot<Int>(), counter = Counter()
    try await slot.load("a") { await counter.next() }
    try await slot.load("a") { await counter.next() }
    #expect(slot.current?.id == "a" && slot.current?.model == 1)
    slot.release()
    #expect(slot.current == nil)
    try await slot.load("a") { await counter.next() }
    #expect(slot.current?.model == 2)
    try await slot.load("b") { await counter.next() }
    #expect(slot.current?.id == "b" && slot.current?.model == 3)
}

@Test func twoAsksForTheModelThatIsLoadingShareTheLoad() async throws {
    let slot = ModelSlot<Int>(), counter = Counter()
    let (gate, open) = AsyncStream<Void>.makeStream()
    let make: @Sendable () async -> Int = {
        for await _ in gate {}
        return await counter.next()
    }
    async let first: Void = slot.load("a", using: make)
    async let second: Void = slot.load("a", using: make)
    try await Task.sleep(for: .milliseconds(30))
    open.finish()
    try await first
    try await second
    #expect(await counter.value == 1 && slot.current?.model == 1)
}

