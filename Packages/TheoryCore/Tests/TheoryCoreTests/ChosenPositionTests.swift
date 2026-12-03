import Testing
import TheoryCore

@Suite("A chosen position of a scale")
struct ChosenPositionTests {
    let fretboard = Fretboard(tuning: .standard)
    let cMajor = Scale(.major, tonic: .c)
    let cPentatonic = Scale(.majorPentatonic, tonic: .c)

    @Test func theChosenPlacementWhenItFits() {
        let found = fretboard.position(Position.ID(number: 3, octave: 1), of: cMajor)
        #expect(found?.id == Position.ID(number: 3, octave: 1))
    }

    /// C major Position 2 is at frets 10–14: its octave-up copy is off the neck, so the lowest placement.
    @Test func theSamePositionsLowestPlacementWhenTheChosenOneIsOffTheNeck() {
        let found = fretboard.position(Position.ID(number: 2, octave: 1), of: cMajor)
        #expect(found?.id == Position.ID(number: 2))
        #expect(found?.frets == 10...14)
    }

    /// Five positions can't take a seven-note scale's Position 6: the nearest by lowest fret to C major Position 6
    /// (frets 5–9), C major pentatonic Position 5 (frets 5–8). Not Position 1.
    @Test func aNumberTheScaleDoesNotHaveGivesTheNearestPosition() {
        let found = fretboard.position(Position.ID(number: 6), of: cPentatonic)
        #expect(found?.scale == cPentatonic)
        #expect(found?.number == 5)
        #expect(found?.frets == 5...8)
    }

    /// Minor pentatonic and blues go by the natural minor's position of that number: A natural minor Position 7.
    @Test func minorSideScalesGoByTheNaturalMinorsPosition() throws {
        let seven = try #require(fretboard.positions(of: Scale(.naturalMinor, tonic: .a))
            .first { $0.id == Position.ID(number: 7) })
        for kind in [Scale.Kind.minorPentatonic, .blues] {
            let scale = Scale(kind, tonic: .a)
            let nearest = try #require(fretboard.position(of: scale, nearest: seven))
            #expect(fretboard.position(Position.ID(number: 7), of: scale) == nearest)
        }
    }

    /// With a capo high up, a position the scale has but that doesn't fit the neck isn't swapped for another.
    @Test func nilWhenTheScaleHasThatPositionButItIsOffTheNeck() {
        let capoed = Fretboard(tuning: .standard, capo: 12)
        let placed = Set(capoed.positions(of: cMajor).map(\.number))
        let offTheNeck = (1...7).filter { !placed.contains($0) }
        #expect(!placed.isEmpty)
        #expect(!offTheNeck.isEmpty)
        for number in offTheNeck {
            #expect(capoed.position(Position.ID(number: number), of: cMajor) == nil)
        }
    }
}
