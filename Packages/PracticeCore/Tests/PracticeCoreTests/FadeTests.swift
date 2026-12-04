import Testing
import TheoryCore
import PracticeCore

private let seven = FadeLevels.Subject(tuning: .standard, scaleKind: .major, position: .init(number: 7))

/// A pass of three notes, one attempt each.
private func pass(_ subject: FadeLevels.Subject = seven, at level: Int = 0, clean: Bool = true,
                  hinted: Bool = false, places: [Int] = [0, 1, 2], last: Attempt.Outcome = .answered) -> [FadeLevels.Note] {
    places.map { place in
        let outcome: Attempt.Outcome = place == places.last ? last : .answered
        return FadeLevels.Note(subject: subject, level: FadeLevel(level), hinted: hinted && place > 0, size: 3, place: place,
                               outcome: outcome, firstRight: outcome == .answered && (clean || place != 1))
    }
}

/// Clean passes from level 0 up to `level`.
private func climb(to level: Int) -> [[FadeLevels.Note]] { (0..<level).map { pass(at: $0) } }

/// As the log has them, each pass a group.
private func fold(_ passes: [[FadeLevels.Note]]) -> FadeLevels {
    FadeLevels(log: passes.enumerated().flatMap { number, notes in notes.map { (group: number, note: $0) } })
}

private func level(after passes: [FadeLevels.Note]...) -> Int { fold(passes).level(of: seven).number }
private func level(after passes: [[FadeLevels.Note]]) -> Int { fold(passes).level(of: seven).number }

@Suite("Fade levels from the log")
struct FadeLevelsTests {
    @Test func aNewSubjectStartsAtLevelZero() {
        #expect(level() == 0)
        #expect(FadeLevels().level(of: seven) == .first)
    }

    @Test func oneUpForEachCleanPassUpToTheLast() {
        #expect(level(after: pass()) == 1)
        #expect(level(after: pass(), pass(at: 1)) == 2)
        #expect(level(after: climb(to: 6)) == 6)
        #expect(level(after: climb(to: 6) + [pass(at: 6)]) == 6)
    }

    @Test func oneDownForEachOtherPassDownToZero() {
        #expect(level(after: pass(clean: false)) == 0)
        #expect(level(after: pass(), pass(at: 1, clean: false)) == 0)
        #expect(level(after: climb(to: 3) + [pass(at: 3, clean: false)]) == 2)
        #expect(level(after: climb(to: 6) + [pass(at: 6, clean: false)]) == 5)
    }

    @Test func aHintOrATimeoutIsntClean() {
        #expect(level(after: pass(), pass(at: 1, hinted: true)) == 0)
        #expect(level(after: pass(), pass(at: 1, last: .timedOut)) == 0)
    }

    @Test func passesPlayedAtAnotherLevelDontCount() {
        #expect(level(after: pass(at: 6)) == 0)
        #expect(level(after: pass(), pass(at: 0, clean: false)) == 1)
        #expect(level(after: pass(), pass(at: 6, clean: false), pass(at: 1)) == 2)
    }

    @Test func aPassCutShortCountsNeitherWay() {
        #expect(level(after: pass(), pass(at: 1, clean: false, places: [0, 1])) == 1)
        #expect(level(after: pass(places: [0, 1])) == 0)
        // A skip cuts it short, on the last note too.
        #expect(level(after: pass(), pass(at: 1, last: .skipped)) == 1)
        // A pass started again is another group: two halves aren't a whole.
        #expect(level(after: pass(places: [0, 1]), pass(places: [2])) == 0)
        #expect(level(after: pass(places: [0, 1, 1])) == 0)
    }

    @Test func theNotesOfAGroupNeedntBeInOrder() {
        #expect(level(after: pass(places: [2, 0, 1])) == 1)
    }

    @Test func keptPerScaleKindPositionAndTuning() {
        var other = seven
        other.position = .init(number: 2)
        #expect(level(after: pass(other)) == 0)
        other = seven
        other.scaleKind = .majorPentatonic
        #expect(level(after: pass(other)) == 0)
        other = seven
        other.tuning = TuningPreset.dropD.tuning
        #expect(level(after: pass(other)) == 0)
    }

    @Test func theOctaveIsIgnored() {
        var octaveUp = seven
        octaveUp.position = .init(number: 7, octave: 1)
        #expect(level(after: pass(octaveUp)) == 1)
        #expect(fold([pass()]).level(of: octaveUp) == FadeLevel(1))
    }
}

/// As the log has them, each pass a group, each with its run, in order.
private func fold(_ runs: [(run: Int, pass: [FadeLevels.Note])], current: Int? = nil) -> FadeLevels {
    let notes = runs.enumerated().flatMap { group, entry in
        entry.pass.map { (run: Optional(entry.run), group: group, note: $0) }
    }
    return FadeLevels(runs: notes, current: current)
}

@Suite("Fade levels from the log: a level a run at most")
struct FadeLevelRunTests {
    @Test func everyPassOfARunCleanMovesItUpOne() {
        #expect(fold([(1, pass()), (1, pass()), (1, pass())]).level(of: seven) == FadeLevel(1))
        #expect(fold([(1, pass()), (1, pass()), (2, pass(at: 1)), (2, pass(at: 1))]).level(of: seven) == FadeLevel(2))
    }

    @Test func anyPassOfARunNotCleanMovesItDownOne() {
        let up = [(run: 1, pass: pass()), (2, pass(at: 1)), (3, pass(at: 2))]
        #expect(fold(up).level(of: seven) == FadeLevel(3))
        let mixed = up + [(4, pass(at: 3)), (4, pass(at: 3, clean: false)), (4, pass(at: 3))]
        #expect(fold(mixed).level(of: seven) == FadeLevel(2))
    }

    @Test func passesAtAnotherLevelDontCount() {
        #expect(fold([(1, pass()), (1, pass(at: 4, clean: false))]).level(of: seven) == FadeLevel(1))
    }

    @Test func theCurrentRunIsPlayedAtTheLevelFromBeforeIt() {
        let levels = fold([(1, pass()), (2, pass(at: 1)), (2, pass(at: 1))], current: 2)
        #expect(levels.level(of: seven) == FadeLevel(1))
        #expect(levels.levelAfterRun(of: seven) == FadeLevel(2))
    }

    @Test func runsCountInTheOrderTheyEnded() {
        // A session (run 1) paused for a run of free practice (2), which ends first: the session's pass from before it,
        // at the level then, no longer counts, and its pass after it, at the level reached, does.
        let log = [(run: 1, pass: pass()), (2, pass()), (1, pass(at: 1, clean: false))]
        #expect(fold(log).level(of: seven) == .first)
        let going = fold(log, current: 1)
        #expect(going.level(of: seven) == FadeLevel(1))
        #expect(going.levelAfterRun(of: seven) == .first)
    }
}
