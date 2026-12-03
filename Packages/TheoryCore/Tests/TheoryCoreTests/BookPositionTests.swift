import Testing
import TheoryCore

/// The book's positions (ADR 0008) against its diagrams, in standard tuning. Frets per string, string 6 first, at the
/// book's placement (the app also offers the other octave where it fits).
@Suite("Book positions in standard tuning")
struct BookPositionGoldenTests {
    let fretboard = Fretboard(tuning: .standard)

    /// The placement of Position `number` whose lowest fret is `lowest`, as frets per string.
    private func frets(of scale: Scale, position number: Int, lowest: Int) throws -> [[Int]] {
        let position = try #require(fretboard.positions(of: scale).first {
            $0.number == number && $0.frets.lowerBound == lowest
        }, "\(scale) Position \(number) at fret \(lowest)")
        return fretboard.strings.map { string in position.locations.filter { $0.string == string }.map(\.fret) }
    }

    /// C major, Positions 1–7: the book's diagrams.
    static let cMajorFrets: [(Int, [[Int]])] = [
        (1, [[8, 10, 12], [8, 10, 12], [9, 10, 12], [9, 10, 12], [10, 12], [8, 10, 12]]),
        (2, [[10, 12, 13], [10, 12, 14], [10, 12, 14], [10, 12], [10, 12, 13], [10, 12, 13]]),
        (3, [[12, 13, 15], [12, 14, 15], [12, 14, 15], [12, 14], [12, 13, 15], [12, 13, 15]]),
        (4, [[1, 3, 5], [2, 3, 5], [2, 3, 5], [2, 4, 5], [3, 5], [1, 3, 5]]),
        (5, [[3, 5, 7], [3, 5, 7], [3, 5, 7], [4, 5, 7], [5, 6], [3, 5, 7]]),
        (6, [[5, 7, 8], [5, 7, 8], [5, 7, 9], [5, 7], [5, 6, 8], [5, 7, 8]]),
        (7, [[7, 8, 10], [7, 8, 10], [7, 9, 10], [7, 9, 10], [8, 10], [7, 8, 10]]),
    ]

    @Test(arguments: cMajorFrets)
    func cMajor(number: Int, expected: [[Int]]) throws {
        let lowest = expected.flatMap { $0 }.min()!
        #expect(try frets(of: Scale(.major, tonic: .c), position: number, lowest: lowest) == expected)
    }

    /// A natural minor, Positions 1–7: the same shapes as C major's, numbered from A (Position 1 is C major's 6).
    static let aMinorFrets: [(Int, [[Int]])] = [
        (1, [[5, 7, 8], [5, 7, 8], [5, 7, 9], [5, 7], [5, 6, 8], [5, 7, 8]]),
        (2, [[7, 8, 10], [7, 8, 10], [7, 9, 10], [7, 9, 10], [8, 10], [7, 8, 10]]),
        (3, [[8, 10, 12], [8, 10, 12], [9, 10, 12], [9, 10, 12], [10, 12], [8, 10, 12]]),
        (4, [[10, 12, 13], [10, 12, 14], [10, 12, 14], [10, 12], [10, 12, 13], [10, 12, 13]]),
        (5, [[12, 13, 15], [12, 14, 15], [12, 14, 15], [12, 14], [12, 13, 15], [12, 13, 15]]),
        (6, [[1, 3, 5], [2, 3, 5], [2, 3, 5], [2, 4, 5], [3, 5], [1, 3, 5]]),
        (7, [[3, 5, 7], [3, 5, 7], [3, 5, 7], [4, 5, 7], [5, 6], [3, 5, 7]]),
    ]

    @Test(arguments: aMinorFrets)
    func aNaturalMinor(number: Int, expected: [[Int]]) throws {
        let lowest = expected.flatMap { $0 }.min()!
        #expect(try frets(of: Scale(.naturalMinor, tonic: .a), position: number, lowest: lowest) == expected)
    }

    /// A minor pentatonic, Positions 1–5: Position 1 is the box at fret 5.
    static let aMinorPentatonicFrets: [(Int, [[Int]])] = [
        (1, [[5, 8], [5, 7], [5, 7], [5, 7], [5, 8], [5, 8]]),
        (2, [[8, 10], [7, 10], [7, 10], [7, 9], [8, 10], [8, 10]]),
        (3, [[10, 12], [10, 12], [10, 12], [9, 12], [10, 13], [10, 12]]),
        (4, [[12, 15], [12, 15], [12, 14], [12, 14], [13, 15], [12, 15]]),
        (5, [[15, 17], [15, 17], [14, 17], [14, 17], [15, 17], [15, 17]]),
    ]

    @Test(arguments: aMinorPentatonicFrets)
    func aMinorPentatonic(number: Int, expected: [[Int]]) throws {
        let lowest = expected.flatMap { $0 }.min()!
        #expect(try frets(of: Scale(.minorPentatonic, tonic: .a), position: number, lowest: lowest) == expected)
    }

    /// C major pentatonic, Positions 1–5: the same boxes, numbered from C (Position 1 is A minor pentatonic's 2).
    static let cMajorPentatonicFrets: [(Int, [[Int]])] = [
        (1, [[8, 10], [7, 10], [7, 10], [7, 9], [8, 10], [8, 10]]),
        (2, [[10, 12], [10, 12], [10, 12], [9, 12], [10, 13], [10, 12]]),
        (3, [[12, 15], [12, 15], [12, 14], [12, 14], [13, 15], [12, 15]]),
        (4, [[15, 17], [15, 17], [14, 17], [14, 17], [15, 17], [15, 17]]),
        (5, [[5, 8], [5, 7], [5, 7], [5, 7], [5, 8], [5, 8]]),
    ]

    @Test(arguments: cMajorPentatonicFrets)
    func cMajorPentatonic(number: Int, expected: [[Int]]) throws {
        let lowest = expected.flatMap { $0 }.min()!
        #expect(try frets(of: Scale(.majorPentatonic, tonic: .c), position: number, lowest: lowest) == expected)
    }

    /// A blues, Positions 1–5: the minor pentatonic boxes and a ♭5 one fret above every 4th, on the 4th's string. As
    /// decided (#76), two ♭5s more than the book: Position 3 on string 4 at fret 13, Position 5 on string 5 at fret 18.
    static let aBluesFrets: [(Int, [[Int]])] = [
        (1, [[5, 8], [5, 6, 7], [5, 7], [5, 7, 8], [5, 8], [5, 8]]),
        (2, [[8, 10, 11], [7, 10], [7, 10], [7, 8, 9], [8, 10], [8, 10, 11]]),
        (3, [[10, 11, 12], [10, 12], [10, 12, 13], [9, 12], [10, 13], [10, 11, 12]]),
        (4, [[12, 15], [12, 15], [12, 13, 14], [12, 14], [13, 15, 16], [12, 15]]),
        (5, [[15, 17], [15, 17, 18], [14, 17], [14, 17], [15, 16, 17], [15, 17]]),
    ]

    @Test(arguments: aBluesFrets)
    func aBlues(number: Int, expected: [[Int]]) throws {
        let lowest = expected.flatMap { $0 }.min()!
        #expect(try frets(of: Scale(.blues, tonic: .a), position: number, lowest: lowest) == expected)
    }
}

