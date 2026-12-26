import AVFoundation
import CarrierCore
import Foundation
import Testing
@testable import Carrier

private let real = ProcessInfo.processInfo.environment["CARRIER_IT_CALL"] != nil

/// With the Mac's own devices, behind `CARRIER_IT_CALL`: it opens the microphone for a few seconds and keeps nothing.
@Suite(.serialized, .enabled(if: real)) struct AudioHardwareTests {
    private func clean() { for key in [Preference.audioInput.name, Preference.audioOutput.name] { UserDefaults.standard.removeObject(forKey: key) } }

    @Test func dictationHearsAMicrophonePickedByHand() async throws {
        defer { clean() }
        let devices = AudioHardware.read()
        print("DEVICES \(devices)")
        #expect(devices.system(.input) != nil && devices.system(.output) != nil)
        for device in devices.inputs {
            AppPreferences().store(AudioChoice(device).text, for: Preference.audioInput)
            let capture = MicrophoneCapture()
            let heard = Task { [stream = try capture.start()] in
                var count = 0
                for await buffer in stream { count += buffer.samples.count }
                return count
            }
            try await Task.sleep(for: .seconds(1.5))
            capture.stop()
            let count = await heard.value
            print("HEARD \(device.name): \(count) samples")
            #expect(count > 0)
        }
    }

    @Test func aCallGoesOnWhenTheSpeakerIsChanged() async throws {
        defer { clean() }
        let audio = CallAudio()
        let stream = try await audio.start()
        audio.gives = true
        let heard = Task { () -> [Date] in
            var moments: [Date] = []
            for await _ in stream { moments.append(Date()) }
            return moments
        }
        try await Task.sleep(for: .seconds(1.5))
        let devices = AudioHardware.read()
        // what a running engine makes for itself is not a device to pick
        #expect(devices.outputs.contains { $0.name.contains("Aggregate") } == false)
        let changes = devices.outputs.filter { $0.id != devices.systemOutput }
        var asked: [Date] = []
        for device in changes {
            asked.append(Date())
            AppPreferences().store(AudioChoice(device).text, for: Preference.audioOutput)
            try await Task.sleep(for: .seconds(3))
        }
        // one that is not connected leaves the system's
        asked.append(Date())
        AppPreferences().store("gone\nGone", for: Preference.audioOutput)
        try await Task.sleep(for: .seconds(3))
        audio.stop()
        let moments = await heard.value
        for (index, start) in asked.enumerated() {
            let end = index + 1 < asked.count ? asked[index + 1] : start.addingTimeInterval(2.8)
            let mine = moments.filter { $0 > start && $0 < end }
            let gap = zip([start] + mine, mine).map { $1.timeIntervalSince($0) }.max() ?? .infinity
            print("CHANGE \(index): \(mine.count) blocks, longest silence \(gap), first \(mine.first?.timeIntervalSince(start) ?? -1) last \(mine.last?.timeIntervalSince(start) ?? -1) at \(start.timeIntervalSince1970)")
            #expect(mine.count > 5 && gap < 2.5)
        }
    }
}
