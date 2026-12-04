import Foundation

extension Position.ID {
    /// The book's position with the same notes as a CAGED shape logged before Phase 4c, in a scale of this kind, at the
    /// same octave; nil where no position has those notes (ADR 0008). The shapes were saved as 1–5 (E D C A G), named
    /// in minor scales after the relative major's shapes; 3NPS patterns have no position with the same notes.
    public init?(cagedShape number: Int, octave: Int, of kind: Scale.Kind) {
        guard (1...5).contains(number), let position = Self.carryOver(kind)[number - 1] else { return nil }
        self.init(number: position, octave: octave)
    }

    /// The position each of the E D C A G shapes became.
    private static func carryOver(_ kind: Scale.Kind) -> [Int?] {
        switch kind {
        case .major: [7, nil, 3, nil, nil]
        case .naturalMinor: [2, nil, 5, nil, nil]
        case .majorPentatonic: [1, 2, 3, 4, 5]
        case .minorPentatonic, .blues: [2, 3, 4, 5, 1]
        }
    }
}
