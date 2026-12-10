import Foundation

// The words of step 3 of the first-run flow: what each row says of its tool and of its state. The rows (`OnboardingToolRow`) hold data; the language is here, so a view draws
// what it is given and a test asserts both languages.

/// What a row says next to its name: where the tool is and which version, and whether it is signed in; or why it is not ready. Empty while it is being looked at.
public func onboardingToolDetail(_ row: OnboardingToolRow, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch row.status {
    case .checking, .serverUnavailable:
        return ""
    case .notSignedIn:
        return Copy.onboardingDetailNotSignedIn(bundle: bundle, locale: locale)
    case .tooOld(let version):
        return Copy.onboardingDetailNodeTooOld(version: version, minimum: nodeMinimumMajor, bundle: bundle, locale: locale)
    case .missing:
        switch row.id {
        case .node: return Copy.onboardingDetailNodeNeeded(minimum: nodeMinimumMajor, bundle: bundle, locale: locale)
        case .git: return Copy.onboardingDetailGitNeeded(bundle: bundle, locale: locale)
        case .gh: return Copy.onboardingDetailGhOptional(bundle: bundle, locale: locale)
        case .claude, .codex, .agy: return Copy.onboardingDetailNotFound(bundle: bundle, locale: locale)
        }
    case .ready(let detail):
        // an agent's path is a long folder of its package manager and says little; a program's own path is what tells which one was found
        let what: String?
        if row.id.isAgent {
            what = detail.version ?? detail.path
        } else if let path = detail.path, let version = detail.version {
            what = Copy.onboardingDetailPathVersion(path: path, version: version, bundle: bundle, locale: locale)
        } else {
            what = detail.path ?? detail.version
        }
        switch (what, detail.signedIn) {
        case (let what?, true?): return Copy.onboardingDetailWhatSignedIn(what: what, bundle: bundle, locale: locale)
        case (nil, true?): return Copy.onboardingDetailSignedIn(bundle: bundle, locale: locale)
        case (let what?, _): return what
        case (nil, _): return ""
        }
    }
}

/// The word of a row's state, at its right; nil while it is being looked at (the view shows a spinner).
public func onboardingToolStateWord(_ status: OnboardingToolStatus, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch status {
    case .checking: nil
    case .ready: Copy.onboardingToolState(which: .ready, bundle: bundle, locale: locale)
    case .notSignedIn: Copy.onboardingToolState(which: .signedOut, bundle: bundle, locale: locale)
    case .missing: Copy.onboardingToolState(which: .missing, bundle: bundle, locale: locale)
    case .tooOld: Copy.onboardingToolState(which: .tooOld, bundle: bundle, locale: locale)
    case .serverUnavailable: Copy.onboardingToolState(which: .serverUnavailable, bundle: bundle, locale: locale)
    }
}

/// The name a row goes by.
public func onboardingToolTitle(_ id: OnboardingToolID, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let which: Copy.OnboardingToolName = switch id {
    case .claude: .claude
    case .codex: .codex
    case .agy: .agy
    case .node: .node
    case .git: .git
    case .gh: .gh
    }
    return Copy.onboardingToolName(which: which, bundle: bundle, locale: locale)
}
