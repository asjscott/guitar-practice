import Testing
import TheoryCore

@Suite("A position's start")
struct PositionStartTests {
    /// Position *n* starts on the scale's *n*-th degree on string 6: A major Position 1 on A at fret 5, Position 4 on D
    /// at fret 10 (its lowest placement).
    @Test func theStartIsTheDegreeOnString6() throws {
        let fretboard = Fretboard(tuning: .standard)
        let positions = fretboard.positions(of: Scale(.major, tonic: .a))
        let one = try #require(positions.first { $0.number == 1 && $0.octave == 0 })
        let four = try #require(positions.first { $0.number == 4 && $0.octave == 0 })
        #expect(one.start == FretboardLocation(string: 0, fret: 5))
        #expect(four.start == FretboardLocation(string: 0, fret: 10))
    }

    /// In Drop D string 6 plays standard's string-6 pitch, two frets higher.
    @Test func inDropDTheStartMovesWithString6() throws {
        let dropD = Fretboard(tuning: TuningPreset.dropD.tuning)
        let one = try #require(dropD.positions(of: Scale(.major, tonic: .a)).first { $0.number == 1 && $0.octave == 0 })
        #expect(one.start == FretboardLocation(string: 0, fret: 7))
    }

    /// Every position in every tuning starts on string 6, on a note it holds, at the lowest fret its string-6 notes use
    /// for that note.
    @Test(arguments: [TuningPreset.standard, .dropD, .dadgad, .openG, .openD])
    func everyStartIsOneOfItsLocations(preset: TuningPreset) {
        let fretboard = Fretboard(tuning: preset.tuning)
        for kind in Scale.Kind.allCases {
            for position in fretboard.positions(of: Scale(kind, tonic: .e)) {
                #expect(position.start.string == 0 && position.locations.contains(position.start),
                        "\(kind) \(position.name)")
            }
        }
    }
}

@Suite("Scale circle positions in standard tuning")
struct ScaleCirclePositionsStandardTests {
    let fretboard = Fretboard(tuning: .standard)

    private func position(_ number: Int, of scale: Scale, octave: Int = 0) throws -> Position {
        try #require(fretboard.positions(of: scale).first { $0.number == number && $0.octave == octave })
    }

    /// The book's way round from A major Position 1: each key's position starts on the same string-6 note as the last,
    /// A at fret 5, until E♭ has no A; it starts on A♭ a fret lower, and so on from there.
    @Test func aMajorFromPosition1() throws {
        let theme = try position(1, of: Scale(.major, tonic: .a))
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(circle.map(\.scale.key) == Key.major(.a).circleOfFourths)
        #expect(circle.first == theme)
        #expect(circle.map(\.number) == [1, 5, 2, 6, 3, 7, 4, 1, 5, 2, 6, 3])
        #expect(circle.map(\.start.fret) == [5, 5, 5, 5, 5, 5, 4, 4, 4, 4, 4, 4])
    }

