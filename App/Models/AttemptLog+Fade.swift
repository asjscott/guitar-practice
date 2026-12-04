import Foundation
import PracticeCore
import SwiftData
import TheoryCore

extension AttemptLog {
    /// The fade levels reached in these positions, and by triads on these string sets, worked out from everything logged
    /// in them, a level a run at most. The run `current` (a session's id, or `RunLog.runID`) is left going: its prompts
    /// are still played at the levels from before it. What can't be read is left out.
    func fadeLevels(in positions: [Position.ID], on stringSets: Set<StringSet>, current: UUID? = nil) -> FadeLevels {
        FadeLevels(runs: passNotes(in: positions), voicings: voicingNotes(on: stringSets), current: current)
    }

    private func passNotes(in positions: [Position.ID]) -> [(run: UUID?, group: UUID, note: FadeLevels.Note)] {
        guard !positions.isEmpty else { return [] }
        // Only these positions' notes, since fetching every pass ever logged would hold up the start of a run.
        // And the CAGED shapes logged before Phase 4c that became them in some scale: which, for the attempt's scale,
        // is sorted out when it is read (see `SavedPosition`). 3NPS patterns don't carry over.
        let book = SavedPosition.system, numbers = positions.map(\.number)
        let caged = SavedPosition.caged, shapes = SavedPosition.cagedShapes(becoming: numbers)
        let inPasses = #Predicate<LoggedAttempt> { attempt in
            (attempt.positionSystem == book && (attempt.positionNumber.flatMap { numbers.contains($0) } ?? false))
                || (attempt.positionSystem == caged && (attempt.positionNumber.flatMap { shapes.contains($0) } ?? false))
        }
        let notes = FetchDescriptor<LoggedAttempt>(predicate: inPasses, sortBy: [SortDescriptor(\.date)])
        let attempts = (try? context.fetch(notes)) ?? []
        return attempts.compactMap { attempt in
            guard let group = attempt.groupID, let note = FadeLevels.Note(attempt) else { return nil }
            return (attempt.fadeRun, group, note)
        }
    }

    private func voicingNotes(on stringSets: Set<StringSet>) -> [(run: UUID?, group: UUID, note: FadeLevels.VoicingNote)] {
        guard !stringSets.isEmpty else { return [] }
        let sets = stringSets.map(\.rawValue)
        let onSets = #Predicate<LoggedAttempt> { attempt in attempt.stringSet.flatMap { sets.contains($0) } ?? false }
        let notes = FetchDescriptor<LoggedAttempt>(predicate: onSets, sortBy: [SortDescriptor(\.date)])
        let attempts = (try? context.fetch(notes)) ?? []
        return attempts.compactMap { attempt in
            guard let group = attempt.groupID, let note = FadeLevels.VoicingNote(attempt) else { return nil }
            return (attempt.fadeRun, group, note)
        }
    }
}

extension LoggedAttempt {
    /// The run its fade levels move in: its run id, or for one logged in a session before run ids (V4), the session's
    /// id, which is what a session's attempts log as their run since.
    var fadeRun: UUID? { runID ?? session?.id }
}

extension FadeLevels.Note {
    /// Nil unless the attempt was in a pass and saved its level: one logged at the old fade stages, before levels, is
    /// left out (the player chose a fresh start over carrying stages over), as is one whose saved facts are unusable.
    fileprivate init?(_ attempt: LoggedAttempt) {
        guard let kind = attempt.scaleKind.flatMap(Scale.Kind.init),
              let position = SavedPosition.id(system: attempt.positionSystem, number: attempt.positionNumber, octave: 0,
                                              of: kind),
              let size = attempt.groupSize, let place = attempt.groupPlace, let outcome = attempt.outcome,
              let level = attempt.fadeLevel, !attempt.tuning.isEmpty else { return nil }
        let subject = FadeLevels.Subject(tuning: Tuning(attempt.tuning.map { Pitch($0) }), scaleKind: kind,
                                         position: position)
        self.init(subject: subject, level: FadeLevel(level), hinted: attempt.hinted ?? false, size: size, place: place,
                  outcome: outcome, firstRight: attempt.firstRight)
    }
}

extension FadeLevels.VoicingNote {
    /// Nil unless the attempt was in a triad and saved its level (one logged at the old stages is left out), or if
    /// what is saved is unusable.
    fileprivate init?(_ attempt: LoggedAttempt) {
        guard let quality = attempt.chordQuality.flatMap(Triad.Quality.init), let set = attempt.stringSet.flatMap(StringSet.init),
              let inversion = attempt.inversion.flatMap(Triad.Inversion.init), let place = attempt.groupPlace,
              let outcome = attempt.outcome, let level = attempt.fadeLevel, !attempt.tuning.isEmpty else { return nil }
        let shape = FadeLevels.VoicingShape(tuning: Tuning(attempt.tuning.map { Pitch($0) }), quality: quality,
                                            inversion: inversion, stringSet: set)
        self.init(shape: shape, level: FadeLevel(level), hinted: attempt.hinted ?? false, groupPlace: place,
                  outcome: outcome, firstRight: attempt.firstRight)
    }
}

extension AttemptLog {
    /// The note drills' speed levels, worked out from every note logged with a level, a level a run at most. The run
    /// `current` is left going: its notes are still played at the levels from before it.
    func speedLevels(current: UUID? = nil) -> SpeedLevels {
        let ids = DrillKind.speedDrills.map(\.id)
        let withLevels = #Predicate<LoggedAttempt> { attempt in ids.contains(attempt.drill) && attempt.fadeLevel != nil }
        let notes = FetchDescriptor<LoggedAttempt>(predicate: withLevels, sortBy: [SortDescriptor(\.date)])
        let attempts = (try? context.fetch(notes)) ?? []
        return SpeedLevels(runs: attempts.compactMap { attempt in
            guard let kind = DrillKind.speedDrills.first(where: { $0.id == attempt.drill }), let level = attempt.fadeLevel
            else { return nil }
            let isClean = attempt.outcome == .answered && attempt.firstRight
            return (attempt.fadeRun, SpeedLevels.Note(kind: kind, level: FadeLevel(level), isClean: isClean))
        }, current: current)
    }
}
