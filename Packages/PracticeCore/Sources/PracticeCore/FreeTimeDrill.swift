import TheoryCore

extension DrillKind {
    public static let freeTime = DrillKind(
        id: "freeTime", module: .progressions, title: "Free time",
        instructions: "The backing loops with the position shown: play what you like.",
        symbol: "music.note.house", traits: [.hasBacking, .needsSound, .hasNoPrompts], repeatTitle: nil) {
            FreeTimeDrill(setup: $0)
        }
}

/// Free time: the progression's backing round and round, with the position shown faintly and a voicing of the chord
/// sounding over it, and the chords as a timeline, until it is stopped. There are no prompts and no attempts, and it
/// doesn't fade. Pausing stops the backing; Resume counts it in again.
public struct FreeTimeDrill: Drill {
    public private(set) var phase: DrillPhase = .idle
    public let setup: DrillSetup
    public var attempts: [Attempt] { [] }

    private let key: Key
    private let progression: Progression?
    private let position: Position?
    private let chords: [Triad]
    private var backing: Backing?
    private var pendingBacking: [BackingRequest] = []
    private var now: Duration = .zero

    public init(setup: DrillSetup) {
        self.setup = setup
        key = setup.chosenKey
        progression = setup.options.progression
        position = setup.progressionPosition
        chords = progression?.chords(in: key) ?? []
    }

    public var kind: DrillKind { .freeTime }
    public var prompt: NotePrompt? { nil }
    public var promptStart: Duration? { nil }
    public var timeLimit: Duration { .zero }
    public func timeRemaining(at now: Duration) -> Duration? { nil }
    public var resumesSamePrompt: Bool { false }
    public var canHold: Bool { false }

    public var nothingToPromptReason: String? {
        guard let progression else { return "Choose a progression." }
        guard progression.mode == key.mode else { return "\(progression.name) isn’t in \(key)." }
        return position == nil ? "The position doesn’t fit the neck." : nil
    }

    public mutating func takeSounds() -> [DrillSoundRequest] { [] }

    public mutating func takeBacking() -> [BackingRequest] {
        defer { pendingBacking = [] }
        return pendingBacking
    }

    public mutating func handle(_ event: DrillEvent) {
        switch event {
        case .start(let now):
            guard !isRunning, nothingToPromptReason == nil else { return }
            begin(at: now)
        case .resume(let now):
            guard phase == .paused else { return }
            begin(at: now)
        case .pause(let now):
            self.now = max(self.now, now)
            guard isRunning, phase != .paused else { return }
            phase = .paused
            pendingBacking = [.stop]
        case .stop:
            guard isRunning else { return }
            phase = .idle
            pendingBacking = [.stop]
        case .backingStarted(let heard):
            backing = heard
        case .tick(let now), .played(_, _, let now), .skip(let now), .repeat(let now), .hint(_, let now):
            self.now = max(self.now, now)
        case .typed, .soundStarted, .hold, .clicksStarted, .passSettings, .fadeLevels:
            break
        }
    }

    private mutating func begin(at now: Duration) {
        guard let progression else { return }
        self.now = max(self.now, now)
        let backing = Backing(chords: zip(chords, progression.steps).map { BackingChord($0, bars: $1.bars) },
                              style: setup.options.backing.style, bpm: setup.options.backing.tempo, start: self.now)
        self.backing = backing
        pendingBacking = [.start(backing)]
        phase = .waiting
    }

    /// Where the backing is: the time through (from 0), and beats into it, negative during the count-in.
    private var place: (timeThrough: Int, beat: Double)? {
        guard let backing else { return nil }
        let first = backing.start(ofTimeThrough: 0)
        let beat = Duration.seconds(60) / backing.bpm
        guard now >= first else { return (0, (now - first) / beat) }
        let into = (now - first) / (backing.start(ofTimeThrough: 1) - first)
        let timeThrough = into.rounded(.down)
        return (Int(timeThrough), (into - timeThrough) * Double(backing.barsPerTimeThrough * Backing.beatsPerBar))
    }

    /// The index of the chord sounding now; nil during the count-in.
    private var current: Int? {
        guard let progression, let place, place.beat >= 0 else { return nil }
        let bar = Int(place.beat) / Backing.beatsPerBar
        var bars = 0
        for (index, step) in progression.steps.enumerated() {
            bars += step.bars
            if bar < bars { return index }
        }
        return chords.indices.last
    }

    private var sounding: Triad? { current.map { chords[$0] } }

    /// A voicing of the chord in the position: on the theme's string set, or in free practice one of those chosen,
    /// where it has one there; else on any.
    private func voicing(of chord: Triad, in position: Position) -> TriadVoicing? {
        let voicings = fretboard.voicings(of: chord, in: position)
        let sets = setup.theme?.stringSet.map { [$0] } ?? setup.options.stringSets
        return voicings.first { sets.contains($0.stringSet) } ?? voicings.first
    }

    /// The position faintly, and over it a voicing of the chord that sounds, in full, its notes named and its root
    /// marked; the chords as a timeline.
    public var display: DrillDisplay? {
        guard isRunning, phase != .paused, let progression, let position else { return nil }
        var markers: [DrillDisplay.Marker] = []
        if let chord = sounding, let voicing = voicing(of: chord, in: position) {
            markers = fretboard.locationsLowToHigh(of: voicing).map { location in
                let pitchClass = fretboard.pitch(at: location).pitchClass
                let name = voicing.triad.notes.first { $0.pitchClass == pitchClass } ?? key.spell(pitchClass)
                return DrillDisplay.Marker(location: location, label: name.description,
                                           isAnswer: pitchClass == voicing.triad.root.pitchClass)
            }
        }
        var display = DrillDisplay(headline: sounding?.shortName ?? "Free time",
                                   subline: "\(progression.name) in \(key.shortName) · \(position.name)",
                                   feedback: sounding == nil ? "Counting in…" : "Play what you like", result: .waiting,
                                   markers: markers)
        display.backdrop = position.backdrop(on: fretboard)
        display.progression = progress(of: progression, fretWindow: position.fretWindow)
        return display
    }

    private func progress(of progression: Progression, fretWindow: ClosedRange<Int>) -> ProgressionProgress? {
        guard let backing, let place else { return nil }
        let blocks = zip(chords, progression.steps).map { chord, step in
            ProgressionProgress.Block(name: chord.shortName, numeral: step.numeral.text,
                                      beats: step.bars * Backing.beatsPerBar, outcome: nil)
        }
        var countIn: Int?
        if place.beat < 0, now >= backing.start {
            countIn = min(4, Int((now - backing.start) / (Duration.seconds(60) / backing.bpm)) + 1)
        }
        return ProgressionProgress(blocks: blocks, current: current, beat: place.beat, timeThrough: place.timeThrough + 1,
                                   fadeLevel: nil, countIn: countIn, tempo: backing.bpm, fretWindow: fretWindow,
                                   topNotes: nil)
    }
}
