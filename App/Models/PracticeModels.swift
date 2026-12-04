import Foundation
import PracticeCore
import SwiftData
import TheoryCore

// The current version's models. `LoggedAttempt` is the saved record; PracticeCore's `Attempt` is the drill's.
typealias PracticeSession = PracticeSchemaV5.Session
typealias LoggedAttempt = PracticeSchemaV5.Attempt
typealias DayTheme = PracticeSchemaV5.DayTheme

enum PracticeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [PracticeSchemaV1.self, PracticeSchemaV2.self, PracticeSchemaV3.self, PracticeSchemaV4.self,
         PracticeSchemaV5.self]
    }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: PracticeSchemaV1.self, toVersion: PracticeSchemaV2.self),
         .lightweight(fromVersion: PracticeSchemaV2.self, toVersion: PracticeSchemaV3.self),
         .lightweight(fromVersion: PracticeSchemaV3.self, toVersion: PracticeSchemaV4.self),
         .lightweight(fromVersion: PracticeSchemaV4.self, toVersion: PracticeSchemaV5.self)]
    }
}

/// How a position is saved: `positionSystem`, `positionNumber` and `positionOctave` (each model has them).
///
/// The schema keeps `positionSystem` from before Phase 4c, when it said CAGED ("caged") or 3NPS
/// ("threeNotesPerString"); the book's positions (ADR 0008) are saved as "book".
enum SavedPosition {
    /// What `positionSystem` holds for a position saved since Phase 4c.
    static let system = "book"
    /// What it held for a CAGED shape, saved as 1–5 (E D C A G).
    static let caged = "caged"

    /// What a position is saved as, in that order.
    static func saving(_ id: Position.ID) -> (system: String, number: Int, octave: Int) {
        (system, id.number, id.octave)
    }

    /// The position saved as these, in a scale of this kind; nil if unusable, or if it is a CAGED shape no book
    /// position has, or a 3NPS pattern (spec #76: their fade levels start again, and a theme's counts as no position).
    static func id(system: String?, number: Int?, octave: Int?, of kind: Scale.Kind) -> Position.ID? {
        guard let number, let octave else { return nil }
        switch system {
        case Self.system: return Position.ID(number: number, octave: octave)
        case Self.caged: return Position.ID(cagedShape: number, octave: octave, of: kind)
        default: return nil
        }
    }

    /// The CAGED shapes that became one of these position numbers in some scale, as saved.
    static func cagedShapes(becoming numbers: [Int]) -> [Int] {
        (1...5).filter { shape in
            Scale.Kind.allCases.contains { kind in
                Position.ID(cagedShape: shape, octave: 0, of: kind).map { numbers.contains($0.number) } ?? false
            }
        }
    }
}

/// A theme as `Session` and `DayTheme` save it.
enum SavedTheme {
    case theme(Theme)
    /// One saved before Phase 4c whose position no book position has (see `SavedPosition`).
    case noPosition(PositionlessTheme)

    /// Nil if what is saved is unusable. A progression that isn't in the library is as none: one is picked again when
    /// the theme is next shown.
    fileprivate init?(tonic: Int?, mode: String?, system: String?, number: Int?, octave: Int?, stringSet: String?,
                      progression: String?) {
        guard let tonic, let mode = mode.flatMap(Key.Mode.init) else { return nil }
        let key = Key.app(tonic: PitchClass(tonic), mode: mode)
        let (stringSet, progression) = (stringSet.flatMap(StringSet.init), progression.flatMap(Progression.named))
        if let position = SavedPosition.id(system: system, number: number, octave: octave, of: key.scale.kind) {
            self = .theme(Theme(key: key, position: position, stringSet: stringSet, progression: progression))
        } else if system != nil, system != SavedPosition.system, number != nil, octave != nil {
            self = .noPosition(PositionlessTheme(key: key, stringSet: stringSet, progression: progression))
        } else {
            return nil
        }
    }

