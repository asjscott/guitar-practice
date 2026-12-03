#if DEBUG
import AppKit
import ListenCore
import PracticeCore
import SwiftUI
import TheoryCore

/// Renders the app's screens to PNGs and quits, when `GP_SNAPSHOT=<dir>` is set (see `scripts/snapshot`).
///
/// Draws the app's own offscreen windows, native controls included, so it needs no screen-recording permission.
/// Audio input is inert, so it never asks for the microphone, and the attempt log is in memory. Add a `save` for each new screen or state.
/// Not faithful: window titles ("Untitled"), and toolbar buttons in dark mode (white blobs).
@MainActor
enum Snapshots {
    private static let environment = ProcessInfo.processInfo.environment
    private static let screenSize = CGSize(width: 1100, height: 620)
    private static let audioInput = AudioInputService(defaults: emptyDefaults, isInert: true)
    /// Nothing saved: default settings, and the audio line shows the system default rather than a fallback warning.
    private static let emptyDefaults = UserDefaults(suiteName: "GuitarPractice.snapshots") ?? .standard

    /// Only screens whose names start with one of these are rendered; none means every screen.
    private static let onlyPrefixes = (environment["GP_SNAPSHOT_ONLY"] ?? "").split(separator: ",").map(String.init)
    private static let wantsSheet = environment["GP_SNAPSHOT_SHEET"] == "1"
    private static var sheet = ContactSheet()
    private static var savedCount = 0

    static var isRequested: Bool { environment["GP_SNAPSHOT"] != nil }

