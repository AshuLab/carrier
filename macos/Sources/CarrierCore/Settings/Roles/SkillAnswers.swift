import Foundation

// Whether a skill a role runs is installed, from the checks of `carrier doctor` (docs/macos/settings-carrier.md, "Skills"). The doctor checks each watched repo, so a role and skill has one check per repo;
// the screen shows one answer, the worst of them. The answer is about the global install: a skill that lives only inside a repo is not what is asked.

/// What the Skills group says under a stage's skill.
public enum SkillAnswer: Equatable {
    /// the doctor is running, or has not run yet
    case checking
    /// the doctor could not answer, or refused the config: nothing is shown as failed
    case unavailable
    /// the doctor answered and has no check of this role and skill (it was named after the doctor ran)
    case notChecked
    case found
    /// `note` is a Solve default that is not found: the doctor warns and the epic runs anyway, so it is never an error.
    case notFound(note: Bool)
    case cannotTell

    /// The mark beside the answer, as the repo checks draw theirs.
    public var mark: RepoCheckRow.Status {
        switch self {
        case .checking, .unavailable, .notChecked: .waiting
        case .found: .ok
        case .notFound(let note): note ? .warn : .fail
        case .cannotTell: .warn
        }
    }

    public func text(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let which: Copy.RolesSkillAnswer = switch self {
        case .checking: .checking
        case .unavailable: .unavailable
        case .notChecked: .notChecked
        case .found: .found
        case .notFound(let note): note ? .note : .notFound
        case .cannotTell: .cannotTell
        }
        return Copy.rolesSkillAnswer(which: which, bundle: bundle, locale: locale)
    }
}

extension RoleSlot {
    /// The role as the doctor's checks name it (`role` of a check): `lead` for the Lead reviewer, an extra reviewer's key.
    var doctorRole: String {
        switch self {
        case .author: "author"
        case .reviewer: "reviewer"
        case .lead: "lead"
        case .extra(let key): key
        }
    }
}

/// The answer for `skill` run by `role`, taken over every repo the doctor checked: not found in any repo reads as not found, otherwise cannot tell in any reads as cannot tell, otherwise found.
/// A not found that is an error in any repo is an error; it is a note only when every repo's is the Solve default's warning.
public func skillAnswer(_ doctor: DoctorState, role: RoleSlot, skill: String) -> SkillAnswer {
    switch doctor {
    case .idle, .running: return .checking
    case .unknown, .refused: return .unavailable
    case .checks(let all):
        let mine = all.filter { $0.role == role.doctorRole && $0.skill == skill }
        guard mine.isEmpty == false else { return .notChecked }
        let missing = mine.filter { $0.status == .fail || $0.detailCode == "doctor.skillNotFoundDefault" }
        if missing.isEmpty == false { return .notFound(note: missing.allSatisfy { $0.status != .fail }) }
        return mine.allSatisfy { $0.status == .ok } ? .found : .cannotTell
    }
}

extension RoleRow {
    /// The answer under a stage's skill; nil where there is nothing to say: a publish skill that is none, a role that is not in the file (a Lead reviewer that is off, a reviewer being added) has no check.
    public func skillAnswer(for stage: ResolvedStage, doctor: DoctorState) -> SkillAnswer? {
        guard let name = stage.skill.name, off == false, slot != .draft else { return nil }
        return CarrierCore.skillAnswer(doctor, role: slot, skill: name)
    }
}
