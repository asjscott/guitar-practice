import Foundation
import Testing
import TheoryCore
import PracticeCore

private func note(_ kind: DrillKind, _ level: Int, clean: Bool = true) -> SpeedLevels.Note {
    SpeedLevels.Note(kind: kind, level: FadeLevel(level), isClean: clean)
}

/// A drill of `kind` on string 6 alone at `level`, started at 0.
private func drill(_ kind: DrillKind, at level: Int) -> any Drill {
    var options = DrillOptions()
    options.notes = .all
    options.strings = [0]
    var setup = DrillSetup(fretboard: Fretboard(tuning: .standard), options: options, seed: 1)
    if level > 0 {
        setup.speedLevels = SpeedLevels(runs: (0..<level).map { number in (run: number, note: note(kind, number)) })
    }
    var drill = kind.makeDrill(setup)
    drill.handle(.start(at: s(0)))
    return drill
}

@Suite("Speed levels")
struct SpeedLevelTests {
    @Test func eachLevelShortensANoteDrillsTimeLimit() {
        #expect(DrillKind.fretNameIt.timeLimit(at: .first) == s(10))
        #expect([1, 2, 3, 4, 5, 6].map { DrillKind.fretNameIt.timeLimit(at: FadeLevel($0)) }
                == [s(3), s(2.5), s(2), s(1.6), s(1.3), s(1)])
        #expect(DrillKind.notePlayIt.timeLimit(at: FadeLevel(2)) == s(2.5))
        #expect(DrillKind.hearFindIt.timeLimit(at: .first) == s(15))
        #expect(DrillKind.hearFindIt.timeLimit(at: FadeLevel(6)) == s(1.5))
    }

    @Test func aCleanRunMovesUpOneLevelAndAnyMissMovesDownOne() {
        var levels = SpeedLevels(runs: [(run: 1, note: note(.fretNameIt, 0)), (run: 1, note: note(.fretNameIt, 0))])
        #expect(levels.level(of: .fretNameIt) == FadeLevel(1))
        levels = SpeedLevels(runs: [(run: 1, note: note(.fretNameIt, 0)), (run: 2, note: note(.fretNameIt, 1)),
                                    (run: 3, note: note(.fretNameIt, 2)), (run: 3, note: note(.fretNameIt, 2, clean: false))])
        #expect(levels.level(of: .fretNameIt) == FadeLevel(1))
    }

    @Test func aRunMovesALevelAtMostAndNotesAtAnotherLevelDontCount() {
        let levels = SpeedLevels(runs: [(run: 1, note: note(.fretNameIt, 0)), (run: 1, note: note(.fretNameIt, 1)),
                                        (run: 1, note: note(.fretNameIt, 2))])
        #expect(levels.level(of: .fretNameIt) == FadeLevel(1))
    }

    @Test func eachDrillHasItsOwnLevel() {
        let levels = SpeedLevels(runs: [(run: 1, note: note(.fretNameIt, 0)), (run: 2, note: note(.fretNameIt, 1)),
                                        (run: 3, note: note(.notePlayIt, 0, clean: false))])
        #expect(levels.level(of: .fretNameIt) == FadeLevel(2))
        #expect(levels.level(of: .notePlayIt) == .first)
        #expect(levels.level(of: .hearFindIt) == .first)
    }

    @Test func theRunStillGoingIsPlayedAtTheLevelFromBeforeIt() {
        let levels = SpeedLevels(runs: [(run: 1, note: note(.fretNameIt, 0)), (run: 2, note: note(.fretNameIt, 1))],
                                 current: 2)
        #expect(levels.level(of: .fretNameIt) == FadeLevel(1))
        #expect(levels.levelAfterRun(of: .fretNameIt) == FadeLevel(2))
    }

    @Test(arguments: [DrillKind.fretNameIt, .notePlayIt, .hearFindIt])
    func aDrillIsTimedToItsLevelAndLogsIt(kind: DrillKind) throws {
        let atZero = drill(kind, at: 0)
        #expect(atZero.timeLimit == kind.timeLimit(at: .first))
        var atTwo = drill(kind, at: 2)
        #expect(atTwo.timeLimit == kind.timeLimit(at: FadeLevel(2)))
        let start = try #require(atTwo.promptStart)
        atTwo.handle(.tick(at: start + atTwo.timeLimit + s(1)))
        let attempt = try #require(atTwo.attempts.first)
        #expect(attempt.outcome == .timedOut)
        #expect(attempt.facts == .speed(SpeedFacts(level: FadeLevel(2))))
        #expect(atTwo.display?.speedText == "Level 2 · \(kind == .hearFindIt ? "3.8" : "2.5") s a note")
    }

    @Test func hearFindItJoinsStepTwoWhenFretNameItReachesTheLastLevel() {
        #expect(SessionPlanner.unlocksHearFindIt(fretNameIt: .last))
        #expect(!SessionPlanner.unlocksHearFindIt(fretNameIt: FadeLevel(5)))
    }
}