    var theme: Theme? {
        guard case .theme(let theme) = self else { return nil }
        return theme
    }

    /// As the theme picker sees it.
    func past(on day: String) -> PastTheme {
        switch self {
        case .theme(let theme): PastTheme(day: day, theme: theme)
        case .noPosition(let theme): PastTheme(day: day, theme: theme)
        }
    }
}

extension DayTheme {
    convenience init(day: String, theme: Theme, rerolls: Int = 0) {
        let position = SavedPosition.saving(theme.position)
        self.init(day: day, rerolls: rerolls, tonic: theme.key.tonic.pitchClass.value, mode: theme.key.mode.rawValue,
                  positionSystem: position.system, positionNumber: position.number, positionOctave: position.octave)
        stringSet = theme.stringSet?.rawValue
        progression = theme.progression?.id
    }

    /// Nil if what is saved is unusable.
    var saved: SavedTheme? {
        SavedTheme(tonic: tonic, mode: mode, system: positionSystem, number: positionNumber, octave: positionOctave,
                   stringSet: stringSet, progression: progression)
    }

    /// Nil if what is saved is unusable, or has no position (see `SavedTheme`).
    var theme: Theme? {
        get { saved?.theme }
        set {
            guard let newValue else { return }
            tonic = newValue.key.tonic.pitchClass.value
            mode = newValue.key.mode.rawValue
            (positionSystem, positionNumber, positionOctave) = SavedPosition.saving(newValue.position)
            stringSet = newValue.stringSet?.rawValue
            progression = newValue.progression?.id
        }
    }
}

extension PracticeSession {
    var state: SessionState {
        get { SessionState(rawValue: stateRaw) ?? .endedEarly }
        set { stateRaw = newValue.rawValue }
    }

    /// Nil in a session without a theme, or if what is saved is unusable.
    var savedTheme: SavedTheme? {
        SavedTheme(tonic: themeTonic, mode: themeMode, system: themePositionSystem, number: themePositionNumber,
                   octave: themePositionOctave, stringSet: themeStringSet, progression: themeProgression)
    }

    /// Nil in a session without a theme, or one whose theme has no position (see `SavedTheme`).
    var theme: Theme? {
        get { savedTheme?.theme }
        set {
            themeTonic = newValue?.key.tonic.pitchClass.value
            themeMode = newValue?.key.mode.rawValue
            let position = newValue.map { SavedPosition.saving($0.position) }
            (themePositionSystem, themePositionNumber, themePositionOctave) = (position?.system, position?.number,
                                                                               position?.octave)
            themeStringSet = newValue?.stringSet?.rawValue
            themeProgression = newValue?.progression?.id
        }
    }
}

extension LoggedAttempt {
    /// The record of an attempt at a drill, ending now.
    convenience init(_ attempt: Attempt, in drill: any Drill, date: Date, source: AttemptSource, groupID: UUID?,
                     circleID: UUID? = nil, runID: UUID? = nil, blockIndex: Int?) {
        let fretboard = drill.fretboard
        let location = attempt.prompt.target ?? attempt.location
        self.init(date: date, sourceRaw: source.rawValue, drill: drill.kind.id,
                  tuning: fretboard.tuning.openPitches.map(\.midi), capo: fretboard.capo,
                  targetName: attempt.prompt.noteName, targetPitchClass: attempt.prompt.pitchClass.value,
                  targetString: attempt.prompt.string, targetFret: location?.fret,
                  targetPitch: location.map { fretboard.pitch(at: $0).midi },
                  outcomeRaw: attempt.outcome.rawValue, firstRight: attempt.firstRight,
                  responseSeconds: attempt.responseTime.map { $0 / .seconds(1) },
                  wrongAnswers: attempt.rawWrongAnswers.map(WrongAnswerRecord.init), groupID: groupID,
                  blockIndex: blockIndex)
        groupSize = attempt.group?.size
        groupPlace = attempt.group?.place
        self.circleID = circleID
        self.runID = runID
        switch attempt.facts {
        case .pass(let facts): setFacts(facts)
        case .triad(let facts): setFacts(facts)
        case .chord(let facts): setFacts(facts)
        case .speed(let facts): fadeLevel = facts.level.number
        case nil: break
        }
    }

