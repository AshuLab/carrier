import Foundation
import Testing

@testable import CarrierCore

// The icon and colour a terminal or a group wears: the operations on the layout, and what is trusted when `terminal-sidebar.json` is read.

private func tempFile() -> (url: URL, cleanup: () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("carrier-terminal-icons-\(UUID().uuidString)", isDirectory: true)
    return (folder.appendingPathComponent("app/state/\(TerminalSidebarLayout.fileName)"), { try? FileManager.default.removeItem(at: folder) })
}

struct TerminalIconChoiceTests {
    @Test func aLooseTerminalWearsItsOwnColourAndIconAndOneInAGroupWearsTheGroups() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "Servers", color: .green)
        let loose = UUID(), grouped = UUID()
        layout.setColor(.pink, ofTerminal: loose)
        layout.setIcon(TerminalIconChoice(mark: .bolt), ofTerminal: loose)
        layout.setColor(.pink, ofTerminal: grouped)
        layout.move(grouped, toGroup: group)

        #expect(layout.look(of: loose) == TerminalLook(color: .pink, icon: .mark(.bolt)))
        #expect(layout.look(of: grouped) == TerminalLook(color: .green, icon: nil))
        #expect(layout.look(of: UUID()) == TerminalLook())

        // out of the group it is its own colour again
        layout.move(grouped, toGroup: nil)
        #expect(layout.look(of: grouped).color == .pink)
    }

    @Test func aTerminalKeepsItsIconAndColourWhenItMovesOrItsGroupGoesAndAnEmptyEntryIsDropped() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "A")
        let terminal = UUID()
        layout.setIcon(TerminalIconChoice(image: "a.png"), ofTerminal: terminal)
        layout.move(terminal, toGroup: group)
        layout.removeGroup(group)
        #expect(layout.terminals == [TerminalSidebarEntry(id: terminal, groupId: nil, icon: TerminalIconChoice(image: "a.png"))])

        layout.setIcon(nil, ofTerminal: terminal)
        #expect(layout.terminals.isEmpty)
        layout.move(terminal, toGroup: nil)
        #expect(layout.terminals.isEmpty)
    }

    @Test func aGroupTakesAColourAndAnIconAndAnUnknownGroupChangesNothing() {
        var layout = TerminalSidebarLayout()
        let id = layout.createGroup(named: "A", color: .red)
        layout.setColor(.teal, ofGroup: id)
        layout.setIcon(TerminalIconChoice(mark: .star), ofGroup: id)
        #expect(layout.groups[0].projectColor == .teal && layout.groups[0].icon?.content == .mark(.star))
        layout.setIcon(nil, ofGroup: id)
        #expect(layout.groups[0].icon == nil)
        let before = layout
        layout.setColor(.pink, ofGroup: UUID())
        layout.setIcon(TerminalIconChoice(mark: .star), ofGroup: UUID())
        #expect(layout == before)
    }

    @Test func theImagesALayoutNamesAreTheOnesItCanDelete() {
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "A")
        layout.setIcon(TerminalIconChoice(image: "g.png"), ofGroup: group)
        layout.setIcon(TerminalIconChoice(image: "t.png"), ofTerminal: UUID())
        layout.setIcon(TerminalIconChoice(mark: .bolt), ofTerminal: UUID())
        #expect(layout.imageNames == ["g.png", "t.png"])
    }

    @Test func anUnknownIconNameFallsBackToAutoAndAPathLikeImageNameIsRefused() throws {
        let terminals = (0..<5).map { _ in UUID() }
        let group = UUID()
        func read(_ icon: String, of id: UUID) -> TerminalIconChoice? {
            var layout = TerminalSidebarLayout()
            layout.groups = [TerminalGroup(id: group, name: "G", color: "blue", collapsed: false)]
            layout.terminals = [TerminalSidebarEntry(id: id, groupId: group, icon: try? JSONDecoder().decode(TerminalIconChoice.self, from: Data(icon.utf8)))]
            return layout.reconciled(known: [id]).terminals.first?.icon
        }
        #expect(read(#"{"mark":"bolt"}"#, of: terminals[0]) == TerminalIconChoice(mark: .bolt))
        // not an icon of the app, an icon the picker does not offer, and nothing at all
        #expect(read(#"{"mark":"no-such-icon"}"#, of: terminals[1]) == nil)
        #expect(read(#"{"mark":"close"}"#, of: terminals[1]) == nil)
        #expect(read("{}", of: terminals[1]) == nil)
        // a path-like image name is refused, and a valid mark beside it is what is kept
        for name in ["../../etc/passwd", "/etc/passwd", "a/b.png", "..", ".", "a\\b.png", ""] {
            #expect(read(#"{"image":"\#(name.replacingOccurrences(of: "\\", with: "\\\\"))"}"#, of: terminals[2]) == nil)
        }
        #expect(read(#"{"image":"../x.png","mark":"star"}"#, of: terminals[3]) == TerminalIconChoice(mark: .star))
        #expect(read(#"{"image":"0f3c.png"}"#, of: terminals[4]) == TerminalIconChoice(image: "0f3c.png"))
    }

    @Test func aHandEditedFileKeepsEveryTerminalAndGroupWhileItsBadIconsAndColoursGoToAuto() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        let loose = UUID(), grouped = UUID(), group = UUID()
        let json = """
        {"schemaVersion":1,
         "groups":[{"id":"\(group)","name":"G","color":"blue","collapsed":false,"icon":{"image":"../../outside.png"}}],
         "terminals":[
           {"id":"\(loose)","color":"chartreuse","icon":{"mark":"unknown"}},
           {"id":"\(grouped)","groupId":"\(group)","color":"red","icon":{"image":"ok.png"}}]}
        """
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url)
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        guard case .loaded(let loaded) = file.loadResult() else { Issue.record("a bad icon must not make the file corrupt"); return }
        let layout = loaded.reconciled(known: [loose, grouped])
        #expect(layout.groups[0].icon == nil)
        // the loose terminal has nothing left that is valid, so it has no entry; the other keeps its image
        #expect(layout.terminals.map(\.id) == [grouped])
        #expect(layout.terminals[0].icon == TerminalIconChoice(image: "ok.png"))
        #expect(layout.look(of: loose) == TerminalLook())
        #expect(layout.imageNames == ["ok.png"])
    }

    @Test func theIconAndColourSurviveTheFile() throws {
        let (url, cleanup) = tempFile()
        defer { cleanup() }
        var layout = TerminalSidebarLayout()
        let group = layout.createGroup(named: "G")
        let terminal = UUID()
        layout.setIcon(TerminalIconChoice(mark: .brain), ofGroup: group)
        layout.setIcon(TerminalIconChoice(image: "t.png"), ofTerminal: terminal)
        layout.setColor(.orange, ofTerminal: terminal)
        let file = StateFile<TerminalSidebarLayout>(fileURL: url, label: "terminal sidebar", log: { _ in })
        #expect(file.save(layout))
        #expect(file.loadResult() == .loaded(layout.reconciled(known: [terminal])))
    }
}
