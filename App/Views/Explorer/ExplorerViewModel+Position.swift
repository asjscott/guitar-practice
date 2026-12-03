import TheoryCore

/// What the position picker selects: the whole neck, or one position by its stable ID
/// (number, octave), so the choice survives key, scale, tuning and capo changes.
enum PositionChoice: Hashable {
    case wholeNeck
    case position(Position.ID)

    /// The explorer opens on Position 1.
    static let initial = PositionChoice.position(Position.ID(number: 1))
}

/// The scale display's position: which positions exist, which one is shown, and the header text.
extension ExplorerViewModel {
    /// The positions on offer for the current scale, ordered up the neck: seven for major and natural minor, five for
    /// the others.
    var positions: [Position] { fretboard.positions(of: scale) }

    /// The position shown, or nil for the whole neck. When the chosen placement no longer fits
    /// (for example its octave-up copy after a key change), falls back to the same position's
    /// lowest placement. When the scale has no position of that number (Position 6 of a pentatonic
    /// scale), falls back to Position 1, then to the whole neck. The choice itself is kept, so
    /// returning to a seven-note scale restores it.
    var position: Position? {
        guard case .position(let id) = positionChoice else { return nil }
        let number = scale.kind.positionNumbers.contains(id.number) ? id.number : 1
        return positions.first { $0.id == id } ?? positions.first { $0.number == number && $0.octave == 0 }
    }

    /// The picker's selection: always one of `positionOptions`.
    var selectedPosition: PositionChoice {
        get { position.map { .position($0.id) } ?? .wholeNeck }
        set { positionChoice = newValue }
    }

    /// The picker's entries after "Whole neck", up the neck.
    var positionOptions: [(choice: PositionChoice, label: String)] {
        positions.map { (.position($0.id), $0.octave == 0 ? $0.name : "\($0.name) (octave up)") }
    }

    /// The scale's locations on the neck: the chosen position's, or every one.
    var scaleLocations: [FretboardLocation] {
        position?.locations ?? fretboard.locations(of: scale)
    }

    /// Header detail in scale mode, for example "Position 1 · frets 8–12".
    var scaleDetail: String {
        guard let position else { return "Whole neck · \(fretboard.locations(of: scale).count) locations" }
        return "\(position.name) · frets \(position.frets.lowerBound)–\(position.frets.upperBound)"
    }
}
