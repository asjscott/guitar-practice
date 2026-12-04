import Testing
import PracticeCore
import TheoryCore

/// I–V–vi–IV in G, in Position 7, at 60 BPM, as in `ProgressionRun`: the count-in is 0–4 s, then G 4–8, D 8–12,
/// Em 12–16 and C 16–20.
@Suite("Free time")
struct FreeTimeTests {
    @Test func loopsTheThemesBackingUntilStopped() throws {
        var run = ProgressionRun(.freeTime)
        run.start()
        let requests = run.drill.takeBacking()
        guard case .start(let backing) = try #require(requests.first) else { Issue.record("no backing"); return }
        #expect(requests.count == 1)
        #expect(backing.chords.map(\.triad) == run.chords)
        #expect(backing.bpm == 60)
        #expect(backing.start == s(0))
        run.tick(600)
        #expect(run.drill.isRunning)
        #expect(run.drill.takeBacking().isEmpty)
        run.drill.handle(.stop(at: s(601)))
        #expect(run.drill.takeBacking() == [.stop])
        #expect(!run.drill.isRunning)
    }

    @Test func asksNothingAndLogsNothing() {
        var run = ProgressionRun(.freeTime)
        run.start()
        run.play(0, [4, 3, 3])
        run.drill.handle(.skip(at: s(7)))
        run.tick(30)
        #expect(run.drill.attempts.isEmpty)
        #expect(run.drill.prompt == nil)
        #expect(!run.drill.kind.fades)
    }

    @Test func showsThePositionFadedAndAVoicingOfTheChordThatSoundsInFull() throws {
        var run = ProgressionRun(.freeTime, stringSets: [.dGB])
        run.start()
        run.tick(2)
        #expect(run.drill.display?.headline == "Free time")
        #expect(run.drill.display?.markers.isEmpty == true)
        run.tick(9)
        let display = try #require(run.drill.display)
        #expect(display.headline == "D")
        #expect(display.subline == "I–V–vi–IV in G · Position 7")
        #expect(Set(display.backdrop.map(\.location)) == Set(run.position.locations))
        #expect(display.backdrop.allSatisfy { $0.isFaint })
        let d = try #require(run.fretboard.voicings(of: run.chords[1], in: run.position).first { $0.stringSet == .dGB })
        #expect(Set(display.markers.map(\.location)) == Set(d.locations))
        #expect(display.markers.allSatisfy { !$0.isFaint && $0.opacity == 1 })
        #expect(display.markers.filter { $0.isAnswer }.map { run.fretboard.pitch(at: $0.location).pitchClass } == [NoteName.d.pitchClass])
        run.tick(16 + 16 + 1)
        #expect(run.drill.display?.headline == "C")
    }

    @Test func showsTheChordsAsATimeline() throws {
        var run = ProgressionRun(.freeTime)
        run.start()
        run.tick(2)
        let countIn = try #require(run.drill.display?.progression)
        #expect(countIn.blocks.map(\.name) == ["G", "D", "Em", "C"])
        #expect(countIn.blocks.map(\.numeral) == ["I", "V", "vi", "IV"])
        #expect(countIn.current == nil)
        #expect(countIn.countIn == 3)
        #expect(countIn.beat == -2)
        run.tick(9)
        let d = try #require(run.drill.display?.progression)
        #expect(d.current == 1)
        #expect(d.beat == 5)
        #expect(d.timeThrough == 1)
        #expect(d.timeThroughText == "1st time through")
        #expect(d.fretWindow == run.position.fretWindow)
        run.tick(33)
        let again = try #require(run.drill.display?.progression)
        #expect(again.current == 3)
        #expect(again.timeThrough == 2)
        #expect(again.blocks.allSatisfy { $0.outcome == nil })
    }

    @Test func pausingStopsTheBackingAndResumeCountsInAgain() throws {
        var run = ProgressionRun(.freeTime)
        run.start()
        _ = run.drill.takeBacking()
        run.drill.handle(.pause(at: s(10)))
        #expect(run.drill.takeBacking() == [.stop])
        #expect(run.drill.display == nil)
        run.drill.handle(.resume(at: s(30)))
        guard case .start(let backing) = try #require(run.drill.takeBacking().first) else {
            Issue.record("no backing"); return
        }
        #expect(backing.start == s(30))
    }

    @Test func needsSound() {
        #expect(DrillKind.freeTime.needsSound)
        #expect(DrillKind.freeTime.hasBacking)
        #expect(DrillKind.freeTime.module == .progressions)
        #expect(DrillKind.all.suffix(2).map(\.id) == ["chordsInPosition", "freeTime"])
    }
}
