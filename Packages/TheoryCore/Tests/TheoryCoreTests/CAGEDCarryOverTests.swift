import Testing
import TheoryCore

/// The positions logged before Phase 4c as CAGED shapes (1–5: E D C A G), read as the book's positions with the same
/// notes: spec #76's table, ADR 0008.
@Suite("CAGED shapes carried over")
struct CAGEDCarryOverTests {
    // (scale, E, D, C, A, G) → the book's position number, or nil where no position has its notes.
    static let table: [(Scale.Kind, [Int?])] = [
        (.major, [7, nil, 3, nil, nil]),
        (.naturalMinor, [2, nil, 5, nil, nil]),
        (.majorPentatonic, [1, 2, 3, 4, 5]),
        (.minorPentatonic, [2, 3, 4, 5, 1]),
        (.blues, [2, 3, 4, 5, 1]),
    ]

    @Test(arguments: table, [0, 1])
    func eachShapeBecomesTheTablesPositionAtTheSameOctave(row: (Scale.Kind, [Int?]), octave: Int) {
        let (kind, positions) = row
        for (shape, number) in zip(1...5, positions) {
            #expect(Position.ID(cagedShape: shape, octave: octave, of: kind)
                        == number.map { Position.ID(number: $0, octave: octave) },
                    "\(kind) shape \(shape)")
        }
    }

    @Test func aNumberThatWasNoShapeIsNoPosition() {
        for kind in Scale.Kind.allCases {
            #expect(Position.ID(cagedShape: 0, octave: 0, of: kind) == nil)
            #expect(Position.ID(cagedShape: 6, octave: 0, of: kind) == nil)
        }
    }

    @Test func theCarriedOverPositionHasTheOldShapesNotes() {
        // C major's old E shape was frets 7–10 from string 6's C; the book's Position 7 is the same notes.
        let fretboard = Fretboard(tuning: .standard)
        let position = fretboard.positions(of: Scale(.major, tonic: .c))
            .first { $0.id == Position.ID(cagedShape: 1, octave: 0, of: .major) }
        #expect(position?.frets == 7...10)
        // A minor pentatonic's old G shape is at frets 5–8, the book's Position 1.
        let positionOne = fretboard.positions(of: Scale(.minorPentatonic, tonic: .a))
            .first { $0.id == Position.ID(cagedShape: 5, octave: 0, of: .minorPentatonic) }
        #expect(positionOne?.frets == 5...8)
    }
}
