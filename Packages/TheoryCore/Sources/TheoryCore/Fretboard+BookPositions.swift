import Foundation

/// The book's positions for any tuning (ADR 0008).
extension Fretboard {
    /// The book's positions of a scale, placed between the capo and the last fret, ordered up the neck (by lowest
    /// fret, then number). Each appears at its lowest fit and, when it fits, an octave higher.
    ///
    /// Position *n* starts on the scale's *n*-th degree on string 6, numbered from the scale's own tonic: 7 for major
    /// and natural minor, 5 for the pentatonic scales and blues. Named "Position *n*" in every tuning.
    ///
    /// In a dropped tuning (Drop D) the position is the standard one: strings 5–1 unchanged, and string 6 plays the
    /// standard position's string-6 pitches, a whole tone's two frets higher.
    public func positions(of scale: Scale) -> [Position] {
        // A dropped low string plays the standard position's string-6 pitches: the position is built on the undropped
        // neck, then string 6 moves up by the drop (Drop D: 2 frets).
        let shapeBoard = Fretboard(tuning: tuning.undroppingLowString ?? tuning)
        let low = strings.lowerBound
        let drop = (shapeBoard.tuning.openPitch(ofString: low) - tuning.openPitch(ofString: low)).semitones
        func moved(_ location: FretboardLocation) -> FretboardLocation {
            location.string == low ? FretboardLocation(string: low, fret: location.fret + drop) : location
        }

        let numbers = scale.kind.isSevenNote ? 1...7 : 1...5
        return numbers.flatMap { number -> [Position] in
            let relative = scale.kind.isSevenNote
                ? (locations: shapeBoard.sevenNoteWalk(scale.pitchClasses, from: number - 1), stretches: [])
                : shapeBoard.pentatonicWalk(pentatonic(of: scale), from: number - 1)
            return placements(of: relative.locations.map(moved), choices: relative.stretches.map { $0.map(moved) })
                .compactMap { scale.kind == .blues ? withFlatFifths($0, of: scale) : $0 }
                .enumerated().map { octave, locations in
                    let id = Position.ID(system: .book, number: number, octave: octave)
                    return Position(id: id, scale: scale, name: id.name(in: tuning), locations: locations)
                }
        }
        .sortedUpTheNeck()
    }

    /// The pentatonic a five- or six-note scale's positions walk: its own, or for blues the minor pentatonic.
    private func pentatonic(of scale: Scale) -> [PitchClass] {
        scale.kind == .blues ? Scale(.minorPentatonic, tonic: scale.tonic).pitchClasses : scale.pitchClasses
    }

    /// A placed minor pentatonic position with blues's ♭5 one fret above every 4th, on the 4th's string. Nil if one
    /// would be off the neck.
    private func withFlatFifths(_ locations: [FretboardLocation], of scale: Scale) -> [FretboardLocation]? {
        let fourth = scale.tonic.pitchClass + Interval(5)
        let flatFifths = locations.filter { pitch(at: $0).pitchClass == fourth }.map {
            FretboardLocation(string: $0.string, fret: $0.fret + 1)
        }
        return flatFifths.allSatisfy(isPlayable) ? locations + flatFifths : nil
    }

    /// A pentatonic position in relative frets: two notes a string from `notes[start]` on string 6, and for each note
    /// that would still be skipped (in tunings without standard intervals), where it can be played, the best first.
    private func pentatonicWalk(_ notes: [PitchClass], from start: Int)
        -> (locations: [FretboardLocation], stretches: [[FretboardLocation]]) {
        let core = walk(notes, from: start, notesPerString: 2)
        let skipped = skippedNotes(in: core, of: Set(notes))
        return (core, skipped.map { stretches(to: $0, from: core, core: core) })
    }

    /// A seven-note position in relative frets, from `notes[start]` on string 6. The window is that note's fret *f* to
    /// *f*+4; the hand covers four of those frets, *f*+1 to *f*+4 (the index finger stretches back) or *f* to *f*+3 (the
    /// little finger stretches up). The walk with fewer stretches wins; on a tie, the index finger's.
    private func sevenNoteWalk(_ notes: [PitchClass], from start: Int) -> [FretboardLocation] {
        let first = relativeFret(of: notes[start], onString: strings.lowerBound, near: nil)
        let window = first...first + 4
        let walks = [first + 1...first + 4, first...first + 3].map {
            walk(notes, from: start, window: window, hand: $0)
        }
        return walks.min { $0.stretches < $1.stretches }!.locations
    }

    /// Up the scale from `notes[start]` on string 6. Each note goes on the current string if under the hand, else on
    /// the next string if under the hand there, else on the current string then the next if in the window (a stretch).
    /// In tunings without standard intervals a note can fit none of these: it then goes on the current or next string
    /// at the fret nearest the window, at most 2 frets outside it (also a stretch; the current string on a tie). The
    /// walk ends at the first note that fits nowhere; on the top string, at the first outside the window.
    private func walk(_ notes: [PitchClass], from start: Int, window: ClosedRange<Int>,
                      hand: ClosedRange<Int>) -> (locations: [FretboardLocation], stretches: Int) {
        var string = strings.lowerBound
        var midi = tuning.openPitch(ofString: string).midi + window.lowerBound
        var locations = [FretboardLocation(string: string, fret: window.lowerBound)]
        var stretches = 0
        var index = start
        while true {
            midi += notes[index % notes.count].interval(upTo: notes[(index + 1) % notes.count]).semitones
            index += 1
            let choices = (string..<min(string + 2, strings.upperBound)).map {
                FretboardLocation(string: $0, fret: midi - tuning.openPitch(ofString: $0).midi)
            }
            func outside(_ location: FretboardLocation) -> Int {
                max(0, window.lowerBound - location.fret, location.fret - window.upperBound)
            }
            let nearest = choices.count == 2 ? choices.min { outside($0) < outside($1) } : nil
            let next: FretboardLocation
            if let underHand = choices.first(where: { hand.contains($0.fret) }) {
                next = underHand
            } else if let inWindow = choices.first(where: { window.contains($0.fret) }) {
                next = inWindow
                stretches += 1
            } else if let nearest, outside(nearest) <= 2 {
                next = nearest
                stretches += 1
            } else {
                break
            }
            locations.append(next)
            string = next.string
        }
        return (locations, stretches)
    }
}
