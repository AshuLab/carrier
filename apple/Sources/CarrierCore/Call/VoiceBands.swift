import Accelerate
import Foundation

/// The spectrum of a voice as the call draws it: thirty times a second, how strong each of twelve bands is, from the low of the voice to the high, each from 0 to 1.
public struct VoiceBands {
    public static let count = 12
    public static let rate = 30.0
    /// Under the loudest of the last seconds, how far down a band still shows, in decibels.
    private static let range: Float = 36
    /// What counts as loud at the least, so the noise of a quiet room is not made big.
    private static let quietest: Float = -24

    private let hop: Int
    private let window: [Float]
    private let transform: vDSP.DiscreteFourierTransform<Float>
    private let bins: [Range<Int>]
    private var samples: [Float]
    private var fresh = 0
    private var loudest = quietest

    /// The rate has to be one of an audio device or a voice model (16, 24, 44.1 or 48 kHz).
    public init(sampleRate: Double) {
        let size = sampleRate > 30_000 ? 2048 : 1024
        hop = Int(sampleRate / Self.rate)
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
        // a power of two is always taken
        transform = try! vDSP.DiscreteFourierTransform(count: size, direction: .forward, transformType: .complexComplex, ofType: Float.self)
        let edges = (0...Self.count).map { 150 * pow(6000 / 150, Double($0) / Double(Self.count)) * Double(size) / sampleRate }
        bins = (0..<Self.count).map { Int(edges[$0])..<max(Int(edges[$0]) + 1, Int(edges[$0 + 1])) }
        samples = [Float](repeating: 0, count: size)
    }

    /// Takes audio; returns the bands of each thirtieth of a second in it.
    public mutating func add(_ new: [Float]) -> [[Float]] {
        var frames: [[Float]] = []
        var rest = new[...]
        while rest.isEmpty == false {
            let taken = rest.prefix(hop - fresh)
            rest = rest.dropFirst(taken.count)
            samples.removeFirst(taken.count)
            samples += taken
            fresh += taken.count
            if fresh == hop {
                fresh = 0
                frames.append(bands())
            }
        }
        return frames
    }

    private mutating func bands() -> [Float] {
        let (real, imaginary) = transform.transform(real: vDSP.multiply(samples, window), imaginary: [Float](repeating: 0, count: samples.count))
        let scale = 4 / Float(samples.count)
        let levels = bins.enumerated().map { index, range -> Float in
            let power = range.reduce(Float(0)) { max($0, real[$1] * real[$1] + imaginary[$1] * imaginary[$1]) } * scale * scale
            // a voice has less and less towards the high: lifted, so the far bars move too
            return 10 * log10(max(power, 1e-10)) + 15 * Float(index) / Float(Self.count - 1)
        }
        loudest = max(levels.max() ?? 0, loudest - 3 / Float(Self.rate), Self.quietest)
        return levels.map { min(1, max(0, 1 + ($0 - loudest) / Self.range)) }
    }
}

/// What sounds at one moment, and whether it is an agent's voice or the person's.
public struct VoiceSound: Sendable {
    public let bands: [Float]
    public let agent: Bool

    public init(bands: [Float] = VoiceTrack.silence, agent: Bool = false) { (self.bands, self.agent) = (bands, agent) }
}

/// The bands of a voice with the moment each one sounds, so the drawing goes with the ear though the audio comes in blocks.
public struct VoiceTrack: Sendable {
    public static let silence = [Float](repeating: 0, count: VoiceBands.count)
    private var frames: [(at: Date, bands: [Float])] = []

    public init() {}

    public mutating func add(_ new: [[Float]], from start: Date) {
        // what already sounded is not asked for again
        let old = Date().addingTimeInterval(-1)
        frames.removeAll { $0.at < old }
        frames += new.enumerated().map { (start.addingTimeInterval(Double($0.offset) / VoiceBands.rate), $0.element) }
    }

    public func at(_ now: Date) -> [Float] {
        guard let frame = frames.last(where: { $0.at <= now }), now.timeIntervalSince(frame.at) < 0.1 else { return Self.silence }
        return frame.bands
    }

    public mutating func clear() { frames = [] }
}
