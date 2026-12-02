@testable import CarrierTerminal
import Testing

/// When the input panel shows and when the native editor has the keys.
struct InputStateTests {
    private func state(style: TerminalStyle = .carrier, expects: Bool = true, phase: CommandPhase = .input,
                       alt: Bool = false, exited: Bool = false, job: Bool = false) -> (panel: Bool, active: Bool) {
        TerminalSession.inputState(style: style, expectsPrompts: expects, phase: phase,
                                   isAltScreen: alt, hasExited: exited, hasForegroundJob: job)
    }

    @Test func atThePromptTheEditorHasTheKeys() {
        #expect(state() == (true, true))
        #expect(state(phase: .prompt) == (true, true))
    }

    @Test func whileACommandRunsThePanelStaysButTheKeysGoToTheProgram() {
        #expect(state(phase: .running) == (true, false))
        #expect(state(job: true) == (true, false))
    }

    @Test func aFullScreenProgramHidesThePanel() {
        #expect(state(phase: .running, alt: true) == (false, false))
    }

    @Test func aShellThatEndedHasNoPanel() {
        #expect(state(exited: true) == (false, false))
    }

    @Test func classicInputNeverShowsIt() {
        #expect(state(style: .classic) == (false, false))
    }

    @Test func withoutHooksThePanelWaitsForAReportedPrompt() {
        #expect(state(expects: false, phase: .unknown) == (false, false))
        #expect(state(expects: false, phase: .input) == (true, true))
        // With our hooks the panel is there from the start, so the grid does not resize when the first prompt lands.
        #expect(state(expects: true, phase: .unknown) == (true, false))
    }
}
