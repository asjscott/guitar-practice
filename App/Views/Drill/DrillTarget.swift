import PracticeCore
import SwiftUI
import TheoryCore

// The neck and target card for a drill's display, shared by the Drill and session screens. They take plain values
// and know nothing of which drill is running.

extension FretboardDiagram {
    /// The neck for a drill: no labels except on the display's markers, its strings highlighted. No display (idle,
    /// paused) draws the bare neck.
    init(drill display: DrillDisplay?, on fretboard: Fretboard, fretWindow: ClosedRange<Int>? = nil) {
        self.init(stringNames: fretboard.stringNames(in: nil).map(\.description))
        self.fretWindow = fretWindow
        capo = fretboard.capo
        labelMode = .shown
        let shown = display?.markers ?? []
        // The backdrop first, so the markers are drawn over it, and only where they leave room.
        let covered = Set(shown.map(\.location))
        markers = ((display?.backdrop ?? []).filter { !covered.contains($0.location) } + shown).map {
            Marker(location: $0.location, label: $0.label, role: $0.isAnswer ? .root : .tone, isFaint: $0.isFaint,
                   opacity: $0.opacity, isLastPlayed: $0.isLastPlayed)
        }
        highlightedStrings = display?.highlightedStrings ?? []
    }
}

/// The neck in its rounded card.
struct DrillNeck: View {
    let display: DrillDisplay?
    let fretboard: Fretboard
    var height: CGFloat = 210

    var body: some View {
        FretboardView(diagram: FretboardDiagram(drill: display, on: fretboard))
            .frame(height: height)
            .padding(16)
            .sessionCard()
    }
}

/// How much of a prompt's time is left.
struct DrillCountdown: Equatable {
    /// Seconds.
    var remaining: Double
    /// The fraction of the time limit used, 0–1.
    var fraction: Double

    /// Nil unless the drill's prompt is waiting for an answer.
    init?(drill: any Drill, at now: Duration) {
        guard let remaining = drill.timeRemaining(at: now) else { return nil }
        self.remaining = remaining / .seconds(1)
        fraction = 1 - remaining / drill.timeLimit
    }
}

/// The target card with its countdown ring, and the feedback line under them.
struct DrillTarget: View {
    let display: DrillDisplay
    let countdown: DrillCountdown?
    /// The note name typed so far (`NoteNameEntry.text`).
    var typed = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 24) {
                DrillTargetCard(tint: display.result.tint) {
                    Text(display.acceptsTypedName && !typed.isEmpty ? typed : display.headline).font(.system(size: 76, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(display.subline).font(.title2).foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                    DrillCountdownRing(countdown: countdown).frame(width: 64, height: 64)
                    if let speed = display.speedText { Text(speed).font(.callout).foregroundStyle(.secondary) }
                }
            }
            Label(display.feedback, systemImage: display.symbol)
                .foregroundStyle(display.result.color)
                .font(.title2.weight(.medium))
            if !display.chips.isEmpty { DrillChips(chips: display.chips) }
        }
    }
}

/// A chip per part of the prompt: string number over fret in a sweep.
private struct DrillChips: View {
    let chips: [DrillDisplay.Chip]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                VStack(spacing: 0) {
                    Text(chip.title).font(.caption.weight(.semibold))
                    Text(chip.text).font(.caption2)
                }
                .frame(width: 52, height: 34)
                .background(RoundedRectangle(cornerRadius: 6).fill(chip.state.fill))
                .accessibilityElement()
                .accessibilityLabel("\(chip.spokenTitle): \(chip.state.spoken(chip.text))")
            }
        }
    }
}

/// The card alone, tinted by result.
struct DrillTargetCard<Content: View>: View {
    var tint = Color(nsColor: .controlBackgroundColor)
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 4) { content }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .frame(width: 320, height: 150)
            .background(RoundedRectangle(cornerRadius: 18).fill(tint))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(nsColor: .separatorColor)))
            .accessibilityElement(children: .combine)
    }
}

/// The time limit: a ring that empties as time runs out (orange in the last 30%), with the seconds left.
struct DrillCountdownRing: View {
    let countdown: DrillCountdown?

    var body: some View {
        let fraction = countdown?.fraction ?? 0
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 6)
            Circle()
                .trim(from: 0, to: 1 - fraction)
                .stroke(fraction > 0.7 ? Color.orange : Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(countdown.map { String(format: "%.1f", $0.remaining) } ?? "")
                .font(.callout.monospacedDigit())
        }
        .accessibilityElement()
        .accessibilityLabel("Time left")
        .accessibilityValue(countdown.map { Text("\(Int($0.remaining.rounded(.up))) seconds") } ?? Text("Not running"))
    }
}

/// The ring as time goes: apart, so that only it is redrawn on every tick.
struct LiveCountdownRing: View {
    let countdown: () -> DrillCountdown?

    var body: some View { DrillCountdownRing(countdown: countdown()) }
}

/// The line over the neck of a scale or triad drill (P4): what to play, the feedback, then what the drill adds. With no
/// display (idle or paused), only that.
struct DrillHeader<Trailing: View>: View {
    let display: DrillDisplay?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 20) {
            if let display {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(display.headline).font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(display.subline).font(.title2).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
            Spacer(minLength: 0)
            if let display {
                Label([display.feedback, display.pass?.evennessText].compactMap { $0 }.joined(separator: " · "), systemImage: display.symbol)
                    .foregroundStyle(display.result.color)
                    .font(.title2.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            trailing
        }
        .frame(height: 56)
        .padding(.horizontal, 28)
    }
}

extension DrillDisplay.Chip.State {
    var fill: Color {
        switch self {
        case .waiting: .secondary.opacity(0.08)
        case .current: .accentColor.opacity(0.25)
        case .found: .green.opacity(0.2)
        case .timedOut: .orange.opacity(0.2)
        case .skipped: .gray.opacity(0.2)
        }
    }

    func spoken(_ text: String) -> String {
        switch self {
        case .waiting: "not found yet"
        case .current: "next"
        case .found: "found, \(text)"
        case .timedOut: "revealed, \(text)"
        case .skipped: "skipped"
        }
    }
}

extension DrillDisplay {
    var symbol: String { result == .waiting && acceptsTypedName ? "keyboard" : result.symbol }
}

extension DrillDisplay.Result {
    var tint: Color {
        switch self {
        case .waiting: Color(nsColor: .controlBackgroundColor)
        case .wrong: .red.opacity(0.12)
        case .right: .green.opacity(0.15)
        case .timedOut: .orange.opacity(0.15)
        }
    }

    var color: Color {
        switch self {
        case .waiting: .secondary
        case .wrong: .red
        case .right: .green
        case .timedOut: .orange
        }
    }

    var symbol: String {
        switch self {
        case .waiting: "waveform"
        case .wrong: "xmark.circle.fill"
        case .right: "checkmark.circle.fill"
        case .timedOut: "clock.badge.exclamationmark"
        }
    }
}