@Suite("Book positions in any tuning")
struct BookPositionInvariantTests {
    static let setups: [(TuningPreset, Int)] = [
        (.standard, 0), (.dropD, 0), (.dadgad, 0), (.openG, 0), (.openD, 0), (.eFlatStandard, 0), (.standard, 5),
    ]

    static let scales: [Scale] = Key.appMajorKeys.flatMap { key in Scale.Kind.allCases.map { Scale($0, in: key) } }

    /// Every scale note between the lowest and highest, each pitch once, 1–4 notes a string, a span of at most 7 frets,
    /// between the capo and fret 22.
    @Test(arguments: setups)
    func everyPositionIsPlayableWithNoNoteSkipped(preset: TuningPreset, capo: Int) throws {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for scale in Self.scales {
            for position in fretboard.positions(of: scale) {
                let label = "\(scale) \(position.name) octave \(position.octave) at \(position.frets)"
                let pitches = position.locations.map { fretboard.pitch(at: $0).midi }
                #expect(Set(pitches).count == pitches.count, "\(label): a pitch twice")
                let low = try #require(pitches.min()), high = try #require(pitches.max())
                let wrong = (low...high).filter { scale.contains(Pitch($0).pitchClass) != pitches.contains($0) }
                #expect(wrong.isEmpty, "\(label): \(wrong)")
                #expect(position.locations.allSatisfy(fretboard.isPlayable), "\(label)")
                #expect(position.frets.count <= 7, "\(label)")
                for string in fretboard.strings {
                    let count = position.locations.filter { $0.string == string }.count
                    #expect((1...4).contains(count), "\(label) string \(string): \(count)")
                }
            }
        }
    }

