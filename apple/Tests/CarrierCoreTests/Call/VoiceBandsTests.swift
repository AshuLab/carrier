import CarrierCore
import Foundation
import Testing

private func tone(_ hertz: Double, _ level: Double, seconds: Double = 0.5) -> [Float] {
    (0..<Int(24_000 * seconds)).map { Float(level * sin(2 * .pi * hertz * Double($0) / 24_000)) }
}

@Test func aLowToneMovesTheFirstBandsAndAHighOneTheLast() {
    var (low, high) = (VoiceBands(sampleRate: 24_000), VoiceBands(sampleRate: 24_000))
    let (a, b) = (low.add(tone(200, 0.3)), high.add(tone(4000, 0.3)))
    #expect(a.count == 15 && a[0].count == VoiceBands.count)
    #expect(a.last!.prefix(3).max()! > 0.9 && a.last!.suffix(4).max()! < 0.3)
    #expect(b.last!.suffix(3).max()! > 0.9 && b.last!.prefix(4).max()! < 0.3)
}

@Test func theNoiseOfAQuietRoomIsNotDrawn() {
    var bands = VoiceBands(sampleRate: 24_000)
    #expect(bands.add(tone(300, 0.0005)).allSatisfy { $0.allSatisfy { $0 < 0.05 } })
}

@Test func aVoiceIsDrawnWhenItSoundsAndNotWhenItArrives() {
    var track = VoiceTrack()
    let start = Date()
    track.add([[Float](repeating: 0.2, count: 12), [Float](repeating: 0.8, count: 12)], from: start)
    #expect(track.at(start.addingTimeInterval(-0.01)) == VoiceTrack.silence)
    #expect(track.at(start.addingTimeInterval(0.001))[0] == 0.2)
    #expect(track.at(start.addingTimeInterval(0.04))[0] == 0.8)
    #expect(track.at(start.addingTimeInterval(1)) == VoiceTrack.silence)
}
