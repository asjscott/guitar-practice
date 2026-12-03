import Testing
import TheoryCore
import PracticeCore

private func at(_ string: Int, _ fret: Int) -> FretboardLocation { FretboardLocation(string: string, fret: fret) }

/// A String circle from a key, started at 0.
private func circle(from key: Key, on fretboard: Fretboard = Fretboard(tuning: .standard)) -> any Drill {
    var drill = DrillKind.stringCircle.makeDrill(DrillSetup(fretboard: fretboard, key: key, seed: 1))
    drill.handle(.start(at: s(0)))
    return drill
}

/// Plays each prompt's pitch a second after its timer starts, past any pause; returns the prompts' targets and names.
@discardableResult
private func play(_ drill: inout any Drill, _ count: Int) -> [(FretboardLocation, String)] {
    var played: [(FretboardLocation, String)] = []
    for _ in 0..<count {
        guard let target = drill.prompt?.target, let name = drill.prompt?.noteName, let start = drill.promptStart else { break }
        played.append((target, name))
        drill.handle(.played(drill.fretboard.pitch(at: target), onset: start + s(1), at: start + s(1.1)))
        drill.handle(.tick(at: start + s(1.6)))
    }
    return played
}

@Suite("String circle")
struct StringCircleTests {
    @Test func isInThePickerWithAnIdThatNeverChanges() {
        #expect(DrillKind.all.contains(.stringCircle))
        #expect(DrillKind.stringCircle.id == "stringCircle")
        #expect(DrillKind.stringCircle.module == .notes)
        #expect(DrillKind.stringCircle.goesRoundTheCircle)
    }

    @Test func roundTheCircleOnString6AtTheLowestFretThenString5() {
        var drill = circle(from: .major(.e))
        let six = play(&drill, 12)
        #expect(six.map(\.1) == ["E", "B", "F♯", "D♭", "A♭", "E♭", "B♭", "F", "C", "G", "D", "A"])
        #expect(six.map(\.0) == [0, 7, 2, 9, 4, 11, 6, 1, 8, 3, 10, 5].map { at(0, $0) })
        let five = play(&drill, 12)
        #expect(five.map(\.1) == six.map(\.1))
        #expect(five.map(\.0) == [7, 2, 9, 4, 11, 6, 1, 8, 3, 10, 5, 0].map { at(1, $0) })
    }

    @Test func theHeaderShowsTheNoteAndTheStringIsLit() throws {
        var drill = circle(from: .major(.e))
        play(&drill, 13)
        let display = try #require(drill.display)
        #expect(display.headline == "B on string 5 (A)")
        #expect(display.subline == "on string 5 (A) · 2 of 12")
        #expect(display.highlightedStrings == [1])
        #expect(display.circle?.key == .major(.b))
        #expect(display.markers.map(\.location) == [at(1, 7)])
    }

    @Test func allSixStringsMakeOneCleanCircleGroupedByKey() {
        var drill = circle(from: .major(.e))
        play(&drill, 72)
        #expect(drill.prompt == nil || drill.display?.circle?.result != nil)
        #expect(drill.attempts.count == 72)
        #expect(Set(drill.attempts.compactMap(\.group?.number)) == Set(0..<12))
        #expect(drill.attempts.allSatisfy { $0.group?.size == 6 })
        let result = CircleResult(attempts: drill.attempts)
        #expect(result?.isComplete == true)
        #expect(result?.isClean == true)
    }

    @Test func withACapoFretsStartAtTheCapo() {
        var drill = circle(from: .major(.e), on: Fretboard(tuning: .standard, capo: 2))
        let six = play(&drill, 12)
        #expect(six.allSatisfy { (2...14).contains($0.0.fret) })
    }
}
