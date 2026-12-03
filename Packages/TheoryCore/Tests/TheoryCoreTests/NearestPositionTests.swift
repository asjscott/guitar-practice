import Testing
import TheoryCore

@Suite("Nearest position of another scale")
struct NearestPositionTests {
    let fretboard = Fretboard(tuning: .standard)

    /// Seven positions and five can't share numbers: the nearest by lowest fret. C major Position 6 (frets 5–9) gives
    /// C major pentatonic Position 5 (frets 5–8); Position 2 (frets 10–14) gives Position 2 (frets 9–13).
    @Test func aSevenNotePositionGivesThePentatonicPositionWithTheNearestLowestFret() throws {
        let major = fretboard.positions(of: Scale(.major, tonic: .c))
        let pentatonic = Scale(.majorPentatonic, tonic: .c)
        let six = try #require(major.first { $0.number == 6 && $0.octave == 0 })
        let found = try #require(fretboard.position(of: pentatonic, nearest: six))
        #expect(found.scale == pentatonic)
        #expect(found.number == 5)
        #expect(found.frets == 5...8)
        let two = try #require(major.first { $0.number == 2 && $0.octave == 0 })
        #expect(fretboard.position(of: pentatonic, nearest: two)?.frets == 9...13)
    }

    /// In DADGAD, C major Position 5's octave-up copy is at frets 17–22, where F♯ major has no position holding a root:
    /// the circle starts from the octave-down copy instead.
    @Test func aCircleThatStopsHighOnTheNeckStartsAnOctaveDown() throws {
        let dadgad = Fretboard(tuning: TuningPreset.dadgad.tuning)
        let positions = dadgad.positions(of: Scale(.major, tonic: .c))
        let high = try #require(positions.first { $0.number == 5 && $0.octave == 1 })
        #expect(high.frets == 17...22)
        let circle = dadgad.scaleCirclePositions(from: high, going: .up)
        #expect(circle.count == 12)
        #expect(circle.first == positions.first { $0.number == 5 && $0.octave == 0 })
    }

    @Test func aTieGoesToTheLowerFret() {
        let scale = Scale(.majorPentatonic, tonic: .c)
        let lows = fretboard.positions(of: scale).map(\.frets.lowerBound)
        // Positions of any key whose lowest fret is one from each of two pentatonic positions.
        var ties = 0
        for key in Key.appMajorKeys {
            for position in fretboard.positions(of: key.scale) {
                let low = position.frets.lowerBound
                guard lows.contains(low - 1), lows.contains(low + 1), !lows.contains(low) else { continue }
                ties += 1
                #expect(fretboard.position(of: scale, nearest: position)?.frets.lowerBound == low - 1)
            }
        }
        #expect(ties > 0)
    }

    /// Every scale of the key has a position near every position, in any tuning: not an octave away.
    @Test(arguments: [(TuningPreset.standard, 0), (.standard, 3), (.dropD, 0), (.dadgad, 2), (.openG, 0), (.eFlatStandard, 7)])
    func inAnyTuningThereIsOneNearby(preset: TuningPreset, capo: Int) throws {
        let fretboard = Fretboard(tuning: preset.tuning, capo: capo)
        for key in Key.appMajorKeys + Key.appMinorKeys {
            for theme in fretboard.positions(of: key.scale) {
                for kind in Scale.Kind.allCases where kind.mode == key.mode {
                    let found = try #require(fretboard.position(of: Scale(kind, in: key), nearest: theme))
                    #expect(abs(found.frets.lowerBound - theme.frets.lowerBound) < 6, "\(key) \(theme.name) \(kind)")
                }
            }
        }
    }

    @Test func theSameScaleKeepsThePosition() throws {
        let major = Scale(.major, tonic: .g)
        for position in fretboard.positions(of: major) {
            #expect(fretboard.position(of: major, nearest: position) == position)
        }
    }
}
