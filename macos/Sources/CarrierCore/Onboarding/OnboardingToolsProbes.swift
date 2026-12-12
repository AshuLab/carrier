import Foundation

/// What the onboarding model asks of the machine and of This Mac's server; the app's own is `SystemOnboardingToolProbes`, tests give fakes.
public protocol OnboardingToolProbes {
    /// Starts This Mac's sessions service when it does not run; whether it answers.
    func startServer() async -> Bool
    /// The accounts and harnesses of This Mac's server (the Providers page's request).
    func providers() async throws -> HostProviders
    /// `node --version` through the node the app found; `.tooOld` below `nodeMinimumMajor`.
    func node() async -> OnboardingProgramAnswer
    func git() async -> OnboardingProgramAnswer
    func gh() async -> OnboardingProgramAnswer
}
