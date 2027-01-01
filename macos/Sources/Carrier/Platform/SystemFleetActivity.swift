import ActivityKit
import CarrierCore
import Foundation

/// The Fleet activity in the Dynamic Island or the menu bar (ActivityKit). What is asked runs in order and off the main thread, so a quit can wait for its end.
@available(macOS 27.3, *)
@MainActor final class SystemFleetActivity: FleetActivitySystem {
    private typealias Live = Activity<FleetActivityAttributes>

    var onLoss: @MainActor (FleetActivityLoss) -> Void = { _ in }
    var onAllowance: @MainActor (Bool) -> Void = { _ in }
    private let authorization = ActivityAuthorizationInfo()
    private var live: Live?
    private var watch: Task<Void, Never>?
    private var last: Task<Void, Never>?

    init() {
        let updates = authorization.activityEnablementUpdates
        Task { [weak self] in
            for await allowed in updates { self?.onAllowance(allowed) }
        }
    }

    func endLeftovers() {
        for left in Live.activities { then { await left.end(nil, dismissalPolicy: .immediate) } }
    }

    func start(_ activity: FleetActivity) -> FleetActivityStart {
        guard authorization.areActivitiesEnabled else { return .notAllowed }
        do {
            let started = try Live.request(attributes: FleetActivityAttributes(), content: content(activity))
            live = started
            watch = Task { [weak self] in
                for await state in started.activityStateUpdates where state == .ended || state == .dismissed {
                    if Task.isCancelled == false { self?.lost(started, state == .ended ? .ended : .dismissed) }
                    return
                }
            }
            return .started
        } catch ActivityAuthorizationError.visibility {
            return .needsWindow
        } catch ActivityAuthorizationError.denied {
            return .notAllowed
        } catch {
            return .refused((error as? ActivityAuthorizationError)?.failureReason ?? "\(error)")
        }
    }

    func update(_ activity: FleetActivity, opens: Bool) {
        guard let live else { return }
        let content = content(activity)
        let lead = activity.content.lead
        // an alert is what opens it, and macOS 27.3 plays its own tone with each, whatever sound it is given (docs/research/mac-live-activity-spike.md#also-seen)
        let alert = opens ? AlertConfiguration(title: "\(lead.step)", body: "\(lead.line)", sound: .default) : nil
        then { await live.update(content, alertConfiguration: alert) }
    }

    func end() {
        guard let live else { return }
        forget()
        then { await live.end(nil, dismissalPolicy: .immediate) }
    }

    /// At most a second: what does not end by then is ended by the next launch.
    func finish() {
        guard let last else { return }
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await last.value
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    private func lost(_ gone: Live, _ loss: FleetActivityLoss) {
        guard live?.id == gone.id else { return }
        forget()
        // one the system ended can stay in sight for hours
        then { await gone.end(nil, dismissalPolicy: .immediate) }
        onLoss(loss)
    }

    private func forget() {
        watch?.cancel()
        (watch, live) = (nil, nil)
    }

    private func content(_ activity: FleetActivity) -> ActivityContent<FleetActivityContent> { ActivityContent(state: activity.content, staleDate: activity.staleAt) }

    private func then(_ work: @escaping @Sendable () async -> Void) {
        let before = last
        last = Task.detached {
            await before?.value
            await work()
        }
    }
}
