import AppKit
import CarrierCore
import CarrierUI
import Observation
import SwiftUI

/// The name of the sidebar's coordinate space: where a row is and where the Archive and the Snoozed are are all measured in it.
enum SidebarSpace { static let name = "sidebar" }

/// Where a row goes when it leaves the list: the section at the foot of the sidebar that takes it.
enum FootKind: Hashable { case archive, snoozed }

/// The sessions that fly to the Archive or to the Snoozed. A session the person archives or snoozes leaves the list at once (the lists are
/// data), so the row that was there cannot move; what flies is a copy of it, drawn over the sidebar from where the row was to the icon of
/// the section, while the real row only gives its height back. The sidebar's rows report where they are (`frames`) and the sections where
/// they are (`destinations`); neither is drawn from, so a scroll does not draw anything again.
@MainActor @Observable final class SessionFlights {
    struct Placed {
        let frame: CGRect
        let showsWorkspace: Bool
        /// The host the row said after its place, so its copy is drawn as the row was.
        var host: HostLabel?
    }

    struct Flight: Identifiable {
        let row: SessionRow
        let placed: Placed
        let selected: Bool
        let kind: FootKind
        /// The row has been let go: until then it is still in the list (hidden under its copy, which shrinks), so nothing under it moves.
        var released = false
        var id: SessionKey { row.key }
    }

    /// The copies in the air. The count of the section they go to waits for each to land.
    private(set) var flying: [Flight] = []
    /// Said when a row is let go, for the lists to be drawn again without it.
    @ObservationIgnored var onRelease: () -> Void = {}
    /// How many have landed in each section: its row takes the hit on each.
    private(set) var landed: [FootKind: Int] = [:]
    @ObservationIgnored var frames: [SessionKey: Placed] = [:]
    /// The center of each section's icon, nil while the section is not on screen (it is only there when it has something). It is read while a
    /// copy flies, and the copy follows it: the section may still be coming in when the copy leaves.
    var destinations: [FootKind: CGPoint] = [:]
    /// How long the section takes to come in, which the first copy waits for.
    static let sectionEntry: TimeInterval = 0.3
    /// The row shrinks to its icon where it stood (the list keeps it, hidden, so the hole stays), and then it is let go: the icon flies to
    /// the Archive (or the Snoozed) while the hole closes.
    static let shrink: TimeInterval = 0.22
    static let duration: TimeInterval = 0.42

    /// A row the person archived or snoozed, from the moment it is asked. Nothing flies when the row is not on screen (it was archived from
    /// the Home, say, and the list has no room for it) or with Reduce Motion on.
    func fly(_ row: SessionRow, to kind: FootKind, selected: Bool) {
        guard NSWorkspace.shared.accessibilityDisplayShouldReduceMotion == false,
              let placed = frames[row.key], flying.contains(where: { $0.id == row.key }) == false
        else { return }
        flying.append(Flight(row: row, placed: placed, selected: selected, kind: kind))
        Task {
            try? await Task.sleep(for: .seconds(Self.shrink))
            release(row.key)
            // a copy whose section never shows is let go all the same
            try? await Task.sleep(for: .seconds(Self.duration - 0.04))
            land(row.key)
        }
    }

    /// Whether the row is still in the list under its shrinking copy: it must be drawn as it was, not as archived.
    func holds(_ id: SessionKey) -> Bool { flying.first { $0.id == id }.map { $0.released == false } ?? false }

    /// How many are on their way to the section, which its count waits for: the ones still shrinking have not left the list yet.
    func arriving(_ kind: FootKind) -> Int { flying.filter { $0.released && $0.kind == kind }.count }

    private func release(_ id: SessionKey) {
        guard let index = flying.firstIndex(where: { $0.id == id }) else { return }
        flying[index].released = true
        onRelease()
    }

    /// The host refused: the row stays, and its copy must not go on. `leaving` is what the person archived and the host has not settled;
    /// a copy whose row is neither there nor listed archived by the host has no archive behind it.
    func cancelRefused(leaving: Set<SessionKey>, hostArchived: Set<SessionKey>) {
        flying.removeAll { $0.kind == .archive && leaving.contains($0.id) == false && hostArchived.contains($0.id) == false }
    }

