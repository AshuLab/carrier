import CarrierCore
import CarrierUI
import SwiftUI

/// Step 3: the mark arrives, and only then the rings spread, the words come and what the host has is counted. Only what the host said is shown.
struct ConnectedStep: View {
    let server: ServerRecord?
    @State private var projects: Int?
    @State private var landed = false
    @State private var counting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType

    private var connection: HostConnection? { server.flatMap { HostConnections.shared.connection(for: $0.id.uuidString) } }

    var body: some View {
        let summary = ConnectedSummary(connection?.sessions, offers: connection?.offers)
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    arrivingMark.padding(.top, min(118, proxy.size.height * 0.14))
                    VStack(spacing: 0) {
                        heading.rise(0, after: 1)
                        stats(summary).padding(.top, Tokens.Space.s24).rise(1, after: 1.1)
                        if let waiting = summary.waiting { card(waiting).padding(.top, Tokens.Space.s12).rise(2, after: 1.2) }
                    }
                    .onboardingColumn()
                    .padding(.top, 95)
                }
                .padding(.bottom, Tokens.Space.s8)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .task {
            if reduceMotion == false { try? await Task.sleep(for: .seconds(1.4)) }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { counting = true }
        }
        .task {
            // the connection was made a moment ago: asked again while it is not up
            for _ in 0..<5 where projects == nil && Task.isCancelled == false {
                projects = await connection?.projectCount()
                if projects == nil { try? await Task.sleep(for: .seconds(1)) }
            }
        }
    }

    /// Flies in from the right, over the wakes, with the rings behind it.
    private var arrivingMark: some View {
        AssemblingMark()
            .frame(width: 150, height: 150 * 243 / 498)
            .offset(x: landed || reduceMotion ? 0 : 420)
            .opacity(landed || reduceMotion ? 1 : 0)
            .onAppear { withAnimation(.timingCurve(0.16, 0.9, 0.2, 1, duration: 1)) { landed = true } }
            .frame(maxWidth: .infinity)
            .background { Rings().offset(y: -12) }
            .background { Wakes() }
    }

    private var heading: some View {
        VStack(spacing: Tokens.Space.s8) {
            Text(Copy.phoneConnectedTitle()).scaledFont(28, weight: .bold).accessibilityAddTraits(.isHeader)
            HStack(spacing: Tokens.Space.s6) {
                Glyph(.check, size: 17, bold: true).foregroundStyle(.green)
                Text(Copy.phoneConnectedReady(name: server?.name ?? "")).scaledFont(17).foregroundStyle(.secondary)
            }
            .opacity(server == nil ? 0 : 1)
            .accessibilityElement(children: .combine)
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder private func stats(_ summary: ConnectedSummary) -> some View {
        let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Tokens.Space.s8)) : AnyLayout(HStackLayout(spacing: Tokens.Space.s8))
        layout {
            if let sessions = summary.sessions { stat(sessions, Copy.phoneConnectedSessions(count: sessions)) }
            if let projects { stat(projects, Copy.phoneConnectedProjects(count: projects)) }
            if let agents = summary.agents { stat(agents, Copy.phoneConnectedAgents(count: agents)) }
        }
    }

    private func stat(_ number: Int, _ name: String) -> some View {
        VStack(spacing: 0) {
            Counter(value: counting ? Double(number) : 0)
            Text(name).scaledFont(13).foregroundStyle(.secondary)
        }
        .padding(.vertical, Tokens.Space.s12)
        .frame(maxWidth: .infinity)
        .onboardingCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(number) \(name)")
    }

    private func card(_ waiting: ConnectedSummary.Waiting) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(waiting.title).scaledFont(15, weight: .semibold).lineLimit(2)
                Text(waiting.detail).scaledFont(13).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Copy.sessionStatusNeedsYou()).scaledFont(13, weight: .bold).foregroundStyle(.black)
                .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s3)
                .background(Capsule().fill(Color.orange))
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s10)
        .frame(minHeight: 56)
        .onboardingCard()
        .accessibilityElement(children: .combine)
    }
}

/// A number that counts up to its value as it animates.
private struct Counter: View, Animatable {
    var value: Double

    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int(value.rounded()), format: .number).scaledFont(28, weight: .bold).monospacedDigit()
    }
}

/// Three blue rings that spread from the mark once it is there. Nothing with Reduce Motion.
private struct Rings: View {
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion == false {
            TimelineView(.animation) { timeline in
                ZStack {
                    ForEach(0..<3, id: \.self) { ring in
                        let age = timeline.date.timeIntervalSince(start) - 0.9 - Double(ring) * 0.8
                        let phase = age < 0 ? 0 : (age / 2.4).truncatingRemainder(dividingBy: 1)
                        let eased = 1 - (1 - phase) * (1 - phase)
                        Circle().stroke(Color.blue, lineWidth: 1.5)
                            .frame(width: 120, height: 120)
                            .scaleEffect(0.6 + 2 * eased)
                            .opacity(age < 0 ? 0 : 0.8 * (1 - eased))
                    }
                }
            }
            // drawn over its place, not making it: the rings are wider than the mark is tall
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
