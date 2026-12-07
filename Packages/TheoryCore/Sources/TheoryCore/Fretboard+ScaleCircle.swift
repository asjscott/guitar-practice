import Foundation

extension Fretboard {
    /// The Scale circle's positions (spec #64): the theme's scale in the theme's position, then the same scale in
    /// each next key round the circle of fourths, as the course book goes round. Twelve, unless no placement of the
    /// theme's position lets the circle round, where it stops (none in any app key, position or tuning).
    ///
    /// - **Start**: each next key's position starts on the last one's string-6 note; where the next key hasn't got that
    ///   note, on the nearest string-6 note it has, a tie going lower. In the major and natural minor scales that is
    ///   always the same note or a fret lower, so the position numbers step by 4 (A major Position 1, D major 5, G
    ///   major 2 …) and the circle drifts down at most two frets.
    /// - **Placement**: from the theme. Where a start would leave the neck (below the capo, or a position past the last
    ///   fret), the circle goes from the theme's octave-up copy instead, else its octave-down copy.
    ///
    /// The direction of the passes doesn't change the positions; it is taken so callers say which way the first goes.
    public func scaleCirclePositions(from theme: Position, going direction: PassDirection) -> [Position] {
        let candidates = [theme.octave, theme.octave + 1, theme.octave - 1].compactMap { octave in
            octave == theme.octave ? theme : self.octave(octave, of: theme)
        }
        let circles = candidates.map(scaleCircle(from:))
        return circles.first { $0.count == 12 } ?? circles[0]
    }

    /// The circle from `first`, each next position starting nearest the last's start.
    private func scaleCircle(from first: Position) -> [Position] {
        var circle = [first]
        for key in first.scale.key.circleOfFourths.dropFirst() {
            guard let last = circle.last,
                  let next = position(of: Scale(first.scale.kind, in: key), startingNear: last.start) else { break }
            circle.append(next)
        }
        return circle
    }

    /// The same position in another placement (octave 0 is the lowest), if it fits the neck.
    private func octave(_ octave: Int, of position: Position) -> Position? {
        positions(of: position.scale).first {
            $0.number == position.number && $0.octave == octave
        }
    }

    /// The position of `scale` starting on `start`'s note, else on the nearest note to it that one starts on, a tie going
    /// lower. Nil if that position doesn't fit the neck there.
    private func position(of scale: Scale, startingNear start: FretboardLocation) -> Position? {
        let target = pitch(at: start)
        let positions = positions(of: scale)
        let starts = Set(positions.map { pitch(at: $0.start).pitchClass })
        guard let nearest = [0, -1, 1, -2, 2, -3, 3].lazy.map({ target + Interval($0) })
            .first(where: { starts.contains($0.pitchClass) }) else { return nil }
        return positions.first { pitch(at: $0.start) == nearest }
    }
}