    static func run() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: environment["GP_SNAPSHOT_APPEARANCE"] == "dark" ? .darkAqua : .aqua)
        Task {
            emptyDefaults.removePersistentDomain(forName: "GuitarPractice.snapshots")
            do {
                try await saveAll()
                guard savedCount > 0 else { throw SnapshotError.noScreenMatches(onlyPrefixes) }
                try saveSheet()
                exit(EXIT_SUCCESS)
            } catch {
                FileHandle.standardError.write(Data("Snapshot failed: \(error)\n".utf8))
                exit(EXIT_FAILURE)
            }
        }
        app.run()
        exit(EXIT_FAILURE)
    }

    private static func saveAll() async throws {
        try await save("explorer", ExplorerView(model: ExplorerViewModel()))

        let tuner = TunerViewModel()
        try await save("tuner-silent", TunerView(model: tuner))
        try await save("tuner-sounding", TunerView(model: tuner)) {
            tuner.show(TunerReading(frequency: 83.3))
        }

        let drill = DrillViewModel()
        try await save("drill-idle", DrillView(model: drill))
        drill.stop()
        try await save("drill-waiting", DrillView(model: drill)) { drill.start(seed: 1) }
        drill.stop()
        try await save("drill-wrong", DrillView(model: drill)) {
            drill.start(seed: 1)
            drill.playForSnapshot(right: false)
        }
        // Right answers advance after a short pause, so pause the run to hold the lit neck still.
        drill.stop()
        try await save("drill-correct", DrillView(model: drill), settle: .milliseconds(150)) {
            drill.start(seed: 1)
            drill.playForSnapshot(right: true)
        }

        drill.stop()
        try await save("drill-skipped", DrillView(model: drill)) {
            drill.start(seed: 1)
            drill.skip()
        }
        drill.stop()
        try await save("drill-paused", DrillView(model: drill)) {
            drill.start(seed: 1)
            drill.togglePause()
        }
        drill.stop()
        try await save("drill-paused-no-input", DrillView(model: drill), neededBy: "drill-back-while-paused") {
            drill.start(seed: 1)
            drill.inputChanged(AudioInputState(permission: .granted, device: nil, devices: [], isRunning: false))
        }
        // Leaving paused it; coming back, the same run is there.
        try await save("drill-back-while-paused", DrillView(model: drill)) { precondition(drill.isPaused) }
        drill.stop()
        try await save("drill-access-asked", DrillView(model: drill)) {
            drill.inputChanged(AudioInputState(permission: .undetermined, device: nil, devices: [], isRunning: false))
        }
        drill.stop()
        try await save("drill-nothing-to-prompt", DrillView(model: drill)) {
            drill.tuning = TuningPreset.eFlatStandard.tuning
            drill.capo = 12
        }

        let hear = DrillViewModel()
        hear.kind = .hearFindIt
        hear.stop()
        try await save("hear-waiting", DrillView(model: hear)) { hear.start(seed: 1) }
        hear.stop()
        try await save("hear-wrong", DrillView(model: hear)) {
            hear.start(seed: 1)
            hear.playForSnapshot(right: false)
        }
        hear.stop()
        try await save("hear-correct", DrillView(model: hear), settle: .milliseconds(150)) {
            hear.start(seed: 1)
            hear.skip()
            hear.playForSnapshot(right: true)
        }
        hear.stop()
        try await save("hear-timed-out", DrillView(model: hear)) {
            hear.start(seed: 1)
            hear.timeOutForSnapshot()
        }
        let unheard = DrillViewModel()
        unheard.kind = .hearFindIt
        try await save("hear-no-output", DrillView(model: unheard),
                       sound: AppSoundOutput(isInert: true, problem: "There’s no sound output device."))

        let sweep = DrillViewModel()
        sweep.kind = .allInstances
        sweep.stop()
        try await save("drill-sweep", DrillView(model: sweep)) {
            sweep.start(seed: 1)
            sweep.playForSnapshot(right: true)
            sweep.playForSnapshot(right: true)
            sweep.skip()
            sweep.playForSnapshot(right: true)
        }
        sweep.stop()
        try await save("drill-sweep-wrong", DrillView(model: sweep)) {
            sweep.start(seed: 1)
            sweep.playForSnapshot(right: true)
            sweep.playForSnapshot(right: false)
        }
        sweep.stop()
        try await save("drill-sweep-paused", DrillView(model: sweep)) {
            sweep.start(seed: 1)
            sweep.togglePause()
        }

        try await saveNoteCircle()
        try await saveScaleCircle()
        try await saveTriadCircle()

        // Typed with real key events, so the key handling is exercised too.
        let naming = DrillViewModel()
        naming.kind = .fretNameIt
        naming.stop()
        try await save("fret-name-it-waiting", DrillView(model: naming)) { naming.start(seed: 1) }
        naming.stop()
        try await save("fret-name-it-typed", DrillView(model: naming)) {
            naming.start(seed: 1)
            type("gb")
        }
        naming.stop()
        try await save("fret-name-it-wrong", DrillView(model: naming)) {
            naming.start(seed: 1)
            type("gb\r")
        }
        naming.stop()
        try await save("fret-name-it-right", DrillView(model: naming), settle: .milliseconds(150)) {
            naming.start(seed: 1)
            naming.answerForSnapshot()
        }
        naming.stop()
        try await save("fret-name-it-timed-out", DrillView(model: naming), settle: .milliseconds(10_800)) {
            naming.start(seed: 1)
        }

        let triads = DrillViewModel()
        triads.kind = .triadPlayIt
        try await save("triad-idle", DrillView(model: triads))
        triads.stop()
        try await save("triad-waiting", DrillView(model: triads)) { triads.start(seed: 1) }
        triads.stop()
        try await save("triad-one-note", DrillView(model: triads)) {
            triads.start(seed: 1)
            triads.playForSnapshot(right: true)
        }
        triads.stop()
        // Level 1 fades over 9 s: 4.5 s in, the notes left are half gone. At level 6 only the root is shown.
        try await save("triad-fade-level-1-mid", DrillView(model: triads)) {
            triads.options.triadFade = FadeLevel(1)
            triads.start(seed: 1)
            triads.playForSnapshot(right: true)
            triads.waitForSnapshot(4.5)
        }
        triads.stop()
        try await save("triad-fade-level-6", DrillView(model: triads)) {
            triads.options.triadFade = .last
            triads.start(seed: 1)
        }
        triads.stop()
        try await save("triad-fade-level-6-one-note", DrillView(model: triads)) {
            triads.options.triadFade = .last
            triads.start(seed: 1)
            triads.playForSnapshot(right: true)
        }
        triads.stop()
        triads.options.triadFade = nil
        try await save("triad-hint", DrillView(model: triads)) {
            triads.start(seed: 1)
            triads.hint(isShown: true)
        }
        triads.stop()
        try await save("triad-wrong", DrillView(model: triads)) {
            triads.start(seed: 1)
            triads.playForSnapshot(right: true)
            triads.playForSnapshot(right: false)
        }
        triads.stop()
        try await save("triad-right", DrillView(model: triads), settle: .milliseconds(150)) {
            triads.start(seed: 1)
            for _ in 0..<3 { triads.playForSnapshot(right: true) }
        }
        triads.stop()
        try await save("triad-revealed", DrillView(model: triads)) {
            triads.start(seed: 1)
            triads.playForSnapshot(right: true)
            triads.timeOutForSnapshot()
        }
        triads.stop()
        try await save("triad-paused", DrillView(model: triads)) {
            triads.start(seed: 1)
            triads.togglePause()
        }
        triads.stop()
        // Short, with the longest headline, a key with flats and the whole neck.
        try await save("triad-whole-neck", DrillView(model: triads), size: CGSize(width: 920, height: 520)) {
            triads.options.key = .minor(.bFlat)
            triads.options.frets = 0...22
            triads.options.stringSets = [.eAD, .aDG]
            triads.start(seed: 2)
            triads.playForSnapshot(right: true)
        }
        triads.stop()
        try await save("triad-no-voicing", DrillView(model: triads)) {
            triads.options = DrillOptions()
            triads.options.stringSets = [.eAD]
            triads.options.inversions = [.root]
            triads.capo = 12
        }

        try await saveProgressions()
        try await saveChordsInPositionAndFreeTime()

        let climb = DrillViewModel()
        climb.kind = .inversions
        climb.options.stringSets = [.dGB]
        func playVoicing() { for _ in 0..<3 { climb.playForSnapshot(right: true) } }
        try await save("inversions-idle", DrillView(model: climb))
        climb.stop()
        try await save("inversions-shown", DrillView(model: climb)) { climb.start(seed: 1) }
        climb.stop()
        climb.options.triadFade = .last
        try await save("inversions-waiting", DrillView(model: climb)) { climb.start(seed: 1) }
        climb.stop()
        try await save("inversions-climbing", DrillView(model: climb)) {
            climb.start(seed: 1)
            playVoicing()
            climb.skip()
            climb.skip()
            climb.playForSnapshot(right: true)
        }
        climb.stop()
        try await save("inversions-wrong", DrillView(model: climb)) {
            climb.start(seed: 1)
            climb.playForSnapshot(right: true)
            climb.playForSnapshot(right: false)
        }
        climb.stop()
        try await save("inversions-right", DrillView(model: climb), settle: .milliseconds(150)) {
            climb.start(seed: 1)
            playVoicing()
        }
        climb.stop()
        try await save("inversions-revealed", DrillView(model: climb)) {
            climb.start(seed: 1)
            climb.playForSnapshot(right: true)
            climb.timeOutForSnapshot()
        }
        climb.stop()
        try await save("inversions-paused", DrillView(model: climb)) {
            climb.start(seed: 1)
            climb.togglePause()
        }
        climb.stop()
        // Short, with the longest line: the whole neck.
        try await save("inversions-whole-neck", DrillView(model: climb), size: CGSize(width: 920, height: 520)) {
            climb.options = DrillOptions()
            climb.options.key = .minor(.bFlat)
            climb.options.frets = 0...22
            climb.start(seed: 1)
            climb.playForSnapshot(right: true)
        }
        climb.stop()
        try await save("inversions-none", DrillView(model: climb)) {
            climb.options = DrillOptions()
            climb.options.stringSets = [.dGB]
            climb.capo = 12
        }

        try await savePasses()

        try await save("drill-not-saving", DrillView(model: DrillViewModel()), log: .inMemory(problem: "The file couldn’t be opened."))

        // A menu can't be drawn offscreen, so its items are laid out inline.
        try await save("drill-picker", DrillPicker(kind: .constant(.notePlayIt), kinds: DrillKind.all)
            .pickerStyle(.inline).padding(), size: CGSize(width: 320, height: 360))

        try await saveNecks()
        try await saveSession()

        try await save("settings-instrument", InstrumentSettingsView(), size: CGSize(width: 520, height: 640))
        let activeSessions = ActiveSessions()
        activeSessions.set(UUID(), isActive: true)
        try await save("settings-instrument-locked", InstrumentSettingsView().environment(activeSessions),
                       size: CGSize(width: 520, height: 700))
        try await save("settings-audio", AudioSettingsView(), size: CGSize(width: 520, height: 480))
        try await saveLatencyCheck()
        try await saveMetronome()
    }

    /// Settings › Audio's latency check: under way, measured, and heard too few.
    private static func saveLatencyCheck() async throws {
        guard let device = audioInput.choice?.device else { return }
        let size = CGSize(width: 520, height: 480)
        let check = LatencyCheckModel(defaults: emptyDefaults)
        defer { emptyDefaults.removeObject(forKey: AudioInputSettings.Key.inputDelay(ofDevice: device.uid)) }
        try await save("settings-audio-checking", AudioSettingsView(check: check), size: size) {
            check.showForSnapshot(.running(LatencyCheck(start: .zero), device: device.uid), progress: .click(3))
        }
        check.showForSnapshot(.idle)
        try await save("settings-audio-measured", AudioSettingsView(check: check), size: size) {
            check.storeForSnapshot(.milliseconds(18), ofDevice: device.uid)
        }
        try await save("settings-audio-try-again", AudioSettingsView(check: check), size: size) {
            check.showForSnapshot(.tooFew(heard: 4))
        }
    }

    private static func savePasses() async throws {
        let noOutput = AppSoundOutput(isInert: true, problem: "There’s no sound output device.")
        let scales = DrillViewModel()
        scales.kind = .upAndDown
        scales.options.key = .major(.a)
        scales.options.position = Position.ID(system: .caged, number: CAGEDShape.d.number)
        func run(_ rightNotes: Int = 0, then: () -> Void = {}) {
            scales.stop()
            // As it was before any pass moved it.
            emptyDefaults.removeObject(forKey: MetronomeSettings.Key.tempo(of: .upAndDown))
            scales.start(seed: 1)
            for _ in 0..<rightNotes { scales.playForSnapshot(right: true) }
            then()
        }
        try await save("pass-idle", DrillView(model: scales))
        try await save("pass-count-in", DrillView(model: scales), settle: .milliseconds(1600)) { run() }
        try await save("pass-playing", DrillView(model: scales)) { run(11) }
        try await save("pass-wrong", DrillView(model: scales)) {
            run(11) { scales.playForSnapshot(right: false) }
        }
        try await save("pass-revealed", DrillView(model: scales)) {
            run(11) { scales.timeOutForSnapshot() }
        }
        try await save("pass-clean", DrillView(model: scales), settle: .milliseconds(150)) { run(33) }
        for level in [0, 6] {
            scales.stop()
            scales.options.pass.fadeLevel = FadeLevel(level)
            try await save("pass-fade-level-\(level)", DrillView(model: scales)) { run(11) }
        }
        // Level 1, a note a second: by the 13th, about halfway through its fade.
        scales.stop()
        scales.options.pass.fadeLevel = FadeLevel(1)
        try await save("pass-fade-level-1-mid", DrillView(model: scales)) {
            run { scales.playInTimeForSnapshot(13) }
        }
        try await save("pass-hint", DrillView(model: scales)) {
            run(11) { scales.hint(isShown: true) }
        }
        try await save("pass-hinted", DrillView(model: scales), settle: .milliseconds(150)) {
            run {
                scales.hint(isShown: true)
                scales.hint(isShown: false)
                for _ in 0..<33 { scales.playForSnapshot(right: true) }
            }
        }
        scales.stop()
        scales.options.pass.fadeLevel = nil
        try await save("pass-paused", DrillView(model: scales)) {
            run(3) { scales.togglePause() }
        }
        try await save("pass-output-lost", DrillView(model: scales)) {
            run()
            scales.soundOutput = noOutput
            scales.soundProblemChanged()
        }
        try await save("pass-no-output", DrillView(model: scales), sound: noOutput, settle: .milliseconds(1600)) { run() }
        // The panel: on M mid-pass, which pauses; [ and ] then do nothing. Closing it goes on.
        try await save("pass-metronome-panel", DrillView(model: scales), settle: .milliseconds(900)) {
            run(3)
            type("]mrs[")
        } check: {
            precondition(scales.isPanelOpen && scales.isPaused && scales.passSettings.tempo == 64)
        }
        try await save("pass-metronome-panel-closed", DrillView(model: scales), settle: .milliseconds(900)) {
            run(3)
            type("mm]]")
        } check: {
            precondition(scales.isRunning && !scales.isPaused && scales.passSettings.tempo == 68)
        }
        try await save("pass-metronome-panel-esc", DrillView(model: scales), settle: .milliseconds(900)) {
            run(3)
            type("m\u{1b}")
        } check: {
            precondition(scales.isRunning && !scales.isPaused && !scales.isPanelOpen)
        }
        try await save("pass-metronome-panel-no-resume", DrillView(model: scales), settle: .milliseconds(900)) {
            run(3)
            scales.isPanelOpen = true
            scales.pause(notice: "The Mac went to sleep.")
            scales.isPanelOpen = false
        } check: {
            precondition(scales.isPaused)
        }
        try await saveFromADegree()
        // Short, with the longest headline, the longest bar and a capo.
        emptyDefaults.set("12/8", forKey: MetronomeSettings.Key.signature)
        defer { emptyDefaults.removeObject(forKey: MetronomeSettings.Key.signature) }
        scales.stop()
        try await save("pass-short", DrillView(model: scales), size: CGSize(width: 1100, height: 440)) {
            scales.capo = 2
            scales.options.key = .minor(.bFlat)
            scales.options.scaleKind = .minorPentatonic
            run(1) { scales.playForSnapshot(right: false) }
        }
        scales.stop()
        try await save("pass-metronome-panel-short", DrillView(model: scales), size: CGSize(width: 1100, height: 400)) {
            run()
            scales.isPanelOpen = true
        }
        scales.stop()
        try await save("pass-none", DrillView(model: scales)) {
            scales.capo = 12
            scales.options.position = Position.ID(system: .caged, number: CAGEDShape.d.number)
        }
        scales.stop()
        try await save("pass-summary", DrillView(model: scales), settle: .milliseconds(1500)) {
            scales.capo = 0
            scales.options.scaleKind = .major
            scales.options.key = .major(.a)
            run(33)
            scales.skip()
            scales.playForSnapshot(right: true)
            // The view has to see it running.
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                scales.stop()
            }
        }
    }

    private static func saveFromADegree() async throws {
        let model = DrillViewModel()
        model.kind = .fromADegree
        model.options.key = .minor(.a)
        model.options.scaleKind = .blues
        model.options.position = Position.ID(system: .caged, number: CAGEDShape.g.number)
        try await save("pass-from-a-degree-idle", DrillView(model: model))
        try await save("pass-from-a-degree", DrillView(model: model)) {
            model.start(seed: 1)
            for _ in 0..<4 { model.playForSnapshot(right: true) }
        }
        model.stop()
    }

    /// Nearest voicing, then Stay in position and Target top note Shown and Hidden: I–V–vi–IV in G, E shape, at
    /// 70 BPM, played along the drawn path.
    private static func saveProgressions() async throws {
        func model(_ kind: DrillKind = .nearestVoicing) -> DrillViewModel {
            let model = DrillViewModel()
            model.keepOptionsForSnapshot()
            model.kind = kind
            model.progressionKey = .major(.g)
            model.progression = Progression.named("I–V–vi–IV")!
            model.options.position = Position.ID(system: .caged, number: CAGEDShape.e.number)
            return model
        }
        let idle = model()
        try await save("progression-idle", DrillView(model: idle))
        // The 12-bar blues, which starts on the shuffle.
        let blues = model()
        blues.progression = Progression.named("12-bar blues")!
        try await save("progression-idle-blues", DrillView(model: blues))
        let noSounds = model()
        try await save("progression-no-sounds", DrillView(model: noSounds),
                       sound: AppSoundOutput(isInert: true, hasBackingSounds: false)) {
            noSounds.backingHearing.setInputBuiltInForSnapshot()
        }
        let countIn = model()
        try await save("progression-count-in", DrillView(model: countIn)) {
            countIn.start(seed: 1)
            countIn.playProgressionForSnapshot(chords: 0, untilBeat: 1.5)
        }
        countIn.stop()
        let shown = model()
        try await save("progression-shown", DrillView(model: shown)) {
            shown.start(seed: 1)
            shown.playProgressionForSnapshot(chords: 1, partial: 2, untilBeat: 9.6)
        }
        shown.stop()
        // Level 1 fades a chord of a bar over 3.6 beats: D, from beat 8, is half gone by 9.8.
        let faded = model()
        faded.options.triadFade = FadeLevel(1)
        try await save("progression-fade-level-1-mid", DrillView(model: faded)) {
            faded.start(seed: 1)
            faded.playProgressionForSnapshot(chords: 1, partial: 1, untilBeat: 9.8)
        }
        faded.stop()
        let hidden = model()
        hidden.options.triadFade = .last
        try await save("progression-fade-level-6-wrong", DrillView(model: hidden)) {
            hidden.start(seed: 1)
            hidden.playProgressionForSnapshot(chords: 18, wrong: [16], partial: 1, untilBeat: 76.8)
        }
        hidden.stop()
        let paused = model()
        try await save("progression-paused", DrillView(model: paused)) {
            paused.start(seed: 1)
            paused.playProgressionForSnapshot(chords: 1, partial: 2, untilBeat: 9.6)
            paused.togglePause()
        }
        paused.stop()
        for (kind, name) in [(DrillKind.stayInPosition, "stay"), (.targetTopNote, "top")] {
            let shown = model(kind)
            try await save("progression-\(name)-shown", DrillView(model: shown)) {
                shown.start(seed: 1)
                shown.playProgressionForSnapshot(chords: 5, partial: 2, untilBeat: 25.6)
            }
            shown.stop()
            let hidden = model(kind)
            hidden.options.triadFade = .last
            try await save("progression-\(name)-fade-level-6", DrillView(model: hidden)) {
                hidden.start(seed: 1)
                hidden.playProgressionForSnapshot(chords: 18, partial: 1, untilBeat: 76.8)
            }
            hidden.stop()
        }
    }

    /// Chords in position and Free time: I–V–vi–IV in G, E shape.
    private static func saveChordsInPositionAndFreeTime() async throws {
        func model(_ kind: DrillKind) -> DrillViewModel {
            let model = DrillViewModel()
            model.keepOptionsForSnapshot()
            model.kind = kind
            model.progressionKey = .major(.g)
            model.progression = Progression.named("I–V–vi–IV")!
            model.options.position = Position.ID(system: .caged, number: CAGEDShape.e.number)
            return model
        }
        try await save("chords-in-position-idle", DrillView(model: model(.chordsInPosition)))
        // Level 1 fades over 9 s: G played, then D's lowest note, and D half gone 4.5 s after it came up.
        let faded = model(.chordsInPosition)
        faded.options.triadFade = FadeLevel(1)
        try await save("chords-in-position-level-1-mid", DrillView(model: faded)) {
            faded.start(seed: 1)
            faded.playInTimeForSnapshot(3)
            faded.waitForSnapshot(2)
            faded.playInTimeForSnapshot(1)
            faded.waitForSnapshot(4.5)
        }
        faded.stop()
        let wrong = model(.chordsInPosition)
        wrong.options.triadFade = .last
        try await save("chords-in-position-level-6-wrong", DrillView(model: wrong)) {
            wrong.start(seed: 1)
            wrong.playInTimeForSnapshot(1)
            wrong.playForSnapshot(right: false)
        }
        wrong.stop()
        try await save("free-time-idle", DrillView(model: model(.freeTime)))
        let free = model(.freeTime)
        try await save("free-time", DrillView(model: free)) {
            free.start(seed: 1)
            // D, in the first time through.
            if let backing = free.backingForSnapshot { free.playForSnapshot([], until: backing.start + .seconds(60) / backing.bpm * 9) }
        }
        free.stop()
        try await save("free-time-no-output", DrillView(model: model(.freeTime)),
                       sound: AppSoundOutput(isInert: true, problem: "There’s no sound output device."))
    }

    private static func saveMetronome() async throws {
        let size = CGSize(width: 520, height: 800)
        func choose(_ signature: String, _ emphasis: String) {
            emptyDefaults.set(signature, forKey: MetronomeSettings.Key.signature)
            emptyDefaults.set(emphasis, forKey: MetronomeSettings.Key.emphasis)
        }
        defer {
            for key in MetronomeSettings.Key.all { emptyDefaults.removeObject(forKey: key) }
        }
        choose("4/4", "4/4:1,3")
        try await save("settings-metronome", MetronomeSettingsView(), size: size)
        choose("12/8", "")
        try await save("settings-metronome-12-8", MetronomeSettingsView(), size: size)
        choose("1/8", "1/8:")
        try await save("settings-metronome-1-8", MetronomeSettingsView(), size: size)
        choose("4/4", "4/4:1,3")
        try await save("settings-metronome-no-sound", MetronomeSettingsView(), size: size,
                       sound: AppSoundOutput(isInert: true, problem: "There’s no sound output device."))

        // Listening, on beat 1 and on beat 2, which isn't emphasised.
        let output = AppSoundOutput(isInert: true)
        for (beat, settle) in [(1, 500), (2, 1500)] {
            let metronome = Metronome(output: output, defaults: emptyDefaults)
            try await save("settings-metronome-beat-\(beat)",
                           MetronomeSettingsView().environment(metronome).environment(output),
                           size: size, settle: .milliseconds(settle)) { metronome.listen() }
        }

        // Backing: without its sounds, and listening with the click on beat 2 of the count-in.
        try await save("settings-metronome-no-backing-sounds", MetronomeSettingsView(), size: size,
                       sound: AppSoundOutput(isInert: true, hasBackingSounds: false))
        let metronome = Metronome(output: output, defaults: emptyDefaults)
        let backing = BackingPlayer(output: output, metronome: metronome)
        try await save("settings-metronome-backing", MetronomeSettingsView().environment(metronome).environment(backing)
            .environment(output), size: size, settle: .milliseconds(1100)) { backing.listen(style: .rock, withClick: true) }
        backing.stop()
        // The shuffle chosen for Listen's progression.
        emptyDefaults.set(BackingStyle.bluesShuffle.rawValue,
                          forKey: MetronomeSettings.Key.backingStyle(of: BackingPlayer.listenProgression))
        try await save("settings-metronome-backing-shuffle", MetronomeSettingsView(), size: size)
        emptyDefaults.removeObject(forKey: MetronomeSettings.Key.backingStyle(of: BackingPlayer.listenProgression))
        try await save("beats-row", BeatsRow(meter: Meter(.fourFour, emphasis: [1, 3]), current: 4).padding(),
                       size: CGSize(width: 260, height: 80))
    }

    /// The neck by itself: zoomed, and at each fade stage.
    /// Note circle from E, in layout C: idle, part way (a wrong note in the third key) and at its end, each against a
    /// best set by a slower circle logged first; part way from A minor, its keys named by tonic alone ("A", not "Am");
    /// and String circle part way along string 5.
    private static func saveNoteCircle() async throws {
        func circle(_ key: Key = .major(.e), kind: DrillKind = .noteCircle) -> (DrillViewModel, AttemptLog) {
            let model = DrillViewModel()
            let log = AttemptLog.inMemory()
            model.kind = kind
            model.options.key = key
            model.keepOptionsForSnapshot()
            model.log = log
            model.start(seed: 1)
            model.playCircleForSnapshot(every: .seconds(2))
            model.stop()
            return (model, log)
        }
        let (idle, idleLog) = circle()
        try await save("note-circle-idle", DrillView(model: idle), log: idleLog)
        let (model, log) = circle()
        try await save("note-circle-playing", DrillView(model: model), log: log) {
            model.start(seed: 1)
            model.playCircleForSnapshot(18)
            model.playForSnapshot(right: false)
        }
        model.stop()
        try await save("note-circle-end", DrillView(model: model), log: log) {
            model.start(seed: 1)
            model.playCircleForSnapshot()
        }
        model.stop()
        let (minor, minorLog) = circle(.minor(.a))
        try await save("note-circle-minor", DrillView(model: minor), log: minorLog) {
            minor.start(seed: 1)
            minor.playCircleForSnapshot(18)
        }
        minor.stop()
        let (strings, stringsLog) = circle(kind: .stringCircle)
        try await save("note-circle-by-string", DrillView(model: strings), log: stringsLog) {
            strings.start(seed: 1)
            strings.playCircleForSnapshot(15)
        }
        strings.stop()
    }

    /// Scale circle from E major's C shape, in layout C: idle; a pass mid-fade at level 1 (three notes in, seven seconds
    /// into a fade of about fifteen); the key change to A, shown whole with its first note ringed; G major's E shape
    /// at the nut, played 12 frets up; and the last level, only the roots.
    private static func saveScaleCircle() async throws {
        func circle(_ key: Key = .major(.e), _ shape: CAGEDShape = .c, level: FadeLevel? = nil) -> DrillViewModel {
            let model = DrillViewModel()
            model.kind = .scaleCircle
            model.options.key = key
            model.options.scaleKind = key.scale.kind
            model.options.position = Position.ID(system: .caged, number: shape.number)
            model.options.pass.fadeLevel = level
            model.keepOptionsForSnapshot()
            return model
        }
        try await save("scale-circle-idle", DrillView(model: circle()))
        let fading = circle(level: FadeLevel(1))
        try await save("scale-circle-fading", DrillView(model: fading)) {
            fading.start(seed: 1)
            fading.playCircleForSnapshot(3)
            fading.waitForSnapshot(4)
        }
        fading.stop()
        let change = circle()
        try await save("scale-circle-key-change", DrillView(model: change)) {
            change.start(seed: 1)
            let first = change.position.map { change.fretboard.passOrder(of: $0, going: .up).count } ?? 0
            change.playCircleForSnapshot(first)
        }
        change.stop()
        let nut = circle(.major(.g), .e)
        try await save("scale-circle-nut", DrillView(model: nut)) { nut.start(seed: 1) }
        nut.stop()
        // At the last level only the roots, without the first note ringed.
        let roots = circle(level: .last)
        try await save("scale-circle-roots", DrillView(model: roots)) { roots.start(seed: 1) }
        roots.stop()
    }

    /// Triad circle from E on D-G-B, in layout C, against a best set by a slower circle logged first: mid-climb at
    /// level 0 (fully shown), and mid-fade at level 2, half way through the 3rd voicing's fade.
    private static func saveTriadCircle() async throws {
        let model = DrillViewModel()
        let log = AttemptLog.inMemory()
        model.kind = .triadCircle
        model.options.key = .major(.e)
        model.options.stringSets = [.dGB]
        model.options.triadFade = .first
        model.keepOptionsForSnapshot()
        model.log = log
        model.start(seed: 1)
        model.playCircleForSnapshot(every: .seconds(2))
        model.stop()
        try await save("triad-circle-level-0", DrillView(model: model), log: log) {
            model.start(seed: 1)
            model.playCircleForSnapshot(7)
        }
        model.stop()
        try await save("triad-circle-mid-fade", DrillView(model: model), log: log) {
            model.options.triadFade = FadeLevel(2)
            model.start(seed: 1)
            model.playCircleForSnapshot(6)
            // Level 2 fades by 68 % of 10 s.
            model.waitForSnapshot(3.4)
        }
        model.stop()
    }

    private static func saveNecks() async throws {
        let names = Fretboard(tuning: .standard).stringNames(in: nil).map(\.description)
        func save(_ name: String, _ diagram: FretboardDiagram) async throws {
            try await Self.save("neck-\(name)", FretboardView(diagram: diagram).padding(24), size: CGSize(width: 1100, height: 400))
        }
        func zoomed(_ tonic: NoteName, _ shape: CAGEDShape, octave: Int = 0, capo: Int = 0) -> FretboardDiagram {
            let fretboard = Fretboard(tuning: .standard, capo: capo), key = Key.major(tonic)
            let id = Position.ID(system: .caged, number: shape.number, octave: octave)
            guard let position = Theme(key: key, position: id).position(on: fretboard) else {
                preconditionFailure("No such position")
            }
            var diagram = FretboardDiagram(position, in: key, on: fretboard)
            diagram.fretWindow = position.fretWindow
            return diagram
        }
        func stage(isFaint: Bool, rootsOnly: Bool = false) -> FretboardDiagram {
            var diagram = zoomed(.a, .d)
            var lastPlayed = diagram.markers.remove(at: 7)
            lastPlayed.isLastPlayed = true
            if rootsOnly { diagram.markers.removeAll { $0.role != .root } }
            for index in diagram.markers.indices { diagram.markers[index].isFaint = isFaint }
            diagram.markers.append(lastPlayed)
            return diagram
        }
        try await save("whole", FretboardDiagram(stringNames: names, highlightedStrings: [3]))
        try await save("nut", zoomed(.c, .c))
        // The nut shows, without the open strings.
        try await save("first-fret", FretboardDiagram(stringNames: names, fretWindow: 1...8))
        try await save("last-fret", zoomed(.c, .e, octave: 1))
        try await save("capo", zoomed(.d, .c, capo: 2))
        try await save("capo-inside", zoomed(.c, .e, capo: 6))
        try await save("shown", stage(isFaint: false))
        try await save("faded", stage(isFaint: true))
        try await save("hidden", stage(isFaint: true, rootsOnly: true))
        try await save("string-set", FretboardDiagram(
            stringNames: names, fretWindow: 0...12,
            markers: [.init(location: FretboardLocation(string: 2, fret: 4), label: "F♯", role: .tone, isLastPlayed: true)],
            highlightedStrings: Set(StringSet.dGB.strings)))
    }

    /// A day whose theme, picked afresh, has a string set and a progression, and whose step 2 is `noteDrill`: sessions
    /// started on it run all eight steps, the same each time.
    private static func routineDay(_ noteDrill: DrillKind = .notePlayIt) -> Date {
        let base = Date(timeIntervalSince1970: 1_790_000_000)
        let fretboard = Fretboard(tuning: .standard)
        for offset in 0..<90 {
            let date = base + Double(offset) * 86_400
            let day = Calendar.dayNumber(of: date)
            guard SessionPlanner.noteDrill(day: day, hasSound: true, hearFindItUnlocked: false) == noteDrill else { continue }
            let theme = AttemptLog.inMemory().theme(on: date, fretboard: fretboard, system: InstrumentSettings.defaultPositionSystem)
            if theme.progression != nil, theme.stringSet != nil { return date }
        }
        return base
    }

    /// A day whose theme, picked afresh, is in `key`.
    private static func themeDay(_ key: Key) -> Date {
        let base = Date(timeIntervalSince1970: 1_790_000_000)
        let fretboard = Fretboard(tuning: .standard)
        for offset in 0..<400 {
            let date = base + Double(offset) * 86_400
            let theme = AttemptLog.inMemory().theme(on: date, fretboard: fretboard, system: InstrumentSettings.defaultPositionSystem)
            if theme.key == key { return date }
        }
        return base
    }

    private static func steps(_ kinds: [DrillKind], details: [String], leftOut: Set<Int> = []) -> [RailStep] {
        kinds.enumerated().map { index, kind in
            leftOut.contains(index) ? RailStep(kind: kind, state: .leftOut, detail: "Left out")
                : RailStep(kind: kind, state: .toCome, detail: details[index])
        }
    }

    /// Layout C's rail at setup, for G major's E shape on D-G-B with I–V–vi–IV.
    private static let routineSteps = steps(
        [.noteCircle, .notePlayIt, .scaleCircle, .upAndDown, .triadCircle, .chordsInPosition, .stayInPosition, .freeTime],
        details: ["Every G, then every C, … frets 0–12", "Today’s note drill · 2:00", "G major, E shape, round all 12 keys",
                  "G major, E shape, to the clicks · 1:00", "Every inversion on D-G-B, round all 12 keys",
                  "I–V–vi–IV in the E shape, no backing", "I–V–vi–IV over the backing, rock, 70 BPM",
                  "The backing loops; play what you like"])

    private static func saveSession() async throws {
        let problems: [(String, SessionProblem)] = [
            ("access", .input(.noAccess)), ("access-asked", .input(.accessNotGiven)), ("input", .input(.noInput)),
            ("prompts", .nothingToPrompt("No natural notes in these frets and strings. Choose All notes.")),
        ]
        for (name, problem) in problems {
            try await save("session-setup-no-\(name)", SessionSetupView(
                naturalsOnly: .constant(false), range: .constant(.wholeNeck),
                theme: SessionTheme(Theme(key: .minor(.dSharp), position: Position.ID(system: .threeNotesPerString, number: 2), stringSet: .gBE),
                                    on: Fretboard(tuning: .standard)),
                reroll: nil, steps: routineSteps, problem: problem, start: {}))
        }
        // A neck that the theme has no position on.
        try await save("session-setup-no-position", SessionSetupView(
            naturalsOnly: .constant(false), range: .constant(.wholeNeck),
            theme: SessionTheme(Theme(key: .major(.c), position: Position.ID(system: .caged, number: CAGEDShape.d.number), stringSet: .eAD),
                                on: Fretboard(tuning: .standard, capo: 12)),
            reroll: {}, steps: routineSteps, problem: nil, start: {}))
        // The theme's progression, and what setup says about its backing.
        let progressionTheme = Theme(key: .major(.g), position: Position.ID(system: .caged, number: CAGEDShape.e.number),
                                     stringSet: .dGB, progression: Progression.named("I–V–vi–IV"))
        try await save("session-setup-routine", SessionSetupView(
            naturalsOnly: .constant(true), range: .constant(.first12),
            theme: SessionTheme(progressionTheme, on: Fretboard(tuning: .standard)),
            reroll: {}, steps: routineSteps, estimate: "About 33 minutes, then free time", problem: nil, start: {}))
        try await save("session-setup-notices", SessionSetupView(
            naturalsOnly: .constant(true), range: .constant(.first12),
            theme: SessionTheme(progressionTheme, on: Fretboard(tuning: .standard)),
            reroll: nil, steps: routineSteps, estimate: "About 33 minutes, then free time", problem: nil,
            backingNotices: ["No backing sounds: Progressions plays clicks. " + BackingSounds.fetchHint,
                             "The built-in microphone will hear the backing as notes: use the interface, or headphones."],
            start: {}))
        // Without a progression: steps 6–8 left out, with today's notice.
        var noProgression = progressionTheme
        noProgression.progression = nil
        try await save("session-setup-left-out", SessionSetupView(
            naturalsOnly: .constant(true), range: .constant(.first12),
            theme: SessionTheme(noProgression, on: Fretboard(tuning: .standard)),
            reroll: nil, steps: steps(routineSteps.map(\.kind), details: routineSteps.map(\.detail), leftOut: [5, 6, 7]),
            problem: nil,
            notices: ["Progressions are left out: no progression in G major has every chord in the E shape."],
            start: {}))

        let session = SessionViewModel()
        try await save("session-setup", SessionView(model: session))
        // The rail's circles from E major go round in 4ths: E, A, D.
        let eMajor = SessionViewModel()
        try await save("session-setup-e-major", SessionView(model: eMajor)) { eMajor.showTheme(on: themeDay(.major(.e))) }
        try await save("session-setup-short", SessionView(model: session), size: CGSize(width: 1100, height: 480))

        let silent = AppSoundOutput(isInert: true, problem: "There’s no sound output device.")
        try await save("session-setup-no-sound", SessionView(model: SessionViewModel()), sound: silent)

        // The whole window, with its sidebar focused: Return and Space must get through by themselves.
        try await save("session-ready-by-keys", ContentView(), settle: .milliseconds(1600)) {
            focusSidebar()
            type("\r")
        }
        try await save("session-playing-by-keys", ContentView(), settle: .milliseconds(1600)) {
            focusSidebar()
            type("\r ")
        }

        let stepTwoLength = SessionPlanner.noteDrillLength / .seconds(1)
        /// A new session on a routine day, on the Ready card of a step.
        func ready(_ kind: DrillKind, on model: SessionViewModel = session) {
            model.done()
            model.end()
            model.done()
            // As they were before any pass moved them.
            for kind in DrillKind.all { emptyDefaults.removeObject(forKey: MetronomeSettings.Key.tempo(of: kind)) }
            model.start(on: routineDay(kind == .fretNameIt ? .fretNameIt : .notePlayIt), seed: 1)
            while model.isActive, model.blockKind != kind {
                model.next()
                model.next()
            }
        }
        /// The same, playing its block.
        func play(_ kind: DrillKind, on model: SessionViewModel = session) {
            ready(kind, on: model)
            // Any sound of an earlier block is over, so that notes count.
            model.passTimeForSnapshot(2)
            model.next()
        }
        /// Plays the rest of a pass, or some of it.
        func playNotes(_ count: Int = .max) {
            for _ in 0..<min(count, 60) where session.snapshot.display?.pass?.notes.contains(where: { $0.state == .current }) == true {
                session.answerForSnapshot(right: true)
            }
        }
        /// Answers a prompt: the rest of a pass, or a whole voicing.
        func playPrompt() {
            for _ in 0..<(session.blockKind?.module == .triads ? 3 : 1) { session.answerForSnapshot(right: true) }
            playNotes()
        }

        // Each step playing, with the rail.
        try await save("session-note-circle-ready", SessionView(model: session)) { ready(.noteCircle) }
        try await save("session-note-circle", SessionView(model: session)) {
            play(.noteCircle)
            for _ in 0..<4 { session.answerForSnapshot(right: true) }
            session.answerForSnapshot(right: false)
        }
        try await save("session-waiting", SessionView(model: session)) { play(.notePlayIt) }
        try await save("session-wrong", SessionView(model: session)) {
            play(.notePlayIt)
            session.answerForSnapshot(right: false)
        }
        try await save("session-right", SessionView(model: session), settle: .milliseconds(150)) {
            play(.notePlayIt)
            session.answerForSnapshot(right: true)
        }
        try await save("session-typed", SessionView(model: session)) {
            play(.fretNameIt)
            type("gb")
        }
        try await save("session-typed-wrong", SessionView(model: session)) {
            play(.fretNameIt)
            type("f#\r")
        }
        try await save("session-time-up", SessionView(model: session), settle: .milliseconds(1700)) {
            play(.notePlayIt)
            session.passTimeForSnapshot(stepTwoLength + 12)
            session.skip()
        }
        // + and = in the drill answered by typing.
        try await save("session-extended", SessionView(model: session), settle: .milliseconds(1700)) {
            play(.fretNameIt)
            session.passTimeForSnapshot(stepTwoLength + 12)
            type("+=")
        }
        try await save("session-scale-circle", SessionView(model: session)) {
            play(.scaleCircle)
            playNotes(5)
        }
        try await save("session-scale-circle-next-key", SessionView(model: session)) {
            play(.scaleCircle)
            playNotes()
        }

        try await save("session-scale-ready", SessionView(model: session)) { ready(.upAndDown) }
        try await save("session-scale-count-in", SessionView(model: session), settle: .milliseconds(1600)) { play(.upAndDown) }
        try await save("session-scale", SessionView(model: session)) {
            play(.upAndDown)
            playNotes(11)
        }
        try await save("session-scale-wrong", SessionView(model: session)) {
            play(.upAndDown)
            playNotes(11)
            session.answerForSnapshot(right: false)
        }
        try await save("session-scale-hint", SessionView(model: session)) {
            play(.upAndDown)
            playNotes(4)
            session.hint(isShown: true)
        }
        try await save("session-scale-over", SessionView(model: session), settle: .milliseconds(150)) {
            play(.upAndDown)
            playNotes()
        }
        try await save("session-scale-paused", SessionView(model: session)) {
            play(.upAndDown)
            session.pause()
        }
        // Past its minute, step 4 plays on to the end of the pass, then ends by itself.
        /// Plays step 4 a note each half second until the rail says `detail`, or the step is over.
        func playStepFour(until detail: String?) {
            for _ in 0..<600 where session.blockKind == .upAndDown && session.stage == .playing {
                if let detail, session.snapshot.steps.first(where: { $0.state == .current })?.detail == detail { return }
                session.passTimeForSnapshot(0.5)
                session.answerForSnapshot(right: true)
            }
        }
        try await save("session-scale-last-pass", SessionView(model: session)) {
            play(.upAndDown)
            playStepFour(until: "Last pass")
        } check: {
            precondition(session.blockKind == .upAndDown && session.stage == .playing)
        }
        try await save("session-scale-ended", SessionView(model: session), settle: .milliseconds(150)) {
            play(.upAndDown)
            playStepFour(until: nil)
        } check: {
            precondition(session.blockKind == .triadCircle && session.stage == .ready)
        }
        // M pauses; the session's keys then do nothing, and [ and ] neither. Closing goes on.
        try await save("session-scale-panel", SessionView(model: session), settle: .milliseconds(900)) {
            play(.upAndDown)
            playNotes(3)
            type("]m srp+[")
        } check: {
            precondition(session.isPanelOpen && session.stage == .paused && session.blockKind == .upAndDown)
            precondition(session.passSettings?.tempo == 64)
        }
        try await save("session-scale-panel-esc", SessionView(model: session), settle: .milliseconds(900)) {
            play(.upAndDown)
            playNotes(3)
            type("m\u{1b}")
        } check: {
            precondition(session.stage == .playing && !session.isPanelOpen && !session.asksToEnd)
        }
        try await save("session-scale-panel-ready", SessionView(model: session), size: CGSize(width: 920, height: 520),
                       settle: .milliseconds(900)) {
            ready(.upAndDown)
            type("m")
        } check: {
            precondition(session.isPanelOpen && session.stage == .paused)
        }
        try await save("session-scale-panel-ready-closed", SessionView(model: session), settle: .milliseconds(900)) {
            ready(.upAndDown)
            type("mm")
        } check: {
            precondition(session.stage == .ready)
        }
        try await save("session-scale-output-lost", SessionView(model: session)) {
            play(.upAndDown)
            session.soundOutput = silent
            session.soundChanged()
        }
        try await save("session-scale-no-output", SessionView(model: session), sound: silent, settle: .milliseconds(1600)) {
            play(.upAndDown)
        }

        try await save("session-triad-circle", SessionView(model: session)) {
            play(.triadCircle)
            for _ in 0..<7 { session.answerForSnapshot(right: true) }
        }
        try await save("session-triad-circle-wrong", SessionView(model: session), size: CGSize(width: 920, height: 520)) {
            play(.triadCircle)
            session.answerForSnapshot(right: true)
            session.answerForSnapshot(right: false)
        }

        try await save("session-chords-in-position", SessionView(model: session)) {
            play(.chordsInPosition)
            for _ in 0..<4 { session.answerForSnapshot(right: true) }
        }
        try await save("session-progression-ready", SessionView(model: session)) { ready(.stayInPosition) }
        try await save("session-progression-count-in", SessionView(model: session)) {
            play(.stayInPosition)
            session.playProgressionForSnapshot(chords: 0, untilBeat: 1.5)
        }
        try await save("session-progression-playing", SessionView(model: session)) {
            play(.stayInPosition)
            session.playProgressionForSnapshot(chords: 5, wrong: [3], partial: 2, untilBeat: 25.6)
        }
        try await save("session-free-time", SessionView(model: session)) {
            play(.freeTime)
            session.passTimeForSnapshot(9)
        }

        // Without sound: steps 6–8 left out, in the rail.
        let unheard = SessionViewModel()
        try await save("session-left-out", SessionView(model: unheard), sound: silent) { play(.triadCircle, on: unheard) }
        try await save("session-flash", SessionView(model: unheard), sound: silent, settle: .milliseconds(500)) {
            play(.notePlayIt, on: unheard)
            unheard.passTimeForSnapshot(stepTwoLength - 29)
            unheard.skip()
        }
        // The output failing: with the block that needs sound to come, and in it.
        for (name, kind) in [("coming", DrillKind.chordsInPosition), ("mid-block", .freeTime)] {
            try await save("session-sound-failed-\(name)", SessionView(model: session)) {
                play(kind)
                session.soundOutput = silent
                session.soundChanged()
            }
        }
        try await save("session-paused", SessionView(model: session)) {
            play(.notePlayIt)
            session.pause()
        }
        try await save("session-paused-notice", SessionView(model: session)) {
            play(.notePlayIt)
            session.pause(notice: "Scarlett 2i2 was disconnected.")
        }
        try await save("session-paused-no-input", SessionPlayingView(model: session)) {
            play(.notePlayIt)
            session.inputChanged(AudioInputState(permission: .granted, device: nil, devices: [], isRunning: false))
            session.pause(notice: "Scarlett 2i2 was disconnected.")
        }
        // By itself, since the window's sidebar isn't drawn.
        try await save("sidebar-session-paused", Sidebar(selection: .constant(.explorer), pausedScreens: [.session, .drill]),
                       size: CGSize(width: 200, height: 240))
        // Esc in the drill answered by typing, then keys in the whole window.
        try await save("session-ending", SessionView(model: session)) {
            play(.fretNameIt)
            type("g\u{1b}")
        }
        try await save("session-paused-by-keys", ContentView(), settle: .milliseconds(1600)) {
            focusSidebar()
            type("\r p")
        }
        try await save("session-resumed-by-keys", ContentView(), settle: .milliseconds(1600)) {
            focusSidebar()
            type("\r \u{1b}\u{1b}p")
        }
        try await save("session-ended-by-keys", ContentView(), settle: .milliseconds(1600)) {
            focusSidebar()
            type("\r s\u{1b}\r")
        }
        /// Plays the block that is playing to its end, each note `seconds` after the last: the circles and Chords in
        /// position until they end by themselves. In the Triad circle, a wrong note first before
        /// each note after the first `triadRightFor`, so that its last voicings drop a level.
        func playBlock(noteEvery seconds: Double, triadRightFor: Int = .max) {
            let block = session.snapshot.blockIndex
            func isPlaying() -> Bool { session.stage == .playing && session.snapshot.blockIndex == block }
            switch session.blockKind {
            case let kind? where kind.hasBacking:
                // Two times through clean, then one with a wrong chord.
                session.playProgressionForSnapshot(chords: 12, wrong: [9], untilBeat: 4 + 48 + 0.5)
            case let kind? where kind.goesRoundTheCircle || kind == .chordsInPosition:
                for note in 1...600 where isPlaying() {
                    session.passTimeForSnapshot(seconds)
                    if kind == .triadCircle, note > triadRightFor {
                        session.answerForSnapshot(right: false)
                    }
                    session.answerForSnapshot(right: true)
                }
            case .upAndDown?:
                playNotes()
            default:
                // Six prompts, the second after a wrong note.
                for index in 0..<6 {
                    session.passTimeForSnapshot(1.5)
                    if index == 1 { session.answerForSnapshot(right: false) }
                    session.answerForSnapshot(right: true)
                    session.passTimeForSnapshot(1)
                }
            }
            if isPlaying() { session.next() }
        }
        /// A whole routine session, from its first Ready card.
        func playSession(noteEvery seconds: Double, triadRightFor: Int = .max) {
            ready(.noteCircle)
            while session.isActive {
                session.passTimeForSnapshot(2)
                session.next()
                playBlock(noteEvery: seconds, triadRightFor: triadRightFor)
            }
        }
        // The second of the day, against the first's bests, with the fade levels it moved.
        try await save("session-summary", SessionView(model: session), settle: .milliseconds(600)) {
            playSession(noteEvery: 1)
            playSession(noteEvery: 0.8, triadRightFor: 140)
        } check: {
            precondition(session.summary?.endedEarly == false && session.summary?.circles.count == 3)
        }
        try await save("session-summary-ended-early", SessionView(model: session)) {
            ready(.noteCircle)
            session.passTimeForSnapshot(2)
            session.next()
            playBlock(noteEvery: 1)
            session.passTimeForSnapshot(2)
            session.next()
            for _ in 0..<3 { session.answerForSnapshot(right: true) }
            session.end()
        } check: {
            precondition(session.summary?.endedEarly == true)
        }
        try await save("session-summary-nothing-done", SessionView(model: session)) {
            play(.notePlayIt)
            session.end()
        }
    }

    private static var newestWindow: NSWindow? { NSApp.windows.last { $0.isVisible } }

    private static func focusSidebar() {
        func list(in view: NSView) -> NSView? { view is NSTableView ? view : view.subviews.lazy.compactMap(list).first }
        guard let window = newestWindow, let list = window.contentView.flatMap(list), window.makeFirstResponder(list) else {
            preconditionFailure("No sidebar to focus")
        }
    }

    /// Sends key presses to the window being saved.
    private static func type(_ keys: String) {
        guard let window = NSApp.windows.last(where: \.isVisible) else { return }
        for key in keys {
            let code: UInt16 = key == "\r" ? 36 : 0
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: window.windowNumber, context: nil, characters: String(key),
                                            charactersIgnoringModifiers: String(key), isARepeat: false, keyCode: code) {
                NSApp.postEvent(event, atStart: false)
            }
        }
    }

    private static func isWanted(_ name: String) -> Bool {
        onlyPrefixes.isEmpty || onlyPrefixes.contains { name.hasPrefix($0) }
    }

    private static func saveSheet() throws {
        guard wantsSheet else { return }
        for (index, page) in sheet.pages().enumerated() { try write(page, as: "sheet-\(index + 1)") }
    }

    private static func write(_ png: Data, as name: String) throws {
        let url = URL(fileURLWithPath: environment["GP_SNAPSHOT"] ?? ".").appendingPathComponent("\(name).png")
        try png.write(to: url)
        print(url.path)
    }

    /// Hosts `view` in an offscreen window, lets it lay out, applies `prepare`, runs `check` and writes `<name>.png`.
    /// Skipped if `--only` leaves it out, so a screen must not rely on an earlier one's `prepare`; if it has to, the
    /// earlier one names it in `neededBy`.
    private static func save(_ name: String, _ view: some View, size: CGSize = screenSize, log: AttemptLog = .inMemory(),
                             sound: AppSoundOutput = AppSoundOutput(isInert: true),
                             settle: Duration = .milliseconds(400), neededBy follower: String? = nil,
                             prepare: () -> Void = {}, check: () -> Void = {}) async throws {
        guard isWanted(name) || follower.map(isWanted) == true else { return }
        let metronome = Metronome(output: sound, defaults: emptyDefaults)
        let host = NSHostingController(rootView: view.frame(width: size.width, height: size.height).environment(audioInput)
            .environment(sound).environment(metronome).environment(BackingPlayer(output: sound, metronome: metronome))
            .environment(log).defaultAppStorage(emptyDefaults))
        host.sceneBridgingOptions = [.title, .toolbars]
        let window = NSWindow(contentViewController: host)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(400))
        prepare()
        try await Task.sleep(for: settle)
        check()

        // The window frame gives the title bar and toolbar. Its content can come out blank (the idle drill), so the
        // content's own layer is drawn over it.
        guard let frameView = window.contentView?.superview, let layer = host.view.layer,
              let bitmap = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else {
            throw SnapshotError.couldNotRender(name)
        }
        frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else {
            throw SnapshotError.couldNotRender(name)
        }
        host.view.effectiveAppearance.performAsCurrentDrawingAppearance {
            let content = CGRect(origin: .zero, size: size)
            context.setFillColor(NSColor.windowBackgroundColor.cgColor)
            context.fill(content)
            context.clip(to: content)
            context.translateBy(x: 0, y: size.height)     // the layer is flipped
            context.scaleBy(x: 1, y: -1)
            layer.render(in: context)
        }
        if let sheet = window.attachedSheet?.contentView?.superview,
           let picture = sheet.bitmapImageRepForCachingDisplay(in: sheet.bounds) {
            sheet.cacheDisplay(in: sheet.bounds, to: picture)
            guard let image = picture.cgImage else { throw SnapshotError.couldNotRender(name) }
            context.translateBy(x: 0, y: size.height)     // not flipped
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: (size.width - sheet.bounds.width) / 2,
                                                      y: (size.height - sheet.bounds.height) / 2,
                                                      width: sheet.bounds.width, height: sheet.bounds.height))
        }
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapshotError.couldNotRender(name)
        }
        try write(png, as: name)
        if wantsSheet { sheet.add(name, bitmap) }
        savedCount += 1
        window.close()
        window.contentViewController = nil
        try await Task.sleep(for: .milliseconds(50))
    }

    private enum SnapshotError: Error {
        case couldNotRender(String)
        case noScreenMatches([String])
    }
}
#endif
