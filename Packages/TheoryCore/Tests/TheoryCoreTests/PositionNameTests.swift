import Testing
import TheoryCore

@Suite("Position names")
struct PositionNameTests {
    @Test func positionsAreNamedByNumber() {
        #expect(Position.ID(number: 3).name == "Position 3")
        #expect(Position.ID(number: 7, octave: 1).name == "Position 7")
    }

    @Test func aPositionsNameIsItsIDs() {
        for tuning in [Tuning.standard] + [TuningPreset.dropD, .dadgad, .openG].map(\.tuning) {
            let fretboard = Fretboard(tuning: tuning, capo: 2)
            for position in fretboard.positions(of: Scale(.major, tonic: .a)) {
                #expect(position.name == position.id.name)
            }
        }
    }
}
