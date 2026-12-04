import Testing
import TheoryCore

@Suite("Scale circle positions in standard tuning")
struct ScaleCirclePositionsStandardTests {
    let fretboard = Fretboard(tuning: .standard)

    private func position(_ number: Int, of scale: Scale, octave: Int = 0) throws -> Position {
        try #require(fretboard.positions(of: scale).first { $0.number == number && $0.octave == octave })
    }

    /// E major from Position 3 at frets 4–7 stays about there. Going up, A major's root nearest the top note (B at string
    /// 1 fret 7) is A at string 1 fret 5, held by Positions 6 (frets 2–6), 7 (4–7) and 1 (5–9): Position 7 overlaps
    /// the range most.
    @Test func eMajorFromPosition3() throws {
        let theme = try position(3, of: Scale(.major, tonic: .e))
        #expect(theme.frets == 4...7)
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(circle.map(\.scale.key) == Key.major(.e).circleOfFourths)
        #expect(circle.first == theme)
        #expect(circle[1].scale == Scale(.major, tonic: .a))
        #expect(circle[1].number == 7)
        #expect(circle[1].frets == 4...7)
    }

    /// A's root closest to E major's top note (B at string 1 fret 7) going up: A at string 1 fret 5 (A4). Going down
    /// from E's bottom (G♯ at string 6 fret 4): A at string 6 fret 5 (A2).
    @Test func theNextRootIsClosestToWhereThePassEnded() throws {
        let theme = try position(3, of: Scale(.major, tonic: .e))
        let up = fretboard.scaleCirclePositions(from: theme, going: .up)
        #expect(up[1].scale.tonic == .a)
        #expect(up[1].locations.contains(FretboardLocation(string: 5, fret: 5)))
        let down = fretboard.scaleCirclePositions(from: theme, going: .down)
        #expect(down[1].scale.tonic == .a)
        #expect(down[1].locations.contains(FretboardLocation(string: 0, fret: 5)))
    }

    /// G major Position 6 is at frets 0–4 (it touches the nut): the whole circle goes up 12, from its octave-up copy.
    @Test func aThemeAtTheNutMovesUpTwelve() throws {
        let theme = try position(6, of: Scale(.major, tonic: .g))
        #expect(theme.frets == 0...4)
        let circle = fretboard.scaleCirclePositions(from: theme, going: .up)
        let moved = try position(6, of: Scale(.major, tonic: .g), octave: 1)
        #expect(circle.first == moved)
        #expect(circle.count == 12)
        #expect(circle.allSatisfy { $0.frets.lowerBound >= moved.frets.lowerBound - 2 })
    }

    /// With frets 2–5 from a capo at 0, but frets 3… from a capo at 1, the rule counts from the capo.
    @Test func touchingIsCountedFromTheCapo() throws {
        let scale = Scale(.major, tonic: .a)
        let theme = try #require(fretboard.positions(of: scale).first { $0.frets.lowerBound == 4 })
        let capo2 = Fretboard(tuning: .standard, capo: 2)
        let capoTheme = try #require(capo2.positions(of: scale).first { $0.id == theme.id })
        #expect(capoTheme.frets == theme.frets)
        #expect(fretboard.scaleCirclePositions(from: theme, going: .up).first == theme)
        #expect(capo2.scaleCirclePositions(from: capoTheme, going: .up).first?.frets.lowerBound == 16)
    }

    /// Where its octave-up copy is off the neck, the theme stays where it is.
    @Test func unlessThatLeavesTheNeck() throws {
        let capo11 = Fretboard(tuning: .standard, capo: 11)
        let scale = Scale(.major, tonic: .c)
        let theme = try #require(capo11.positions(of: scale).first)
        #expect(theme.frets.lowerBound <= 13)
        #expect(!capo11.positions(of: scale).contains { $0.id.number == theme.number && $0.octave == theme.octave + 1 })
        #expect(capo11.scaleCirclePositions(from: theme, going: .up).first == theme)
    }
}

@Suite("Scale circle positions in any tuning")
struct ScaleCirclePositionsInvariantTests {
    /// The probe's setups (#64).
    static let setups: [(TuningPreset, Int)] = [(.standard, 0), (.dropD, 0), (.dadgad, 0), (.openG, 0), (.openD, 0),
                                                    (.standard, 5)]

    /// Every key's scale (the session's), every position: twelve distinct keys in circle order, each holding its root
    /// inside the range, each within the range's frets give or take its own width.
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

    /// One expectation per theme, since thousands are checked. Going up (as sessions do), and down too in standard
    /// tuning without a capo, to keep the suite quick.
    private func check(_ theme: Position, on fretboard: Fretboard) {
        let isStandard = fretboard.tuning == TuningPreset.standard.tuning && fretboard.capo == 0
        for direction in isStandard ? PassDirection.allCases : [.up] {
            let circle = fretboard.scaleCirclePositions(from: theme, going: direction)
            #expect(problems(in: circle, from: theme, on: fretboard).isEmpty,
                    "\(theme.scale.name) \(theme.name) \(theme.frets) going \(direction)")
        }
    }

    private func problems(in circle: [Position], from theme: Position, on fretboard: Fretboard) -> [String] {
        guard circle.count == 12, let first = circle.first else { return ["\(circle.count) positions"] }
        var problems: [String] = []
        if circle.map(\.scale.key) != theme.scale.key.circleOfFourths { problems.append("keys") }
        if !circle.allSatisfy({ $0.scale.kind == theme.scale.kind }) { problems.append("scale") }
        if first.id.number != theme.id.number { problems.append("first position") }
        let movedDown = first.id.octave == theme.id.octave - 1
        if theme.frets.lowerBound > fretboard.capo + 2, first != theme, !movedDown { problems.append("moved") }
        let range = first.frets
        for position in circle {
            let width = position.frets.count
            if position.frets.lowerBound < range.lowerBound - width || position.frets.upperBound > range.upperBound + width {
                problems.append("\(position.scale.key) far: \(position.frets)")
            }
            let hasRoot = position.locations.contains {
                fretboard.pitch(at: $0).pitchClass == position.scale.tonic.pitchClass && range.contains($0.fret)
            }
            if !hasRoot { problems.append("\(position.scale.key) no root in range") }
        }
        return problems
    }
}