    /// The direction the passes go doesn't change which positions they go through.
    @Test func theDirectionDoesNotChangeThePositions() throws {
        let theme = try position(1, of: Scale(.major, tonic: .a))
        #expect(fretboard.scaleCirclePositions(from: theme, going: .up)
                == fretboard.scaleCirclePositions(from: theme, going: .down))
    }

    /// A pentatonic has gaps on string 6: where the start note isn't in the next key, the nearest note that is, a tie
    /// going lower. From A minor pentatonic Position 1 (A, fret 5): G minor has no A, and B♭ (a fret up) is nearer than G
    /// (two down); A♭ minor has no B♭, and B is nearer than A♭.
    @Test func aMinorPentatonicFromPosition1() throws {
        let theme = try position(1, of: Scale(.minorPentatonic, tonic: .a))
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(circle.map(\.scale.key) == Key.minor(.a).circleOfFourths)
        #expect(circle.map(\.number) == [1, 4, 2, 5, 3, 1, 4, 2, 5, 3, 1, 4])
        #expect(circle.map(\.start.fret) == [5, 5, 6, 6, 6, 6, 6, 7, 7, 7, 7, 7])
    }

    /// G major Position 6 starts on E at the nut: B♭ major has no E, and E♭ would be below the nut, so the whole circle
    /// goes up 12, from its octave-up copy.
    @Test func aCircleThatWouldLeaveTheNeckAtTheNutMovesUpTwelve() throws {
        let theme = try position(6, of: Scale(.major, tonic: .g))
        #expect(theme.start.fret == 0)
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(circle.count == 12)
        #expect(circle.first == (try position(6, of: Scale(.major, tonic: .g), octave: 1)))
    }

    /// With a capo the nut is the capo: the same circle a capo higher stays where it is.
    @Test func aCircleThatFitsStaysWhereItIs() throws {
        let capo2 = Fretboard(tuning: .standard, capo: 2)
        let theme = try #require(capo2.positions(of: Scale(.major, tonic: .a)).first { $0.number == 1 })
        let circle = capo2.scaleCirclePositions(from: theme, going: .up)
        #expect(circle.first == theme)
        #expect(circle.map(\.start.fret) == [5, 5, 5, 5, 5, 5, 4, 4, 4, 4, 4, 4])
    }
}

@Suite("Scale circle positions in any tuning")
struct ScaleCirclePositionsInvariantTests {
    /// The probe's setups (#64).
    static let setups: [(TuningPreset, Int)] = [(.standard, 0), (.dropD, 0), (.dadgad, 0), (.openG, 0), (.openD, 0),
                                                    (.standard, 5)]

    /// Every key's scale (the session's), every position: twelve keys in circle order, each starting on the last's
    /// string-6 note or the nearest one its key has.
    @Test(arguments: setups, [Key.Mode.major, .minor])
    func everyCircleCompletesNearTheTheme(setup: (TuningPreset, Int), mode: Key.Mode) {
        let fretboard = Fretboard(tuning: setup.0.tuning, capo: setup.1)
        for key in Key.appKeys(mode) {
            for theme in fretboard.positions(of: key.scale) {
                check(theme, on: fretboard)
            }
        }
    }

    /// The pentatonic and blues scales too, in a key of each mode.
    @Test(arguments: setups)
    func otherScalesToo(preset: TuningPreset, capo: Int) {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for key in [Key.major(.d), .minor(.fSharp)] {
            for kind in Scale.Kind.allCases where kind.mode == key.mode && !kind.isSevenNote {
                let scale = Scale(kind, in: key)
                for theme in fretboard.positions(of: scale) { check(theme, on: fretboard) }
            }
        }
    }

    /// One expectation per theme, since thousands are checked.
    private func check(_ theme: Position, on fretboard: Fretboard) {
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(problems(in: circle, from: theme, on: fretboard).isEmpty,
                "\(theme.scale.name) \(theme.name) \(theme.frets): \(problems(in: circle, from: theme, on: fretboard))")
    }

    private func problems(in circle: [Position], from theme: Position, on fretboard: Fretboard) -> [String] {
        guard circle.count == 12, let first = circle.first else { return ["\(circle.count) positions"] }
        var problems: [String] = []
        if circle.map(\.scale.key) != theme.scale.key.circleOfFourths { problems.append("keys") }
        if !circle.allSatisfy({ $0.scale.kind == theme.scale.kind }) { problems.append("scale") }
        if first.number != theme.number { problems.append("first position") }
        for (last, next) in zip(circle, circle.dropFirst()) {
            let from = fretboard.pitch(at: last.start), to = fretboard.pitch(at: next.start)
            let starts = Set(fretboard.positions(of: next.scale).map { fretboard.pitch(at: $0.start).pitchClass })
            let step = abs((to - from).semitones)
            if starts.contains(from.pitchClass) ? step != 0 : step > 2 {
                problems.append("\(next.scale.key) starts \(step) from the last")
            }
        }
        let starts = circle.map(\.start.fret)
        if starts.max()! - starts.min()! > 3 { problems.append("drifts \(starts)") }
        return problems
    }
}