    /// Seven for major and natural minor, five for the others; each at its lowest fit and an octave up when it fits.
    @Test(arguments: setups)
    func everyNumberIsOnTheNeck(preset: TuningPreset, capo: Int) {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for scale in Self.scales {
            let positions = fretboard.positions(of: scale)
            let count = scale.kind.isSevenNote ? 7 : 5
            #expect(Set(positions.map(\.number)) == Set(1...count), "\(scale)")
            for number in 1...count {
                let copies = positions.filter { $0.number == number }.sorted { $0.octave < $1.octave }
                guard let lowest = copies.first else { continue }
                #expect(copies.map(\.octave) == Array(copies.indices))
                #expect(lowest.frets.lowerBound - 12 < capo, "\(scale) \(lowest.name)")
                if copies.count == 2 {
                    let pitches = Set(lowest.locations.map { fretboard.pitch(at: $0).midi + 12 })
                    #expect(Set(copies[1].locations.map { fretboard.pitch(at: $0).midi }) == pitches, "\(scale) \(lowest.name)")
                }
            }
            let starts = positions.map(\.frets.lowerBound)
            #expect(starts == starts.sorted())
        }
    }

    @Test(arguments: setups)
    func positionsAreNamedByNumberInEveryTuning(preset: TuningPreset, capo: Int) {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for position in fretboard.positions(of: Scale(.major, tonic: .c)) + fretboard.positions(of: Scale(.blues, tonic: .a)) {
            #expect(position.name == "Position \(position.number)")
            #expect(position.system == .book)
            #expect(position.cagedShape == nil)
        }
    }

    /// Position *n* starts on the scale's *n*-th degree on string 6.
    @Test(arguments: setups)
    func positionNStartsOnDegreeN(preset: TuningPreset, capo: Int) {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for scale in Self.scales where scale.kind != .blues {
            for position in fretboard.positions(of: scale) {
                let lowest = position.locations.filter { $0.string == 0 }.min { $0.fret < $1.fret }
                #expect(lowest.map { fretboard.pitch(at: $0).pitchClass } == scale.pitchClasses[position.number - 1],
                        "\(scale) \(position.name)")
            }
        }
    }

    /// Drop D moves only string 6: strings 5–1 are standard's, and string 6 plays standard's string-6 pitches.
    @Test func dropDStringsFiveToOneAreStandard() {
        let standard = Fretboard(tuning: .standard), dropD = Fretboard(tuning: TuningPreset.dropD.tuning)
        func lowPitches(_ position: Position?, on board: Fretboard) -> [Pitch]? {
            position?.locations.filter { $0.string == 0 }.map { board.pitch(at: $0) }
        }
        for scale in Self.scales {
            let dropped = dropD.positions(of: scale)
            for position in standard.positions(of: scale) {
                let match = dropped.first { $0.number == position.number && $0.octave == position.octave }
                // An octave-up copy can be off the neck in Drop D: string 6 is two frets higher.
                guard match != nil || position.octave == 0 else {
                    #expect(position.locations.contains { $0.string == 0 && $0.fret + 2 > 22 }, "\(scale) \(position.name)")
                    continue
                }
                #expect(match?.locations.filter { $0.string > 0 } == position.locations.filter { $0.string > 0 },
                        "\(scale) \(position.name)")
                #expect(lowPitches(match, on: dropD) == lowPitches(position, on: standard), "\(scale) \(position.name)")
            }
        }
    }
}
