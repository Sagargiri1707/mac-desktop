import Foundation
import Testing

@testable import TideCore

private func app(_ id: String) -> PinnedItem { PinnedItem(.app(bundleID: id, path: "/\(id).app")) }
private func running(_ id: String, _ pid: Int32) -> RunningApp {
    RunningApp(pid: pid, bundleID: id, name: id, path: "/\(id).app")
}

@Test func pinnedComeFirstThenRunningThenTrash() {
    let tiles = makeTiles(pinned: [app("a"), app("b")], running: [running("b", 5), running("c", 6)])
    #expect(tiles.map(\.id) == ["app:a", "app:b", "divider:running", "app:c", "divider:trash", "trash"])
    #expect(tiles[0].pid == nil)
    #expect(tiles[1].pid == 5)
}

@Test func noDividerWithoutExtraRunningApps() {
    #expect(makeTiles(pinned: [app("a")], running: []).map(\.id) == ["app:a", "divider:trash", "trash"])
    #expect(makeTiles(pinned: [], running: []).map(\.id) == ["trash"])
}

@Test func tileIDsAreUniqueEvenWithDuplicates() {
    let ids = makeTiles(
        pinned: [app("a"), app("a"), PinnedItem(.spacer), PinnedItem(.spacer)],
        running: [running("c", 1), running("c", 2)]
    ).map(\.id)
    #expect(Set(ids).count == ids.count)
}

@Test func pinningAnAppTwiceMovesIt() {
    var layout = Layout(name: "x", items: [app("a"), app("b"), app("c")])
    layout.pin(app("a"), at: 2)
    #expect(layout.items.map(\.bundleID) == ["b", "c", "a"])
    layout.pin(PinnedItem(.spacer), at: 99)
    #expect(layout.items.count == 4)
    layout.move(layout.items[2].id, to: -3)
    #expect(layout.items[0].bundleID == "a")
}

@Test func theLastLayoutCannotBeDeleted() {
    var config = Config(items: [app("a")])
    let first = config.activeLayoutID
    config.deleteLayout(first)
    #expect(config.layouts.count == 1)
    let copy = config.addLayout(named: "Work", copying: config.activeLayout)
    #expect(copy.items.map(\.bundleID) == ["a"])
    #expect(copy.items[0].id != config.layouts[0].items[0].id)
    #expect(copy.shortcutDigit == 2)
    config.deleteLayout(first)
    #expect(config.activeLayoutID == copy.id)
}

@Test func undoTidyRestoresTheExactArrangement() {
    var config = Config(items: [app("a"), PinnedItem(.spacer), app("b")])
    let before = config.activeLayout
    config.applyTidy([before.items[2], before.items[0]])
    config.addLayout(named: "Work")
    config.activate(config.layouts[1].id)
    config.undoTidy()
    #expect(config.layouts[0] == before)
    #expect(config.tidyUndo == nil)
}

@Test func spacersCanBeMovedOneStepOrRemovedTogether() {
    let notes = PinnedItem(.app(bundleID: "notes", path: "/Notes.app"))
    let mail = PinnedItem(.app(bundleID: "mail", path: "/Mail.app"))
    let (gap, other) = (PinnedItem(.spacer), PinnedItem(.spacer))
    var layout = Layout(name: "Test", items: [notes, mail, gap, other])
    #expect(layout.spacerCount == 2)
    layout.nudge(gap.id, by: -1)
    #expect(layout.items == [notes, gap, mail, other])
    layout.nudge(gap.id, by: -1)
    layout.nudge(gap.id, by: -1)
    #expect(layout.items == [gap, notes, mail, other])
    layout.removeSpacers()
    #expect(layout.items == [notes, mail])
}

@Test func undoingTidyKeepsWhatWasPinnedOrRemovedSince() {
    func app(_ name: String) -> PinnedItem { PinnedItem(.app(bundleID: name, path: "/\(name).app")) }
    let (notes, mail, music, late) = (app("notes"), app("mail"), app("music"), app("late"))
    var config = Config(items: [notes, mail, music])
    config.applyTidy([music, PinnedItem(.spacer), mail, notes])
    config.activeLayout.unpin(mail.id)
    config.activeLayout.pin(late, at: 0)
    let other = config.addLayout(named: "Other")
    config.activate(other.id)
    #expect(!config.canUndoTidy)
    config.activate(config.layouts[0].id)
    #expect(config.canUndoTidy)
    config.undoTidy()
    #expect(config.activeLayout.items == [notes, music, late])
}

@Test func aSplitDockGivesWidgetsTheirOwnBox() {
    let timer = PinnedItem(.widget(kind: .timer))
    let pinned = [app("a"), timer, app("b")]
    let tiles = makeTiles(pinned: pinned, running: [running("c", 1)], splitsBoxes: true)
    #expect(tiles.map(\.group) == [.apps, .apps, nil, .widgets, nil, .running, nil, .trash])
    let alone = makeTiles(pinned: [timer], running: [], splitsBoxes: true)
    #expect(alone.map(\.group) == [.widgets, nil, .trash])
}

@Test func movingInASplitDockSkipsTheOtherBox() {
    let (first, timer, second) = (app("a"), PinnedItem(.widget(kind: .timer)), app("b"))
    var layout = Layout(name: "Test", items: [first, timer, second])
    #expect(!layout.canNudge(timer.id, by: 1, splitsBoxes: true))
    layout.nudge(first.id, by: 1, splitsBoxes: true)
    #expect(layout.items.map(\.id) == [second.id, timer.id, first.id])
    layout.place(first.id, after: nil, before: second.id)
    #expect(layout.items.map(\.id) == [first.id, second.id, timer.id])
    layout.place(first.id, after: second.id, before: nil)
    #expect(layout.items.map(\.id) == [second.id, first.id, timer.id])
    layout.place(first.id, after: nil, before: nil)
    #expect(layout.items.map(\.id) == [second.id, first.id, timer.id])
}
