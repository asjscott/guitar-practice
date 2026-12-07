import Foundation

/// A playable region of the neck holding one scale in one key: one of the book's positions (see GLOSSARY.md and
/// ADR 0008), placed at a particular fret window.
///
/// Positions come from `Fretboard.positions(of:)`, already placed between the capo and the last fret, so their
/// locations are always playable.
public struct Position: Hashable, Sendable, Identifiable {
    /// Which position this is, stable across keys, tunings and capo: its number and which placement.
    public struct ID: Hashable, Sendable, Codable {
        /// 1–7 for seven-note scales, 1–5 for pentatonic and blues.
        public let number: Int
        /// 0 = the lowest placement that fits; 1 = its octave-up copy.
        public let octave: Int

        public init(number: Int, octave: Int = 0) {
            self.number = number
            self.octave = octave
        }

        /// "Position 4", in every tuning.
        public var name: String { "Position \(number)" }
    }

    public let id: ID

    /// The scale whose notes the position holds.
    public let scale: Scale

    /// Every location in the position, string 6 first, then by fret.
    public let locations: [FretboardLocation]

    /// Where it starts: the scale's *n*-th degree on string 6, for Position *n*.
    public let start: FretboardLocation

    /// `locations` begins with the start.
    init(id: ID, scale: Scale, locations: [FretboardLocation]) {
        precondition(!locations.isEmpty, "A position holds at least one location")
        self.id = id
        self.scale = scale
        start = locations[0]
        self.locations = locations.sorted { ($0.string, $0.fret) < ($1.string, $1.fret) }
    }

    /// For example "Position 1".
    public var name: String { id.name }
    public var number: Int { id.number }
    public var octave: Int { id.octave }

    /// The fret window: lowest to highest fret used.
    public var frets: ClosedRange<Int> { locations.fretSpan }

    /// The frets to show around the position: two either side, as far as the neck goes. It may go below the capo.
    public var fretWindow: ClosedRange<Int> {
        (frets.lowerBound - 2...frets.upperBound + 2).clamped(to: Fretboard.frets)
    }
}
