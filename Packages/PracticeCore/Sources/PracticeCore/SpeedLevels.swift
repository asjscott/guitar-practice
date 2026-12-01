import TheoryCore

/// A note drill's prompt, as logged: the speed level it was played at.
public struct SpeedFacts: Hashable, Sendable {
    public var level: FadeLevel

    public init(level: FadeLevel) {
        self.level = level
    }
}

extension DrillKind {
    /// The drills that have speed levels: step 2's.
    public static let speedDrills: [DrillKind] = [.notePlayIt, .fretNameIt, .hearFindIt]

    public var hasSpeedLevels: Bool { Self.speedDrills.contains(self) }

    /// The time limit of a note at a speed level: at 0 the drill's own (10 s; Hear → find it 15 s), then 3, 2.5, 2,
    /// 1.6, 1.3 and 1 s, half as long again in Hear → find it.
    public func timeLimit(at level: FadeLevel) -> Duration {
        let milliseconds = level > .first ? Self.speedLimits[level.number - 1] : 10_000
        return .milliseconds(self == .hearFindIt ? milliseconds * 3 / 2 : milliseconds)
    }

    /// Levels 1–6, in milliseconds.
    private static let speedLimits = [3_000, 2_500, 2_000, 1_600, 1_300, 1_000]
}

/// The speed level each note drill has reached, worked out from the log and never stored: like a fade level
/// (`FadeLadder`), up one level a session or run if every note of it was right first time within the time limit, down one
/// if any wasn't. Each drill has its own.
public struct SpeedLevels: Hashable, Sendable {
    /// A logged note of a note drill.
    public struct Note: Hashable, Sendable {
        public var kind: String
        public var level: FadeLevel
        /// Right first time, within the time limit.
        public var isClean: Bool

        public init(kind: DrillKind, level: FadeLevel, isClean: Bool) {
            self.kind = kind.id
            self.level = level
            self.isClean = isClean
        }
    }

    private var ladder = FadeLadder<String>()

    public init() {}

    /// From logged notes, oldest first, each with its run (a session's, or a run's in free practice). The runs are
    /// counted in the order they ended, `current` last; it is left going, so that its notes still play at the levels
    /// reached before it. A note without a run is a run of its own.
    public init<Run: Hashable>(runs log: [(run: Run?, note: Note)], current: Run? = nil) {
        var order: [Int] = []
        var members: [Int: [Note]] = [:]
        var runIndex: [Run: Int] = [:]
        var currentIndex: Int?
        for (position, entry) in log.enumerated() {
            let index: Int
            if let run = entry.run {
                index = runIndex[run] ?? position
                runIndex[run] = index
                if run == current { currentIndex = index }
            } else {
                index = position
            }
            members[index, default: []].append(entry.note)
            order.removeAll { $0 == index }
            order.append(index)
        }
        for index in order where index != currentIndex {
            for note in members[index] ?? [] { ladder.count(note.kind, playedAt: note.level, isClean: note.isClean) }
            ladder.endRun()
        }
        for note in currentIndex.flatMap({ members[$0] }) ?? [] {
            ladder.count(note.kind, playedAt: note.level, isClean: note.isClean)
        }
    }

    /// What its notes are played at: the level reached before this run.
    public func level(of kind: DrillKind) -> FadeLevel { ladder.level(of: kind.id) }

    /// Where this run takes it.
    public func levelAfterRun(of kind: DrillKind) -> FadeLevel { ladder.levelAfterRun(of: kind.id) }
}

extension FadeLevel {
    /// "Level 2 · 2.5 s a note", for a note drill.
    func speedText(for kind: DrillKind) -> String {
        let seconds = kind.timeLimit(at: self) / .seconds(1)
        let text = seconds == seconds.rounded() ? "\(Int(seconds))" : String(format: "%.1f", seconds)
        return "\(self) · \(text) s a note"
    }
}
