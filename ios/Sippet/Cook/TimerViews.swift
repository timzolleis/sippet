import SippetCore
import SwiftUI

// Cook mode's timers (cooking 5). The countdown text counts by itself (`Text(timerInterval:)`); views re-render only
// where something else moves: the current timer's fill once a second, the bar of other timers when one ends.

/// A step's timer on its page: a large pill to start it, then the countdown in place.
struct StepTimer: View {
    let step: Step
    let end: Date?
    let start: () -> Void
    let cancel: () -> Void

    var body: some View {
        if let duration = step.duration {
            if let end {
                RunningTimer(end: end, total: duration.minutes * 60, cancel: cancel)
            } else {
                Button(action: start) {
                    Label(Format.duration(duration), systemImage: "timer")
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .contentShape(.capsule)
                }
                .buttonStyle(.glassProminent)
                .accessibilityLabel(Text("Start timer"))
                .accessibilityValue(Format.duration(duration))
            }
        }
    }
}

/// The current page's timer, counting down in place; the fill behind it is the time gone.
private struct RunningTimer: View {
    let end: Date
    let total: Double
    let cancel: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = end.timeIntervalSince(context.date)
            HStack(spacing: 0) {
                TimeLeft(end: end, now: context.date)
                    .font(.rounded(.largeTitle, weight: .semibold))
                    .padding(.leading, 24)
                Spacer(minLength: 8)
                Button("Cancel timer", systemImage: "xmark", action: cancel)
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 64, height: 64)
                    .contentShape(.rect)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                GeometryReader { geo in
                    let gone = total > 0 ? min(max(1 - left / total, 0), 1) : 1
                    ZStack(alignment: .leading) {
                        Rectangle().fill(.tint.opacity(0.1))
                        Rectangle().fill(.tint.opacity(0.18)).frame(width: geo.size.width * gone)
                    }
                }
                .clipShape(.capsule)
            }
        }
    }
}

/// Running timers of the other pages, at the bottom across pages; a tap jumps to the step.
struct RunningTimerBar: View {
    struct Entry: Identifiable {
        let index: Int
        let label: String
        let end: Date
        var id: Int { index }
    }

    let entries: [Entry]
    let jump: (Int) -> Void

    var body: some View {
        // Re-rendered only when a timer ends, to say "Time is up"; the countdowns count by themselves.
        TimelineView(.explicit(entries.map(\.end).sorted())) { context in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(entries) { entry in
                        Button { jump(entry.index) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: entry.end > context.date ? "timer" : "bell.fill").foregroundStyle(.tint)
                                Text(entry.label).lineLimit(1).foregroundStyle(.secondary)
                                TimeLeft(end: entry.end, now: context.date, icon: false)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                            }
                            .font(.body)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 52)
                            .background(Color(.secondarySystemFill), in: .capsule)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// "12:34" counting down by itself, or "Time is up".
private struct TimeLeft: View {
    let end: Date
    let now: Date
    var icon = true

    var body: some View {
        Group {
            if end > now {
                if icon {
                    Label { countdown } icon: { Image(systemName: "timer").foregroundStyle(.tint) }
                } else {
                    countdown
                }
            } else if icon {
                Label { Text("Time is up") } icon: { Image(systemName: "bell.fill") }
                    .foregroundStyle(.tint)
            } else {
                Text("Time is up")
            }
        }
        .monospacedDigit()
    }

    private var countdown: Text { Text(timerInterval: now...end, countsDown: true) }
}