    private func setFacts(_ facts: PassFacts) {
        scaleKind = facts.scale.kind.rawValue
        scaleTonic = facts.scale.tonic.pitchClass.value
        (positionSystem, positionNumber, positionOctave) = SavedPosition.saving(facts.position)
        startDegree = facts.startDegree.number
        startDegreeAlteration = facts.startDegree.alteration
        tempo = facts.tempo
        beatsPerBar = facts.signature?.beats
        beatUnit = facts.signature?.unit
        passDirection = facts.direction?.rawValue
        fadeLevel = facts.fadeLevel.number
        hinted = facts.hinted
        clickOffsetSeconds = facts.clickOffset.map { $0 / .seconds(1) }
        inputDelaySeconds = facts.inputDelay / .seconds(1)
    }

    private func setFacts(_ facts: TriadFacts) {
        chordRootName = facts.triad.root.description
        chordRoot = facts.triad.root.pitchClass.value
        chordQuality = facts.triad.quality.rawValue
        inversion = facts.inversion.rawValue
        stringSet = facts.stringSet.rawValue
        fadeLevel = facts.fadeLevel?.number
        hinted = facts.fadeLevel.map { _ in facts.hinted }
    }

    private func setFacts(_ facts: ChordFacts) {
        progression = facts.progression.id
        keyTonic = facts.key.tonic.pitchClass.value
        keyMode = facts.key.mode.rawValue
        numeral = facts.numeral.text
        chordRootName = facts.triad.root.description
        chordRoot = facts.triad.root.pitchClass.value
        chordQuality = facts.triad.quality.rawValue
        (positionSystem, positionNumber, positionOctave) = SavedPosition.saving(facts.position)
        playedVoicing = facts.played.map(VoicingRecord.init)
        acceptedVoicings = facts.accepted.map(VoicingRecord.init)
        // Nil without backing (Chords in position).
        backingStyle = facts.style?.rawValue
        tempo = facts.tempo
        (beatsPerBar, beatUnit) = facts.tempo == nil ? (nil, nil) : (4, 4)
        fadeLevel = facts.fadeLevel.number
        hinted = facts.hinted
        chordOutcomeRaw = facts.outcome.rawValue
        firstOnsetSeconds = facts.firstOnset.map { $0 / .seconds(1) }
        inputDelaySeconds = facts.inputDelay / .seconds(1)
    }

    var source: AttemptSource? { AttemptSource(rawValue: sourceRaw) }

    /// What the pass, voicing or chord was played at: its level, or in older versions' attempts its stage as a level.
    var playedFadeLevel: FadeLevel? {
        fadeLevel.map(FadeLevel.init) ?? fadeStageRaw.flatMap(FadeStage.init).map(FadeLevel.init)
    }
    var outcome: Attempt.Outcome? { Attempt.Outcome(rawValue: outcomeRaw) }
}

extension VoicingRecord {
    init(_ voicing: TriadVoicing) {
        notes = voicing.locations.map { Location(string: $0.string, fret: $0.fret) }
    }
}

extension WrongAnswerRecord {
    init(_ answer: DrillAnswer) {
        switch answer {
        case .played(let pitch): self.init(pitch: pitch.midi)
        case .named(let name): self.init(name: name.description)
        }
    }
}

extension Calendar {
    /// The local calendar day, as `Session.day` and `DayTheme.day` save it: "2026-07-25".
    static func practiceDay(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    /// A count of local calendar days, one more each day.
    static func dayNumber(of date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.ordinality(of: .day, in: .era, for: date) ?? 0
    }
}
