import Foundation

/// Placement of positions (ADR 0008): a position's locations are generated
/// in relative frets (any octave, possibly below the nut), then placed at the lowest fret where
/// they fit wholly between the capo and the last fret, plus an octave-up copy when that fits too.
extension Fretboard {
    /// The placements of a position given in relative frets: the lowest that fits, then the
    /// octave-up copy if it fits. Empty when it fits nowhere (a high capo).
    ///
    /// A position can also have notes with a choice of locations, the best first: each placement takes the first that
    /// fits there, and fits only if they all have one.
    func placements(of relativeLocations: [FretboardLocation],
                    choices: [[FretboardLocation]] = []) -> [[FretboardLocation]] {
        guard let low = relativeLocations.map(\.fret).min() else { return [] }
        // The smallest octave shift that lifts the lowest fret to the capo or above.
        let lowest = Int((Double(playableFrets.lowerBound - low) / 12).rounded(.up))
        return [lowest, lowest + 1].compactMap { shift in
            func placed(_ location: FretboardLocation) -> FretboardLocation? {
                let fret = location.fret + 12 * shift
                return playableFrets.contains(fret) ? FretboardLocation(string: location.string, fret: fret) : nil
            }
            let fixed = relativeLocations.compactMap(placed)
            let chosen = choices.compactMap { $0.lazy.compactMap(placed).first }
            return fixed.count == relativeLocations.count && chosen.count == choices.count ? fixed + chosen : nil
        }
    }

    /// `notesPerString` scale notes per string from string 6 up, starting on `notes[start]`,
    /// in relative frets. Each string's first note sits nearest the previous string's first
    /// note, which keeps the walk compact in any tuning (and is the plain pitch walk in rising
    /// ones). Pentatonic positions walk two per string.
    func walk(_ notes: [PitchClass], from start: Int, notesPerString: Int) -> [FretboardLocation] {
        var locations: [FretboardLocation] = []
        var anchor: Int?
        for string in strings {
            let index = start + notesPerString * (string - strings.lowerBound)
            let first = relativeFret(of: notes[index % notes.count], onString: string, near: anchor)
            var fret = first
            locations.append(FretboardLocation(string: string, fret: fret))
            for step in 1..<notesPerString {
                let previous = notes[(index + step - 1) % notes.count]
                fret += previous.interval(upTo: notes[(index + step) % notes.count]).semitones
                locations.append(FretboardLocation(string: string, fret: fret))
            }
            anchor = first
        }
        return locations
    }

    /// The relative fret of a pitch class on a string nearest to `anchor` (ties go lower);
    /// with no anchor, the lowest fret 0–11.
    func relativeFret(of pitchClass: PitchClass, onString string: Int, near anchor: Int?) -> Int {
        let open = tuning.openPitch(ofString: string).pitchClass
        let base = open.interval(upTo: pitchClass).semitones
        guard let anchor else { return base }
        let up = (base - anchor % 12 + 24) % 12
        return up < 6 ? anchor + up : anchor + up - 12
    }
}

/// Stretches for notes a pentatonic walk would skip (ADR 0008).
extension Fretboard {
    /// The notes not played between the lowest and the highest of some locations, as MIDI numbers (relative frets can
    /// be below the nut).
    func skippedNotes(in locations: [FretboardLocation], of notes: Set<PitchClass>) -> [Int] {
        let played = Set(locations.map(midi))
        guard let lowest = played.min(), let highest = played.max() else { return [] }
        return (lowest...highest).filter { !played.contains($0) && notes.contains(PitchClass($0)) }
    }

    /// Where a skipped note can be played: in the window or as near it as it gets, the string whose notes then span the
    /// fewest frets first (ties go to the lower string).
    func stretches(to note: Int, core: [FretboardLocation]) -> [FretboardLocation] {
        let options = strings.map { string -> (location: FretboardLocation, outside: Int, span: Int) in
            let fret = note - tuning.openPitch(ofString: string).midi
            let window = window(of: core, onString: string)
            let onString = (core.filter { $0.string == string } + [FretboardLocation(string: string, fret: fret)]).fretSpan
            return (FretboardLocation(string: string, fret: fret),
                    max(0, window.lowerBound - fret, fret - window.upperBound), onString.count)
        }
        let nearest = options.map(\.outside).min()
        return options.filter { $0.outside == nearest }.sorted { $0.span < $1.span }.map(\.location)
    }

    func midi(_ location: FretboardLocation) -> Int {
        tuning.openPitch(ofString: location.string).midi + location.fret
    }

    /// The frets on a string where a pentatonic position's skipped notes are added: the fret window of the pentatonic
    /// notes on every string above the lowest, which on the lowest string also stretches to cover that string's own two
    /// notes.
    ///
    /// The lowest string is left out of the window so that an odd low string moves only its
    /// own notes. In standard tuning strings 6 and 1 hold the same frets, so this is the whole
    /// position's window.
    func window(of core: [FretboardLocation], onString string: Int) -> ClosedRange<Int> {
        let lowest = strings.lowerBound
        let upper = core.filter { $0.string != lowest || strings.count == 1 }.map(\.fret)
        let frets = string == lowest ? upper + core.filter { $0.string == lowest }.map(\.fret) : upper
        return frets.min()!...frets.max()!
    }
}

extension Fretboard {
    /// Where to play a scale near a position of another: the scale's position, of any number, with the nearest lowest
    /// fret (seven positions and five can't share numbers), ties to the lower. Nil if there is none on the neck.
    public func position(of scale: Scale, nearest position: Position) -> Position? {
        // They come up the neck, and the first of equals is kept.
        positions(of: scale).min { $0.distance(from: position) < $1.distance(from: position) }
    }
}

extension Fretboard {
    /// A chosen position of a scale: that placement, else the same position's lowest. Where the scale has no position
    /// of that number (Position 6 of a pentatonic scale, chosen in a seven-note one), the position nearest the
    /// seven-note scale's of that number on the same tonic (major for the major side, natural minor for the minor
    /// side). Nil when the scale has that position but it doesn't fit the neck.
    public func position(_ id: Position.ID, of scale: Scale) -> Position? {
        let positions = positions(of: scale)
        func chosen(_ id: Position.ID, in positions: [Position]) -> Position? {
            positions.first { $0.id == id } ?? positions.first { $0.number == id.number && $0.octave == 0 }
        }
        guard !scale.kind.isSevenNote, id.number > 5 else { return chosen(id, in: positions) }
        let sevenNote = Scale(scale.kind.isMinor ? .naturalMinor : .major, tonic: scale.tonic)
        return chosen(id, in: self.positions(of: sevenNote)).flatMap { position(of: scale, nearest: $0) }
    }
}

extension Position {
    fileprivate func distance(from other: Position) -> Int { abs(frets.lowerBound - other.frets.lowerBound) }
}

extension Array where Element == Position {
    /// Ordered up the neck: by lowest fret, then position number.
    func sortedUpTheNeck() -> [Position] {
        sorted { ($0.frets.lowerBound, $0.number) < ($1.frets.lowerBound, $1.number) }
    }
}

extension Array where Element == FretboardLocation {
    /// The frets covered, lowest to highest (open strings count as fret 0). The array must not be empty.
    var fretSpan: ClosedRange<Int> {
        let frets = map(\.fret)
        return frets.min()!...frets.max()!
    }
}