    /// A snooze that stopped before its copy landed (its session began to work): the row stays in the list, and its copy must not go on.
    func cancelSnoozes(keeping ids: Set<SessionKey>) {
        flying.removeAll { $0.kind == .snoozed && ids.contains($0.id) == false }
    }

    private func land(_ id: SessionKey) {
        guard let flight = flying.first(where: { $0.id == id }) else { return }
        flying.removeAll { $0.id == id }
        landed[flight.kind, default: 0] += 1
    }
}

/// Over the sidebar, in its coordinate space: the copies of the rows that are on their way to the Archive or the Snoozed.
struct FlightsLayer: View {
    @Environment(SessionFlights.self) private var flights: SessionFlights?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let flights, flights.flying.isEmpty == false {
                // read only while something flies, so the sidebar is not drawn again each time a section moves
                ForEach(flights.flying) { FlyingRow(flight: $0, target: flights.destinations[$0.kind]) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A row on its way, in two moves. First it shrinks where it stood, its text going under the edge of the card as the card narrows to the
/// project's icon, while the list waits (so nothing crosses it). Then that icon, an opaque card with a shadow, flies to the Archive's icon
/// while the rows under the hole move up, and goes out only at the very end.
private struct FlyingRow: View {
    let flight: SessionFlights.Flight
    /// Where the section's icon is now; nil until the section is on screen, and the copy waits where the row was.
    let target: CGPoint?
    @State private var shrink: CGFloat = 0
    @State private var fly: CGFloat = 0
    @Environment(\.windowBackdrop) private var backdrop
    /// The icon's card: the project's icon (32 pt) with the row's padding around it.
    private static let tileWidth: CGFloat = 52, tileHeight: CGFloat = 56

    /// What the sidebar rests on, as the pinned header takes it: the window's color, or a material where the window is translucent (the window's color with Glass off).
    @ViewBuilder private var sidebarFill: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.control)
        if backdrop.blurs {
            Color.clear.glassSurface(material: .thinMaterial, flat: .clear, edge: false, in: shape)
        } else {
            shape.fill(Color(backdrop.color))
        }
    }

    var body: some View {
        let frame = flight.placed.frame
        let tile = CGSize(width: Self.tileWidth, height: min(Self.tileHeight, frame.height))
        let width = frame.width + (tile.width - frame.width) * shrink
        let height = frame.height + (tile.height - frame.height) * shrink
        SessionRowView(row: flight.row, showsWorkspace: flight.placed.showsWorkspace, host: flight.placed.host, roomy: true)
            .selectableSidebarRow(selected: flight.selected) {}
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            // the card narrows over the row, which keeps its size: what is past the edge is cut, icon last
            .frame(width: width, height: height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.control))
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.accentColor.opacity(0.3 * min(1, shrink * 2))))
            // opaque, in the sidebar's own color: the rows it crosses must not show through it
            .background { sidebarFill }
            .shadow(color: .black.opacity(0.4 * shrink), radius: 8, y: 3)
            .modifier(FlightPath(
                progress: fly, dx: (target?.x ?? frame.minX + tile.width / 2) - frame.minX - tile.width / 2,
                dy: (target?.y ?? frame.minY + tile.height / 2) - frame.minY - tile.height / 2
            ))
            .offset(x: frame.minX, y: frame.minY)
            .onAppear { withAnimation(.easeOut(duration: SessionFlights.shrink)) { shrink = 1 } }
            // it leaves once its row is let go and there is a section to go to
            .task(id: flight.released && target != nil) {
                guard flight.released, target != nil else { return }
                withAnimation(.timingCurve(0.45, 0, 0.2, 1, duration: SessionFlights.duration)) { fly = 1 }
            }
    }
}

/// The flight itself, from the progress alone, so it is one animation: the icon's card goes to the Archive's icon, shrinks to a third, and is
/// gone only in the last fifth of it (while it is over other rows it is whole).
private struct FlightPath: ViewModifier, Animatable {
    var progress: CGFloat
    let dx: CGFloat
    let dy: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 - 0.65 * progress)
            .offset(x: dx * progress, y: dy * progress)
            .opacity(1 - max(0, (progress - 0.8) / 0.2))
    }
}
