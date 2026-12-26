import AppKit
import CarrierCore
import SwiftUI
import Testing
@testable import Carrier

@MainActor @Observable private final class Room { var width: CGFloat = 340; var taken: CGFloat = 0 }

private struct FaceInRoom: View {
    let room: Room
    var body: some View {
        CallFace(active: true, phase: .speaking, answeredAt: Date(), muted: false, sound: { _ in VoiceSound() })
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room.taken = $0 }
            .frame(width: room.width).frame(width: 400, height: 60)
    }
}

/// Without the words the floating control is narrower: what is in it goes down with it.
@Test @MainActor func theCallsFaceGetsNarrowerWithItsRoom() async throws {
    let room = Room()
    let host = NSHostingView(rootView: FaceInRoom(room: room))
    host.frame = CGRect(x: 0, y: 0, width: 400, height: 60)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.close() }
    func settles(at width: CGFloat) async throws -> Bool {
        for _ in 0..<100 {
            host.layoutSubtreeIfNeeded()
            if room.taken == width { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return false
    }
    #expect(try await settles(at: 340))
    room.width = 236
    #expect(try await settles(at: 236), "it stayed at \(room.taken)")
}
