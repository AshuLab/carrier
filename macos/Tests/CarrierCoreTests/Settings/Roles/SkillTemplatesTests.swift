import Foundation
import Testing

@testable import CarrierCore

// The templates the sheet starts from are the starting skills of docs/writing-a-skill.md, which is right where the two differ: each one is read from the guide and compared (`SkillTemplate`, English, one for each kind of stage).

/// The skill in the code block under `### \`name\`` of the guide's "Starting skills": its front matter and the text after it.
private func guideSkill(_ name: String) throws -> (name: String, description: String, instructions: String) {
    let guide = try String(contentsOf: testPaths().root.appendingPathComponent("docs/writing-a-skill.md"), encoding: .utf8)
    let heading = try #require(guide.range(of: "### `\(name)`\n"))
    let rest = guide[heading.upperBound...]
    let open = try #require(rest.range(of: "```markdown\n"))
    let body = rest[open.upperBound...]
    let close = try #require(body.range(of: "\n```"))
    let lines = body[..<close.lowerBound].split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "---" && lines.count > 4 && lines[3] == "---")
    func field(_ line: String, _ key: String) -> String { String(line.dropFirst(key.count + 2)) }
    #expect(lines[1].hasPrefix("name: ") && lines[2].hasPrefix("description: "))
    return (field(lines[1], "name"), field(lines[2], "description"), lines.dropFirst(4).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
}

@Test(arguments: [(SkillStage.ship, "my-ship"), (.fix, "my-fix"), (.review, "my-review"), (.publish, "my-post")])
func eachTemplateIsTheGuidesMinimalSkillForItsStage(stage: SkillStage, name: String) throws {
    let guide = try guideSkill(name)
    #expect(stage.template == SkillTemplate(name: guide.name, description: guide.description, instructions: guide.instructions))
}

@Test func everyTemplateHasAValidNameADescriptionInOneLineAndInstructions() {
    for stage in SkillStage.allCases {
        let template = stage.template
        #expect(skillNameProblem(template.name) == nil)
        #expect(template.description.isEmpty == false && template.description.contains("\n") == false && template.instructions.isEmpty == false)
    }
}
