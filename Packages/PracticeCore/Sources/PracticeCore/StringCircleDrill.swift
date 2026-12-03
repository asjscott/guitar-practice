import TheoryCore

extension DrillKind {
    public static let stringCircle = DrillKind(
        id: "stringCircle", module: .notes, title: "String circle",
        instructions: "Each key’s tonic round the circle of 4ths along string 6, then each string up to string 1, at its lowest fret.",
        symbol: "arrow.clockwise.circle.fill", traits: .goesRoundTheCircle, rules: StringCircleRules.self)
}

/// String circle: Note circle's other day. Each string from 6 to 1 in turn, round the circle of fourths from the setup's
/// key along it, finding each key's tonic at its lowest fret from the capo to capo + 12: 72 prompts. A location never
/// times out; a skip leaves the circle not clean. The run ends with the circle. One attempt per prompt, grouped by key
/// (six each, one per string), all in circle 0, so that a circle's result reads as Note circle's does.
public struct StringCircleRules: DrillRules {
    public static var kind: DrillKind { .stringCircle }

    public let setup: DrillSetup
    /// The circle, from the setup's key.
    private let keys: [Key]
    /// Every prompt in order: string by string, round the circle on each.
    private let order: [(key: Int, location: FretboardLocation)]
    private var next = 0

    public init(setup: DrillSetup) {
        self.setup = setup
        let keys = setup.chosenKey.circleOfFourths
        self.keys = keys
        let fretboard = setup.fretboard
        let frets = fretboard.capo...min(fretboard.capo + NoteCircleRules.fretSpan, Fretboard.frets.upperBound)
        order = fretboard.strings.flatMap { string in
            keys.indices.compactMap { index in
                fretboard.locations(onString: string, frets: frets)
                    .first { fretboard.pitch(at: $0).pitchClass == keys[index].tonic.pitchClass }
                    .map { (index, $0) }
            }
        }
    }

    public mutating func begin() { next = 0 }

    public mutating func nextPrompt(after previous: NotePrompt?) -> NotePrompt? {
        guard next < order.count else { return nil }
        defer { next += 1 }
        let (key, location) = order[next]
        return NotePrompt(name: keys[key].tonic, string: location.string, target: location, sweep: key)
    }

    /// Twelve frets always hold every note on every string.
    public var nothingToPromptReason: String? { nil }

    public func judge(_ answer: DrillAnswer, for prompt: NotePrompt) -> DrillJudgement {
        setup.judgeExactPitch(answer, for: prompt)
    }

    public func correctLocations(for prompt: NotePrompt) -> [FretboardLocation] {
        prompt.target.map { [$0] } ?? []
    }

    public func group(for prompt: NotePrompt) -> AttemptGroup? {
        guard let key = prompt.sweep else { return nil }
        let strings = order.filter { $0.key == key }.map(\.location.string)
        return AttemptGroup(number: key, size: strings.count, place: strings.firstIndex(of: prompt.string), circle: 0)
    }

    public var isTimed: Bool { false }

    /// Straight on along a string, with a pause between strings, the clock running; the circle's end is held long
    /// enough to read its time.
    public func transition(after attempt: Attempt) -> DrillTransition {
        guard let target = attempt.prompt.target, let index = order.firstIndex(where: { $0.location == target }) else {
            return .continuous
        }
        if index + 1 == order.count { return DrillTransition(pause: DrillTiming.revealPause, timesFromLastPrompt: false) }
        return order[index + 1].location.string == target.string ? .continuous
            : DrillTransition(pause: DrillTiming.correctPause, timesFromLastPrompt: true)
    }

    public var resumeRule: DrillResumeRule { .samePrompt(keepingWrongAnswers: true) }

    public func display(of moment: DrillMoment) -> DrillDisplay {
        let prompt = moment.prompt
        let key = prompt.sweep ?? 0
        let name = keys[key].tonic.description
        let onString = order.filter { $0.location.string == prompt.string }
        let place = onString.firstIndex { $0.key == key } ?? 0
        let dealtWith = moment.attempts.filter { $0.prompt.string == prompt.string }

        var display = DrillDisplay(standard: moment, in: setup)
        display.headline = "\(name) on \(prompt.stringLabel(in: setup.fretboard.tuning))"
        display.subline = "on \(prompt.stringLabel(in: setup.fretboard.tuning)) · \(place + 1) of \(onString.count)"
        display.highlightedStrings = [prompt.string]
        display.markers = dealtWith.filter { !$0.skipped }.compactMap { attempt in
            guard let location = attempt.prompt.target, let index = attempt.prompt.sweep else { return nil }
            return DrillDisplay.Marker(location: location, label: keys[index].tonic.description, isAnswer: true,
                                       isLastPlayed: attempt == dealtWith.last)
        }
        if display.result != .wrong, let last = moment.attempts.last, let text = last.rightAnswerText {
            display.feedback = text
        }
        display.circle = CircleProgress(at: moment, keys: keys, place: key, best: setup.circleBest)
        return display
    }
}
