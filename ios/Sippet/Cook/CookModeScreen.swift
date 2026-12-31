import SippetCore
import SwiftUI

/// One step per page, read at arm's length (cooking 4, 5). The reading is the page's: scaled, in its units.
struct CookModeScreen: View {
    let reading: RecipeReading
    @Binding var checked: Set<String>
    @State private var index: Int
    @State private var showAll = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cookTimers) private var cookTimers

    init(reading: RecipeReading, checked: Binding<Set<String>> = .constant([]), startAt: Int = 0) {
        self.reading = reading
        _checked = checked
        _index = State(initialValue: min(max(startAt, 0), max(reading.steps.count - 1, 0)))
    }

    private var steps: [Step] { reading.steps }

    var body: some View {
        let timers = cookTimers.running(in: reading.recipe.id)
        VStack(spacing: 0) {
            topBar
            reminders
            TabView(selection: $index) {
                ForEach(Array(steps.enumerated()), id: \.element.key) { i, step in
                    CookPage(reading: reading, index: i, turn: turn) {
                        StepTimer(step: step, end: timers[step.key], start: { start(step) }, cancel: { cancel(step) })
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            bottomBar(timers: timers)
        }
        .fontDesign(.rounded)
        .background(Color(.systemBackground))
        .sheet(isPresented: $showAll) {
            IngredientSheet(
                title: "All ingredients", sections: IngredientSectionData.of(reading.recipe, units: reading.units, byStep: false), checked: $checked)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            #if DEBUG
            // -SippetTimer: the opened step's timer has been running for 12 min 34 s (screenshots).
            if LaunchArguments.has("-SippetTimer") { cookTimers.start(steps[index], of: reading.recipe, elapsed: 754) }
            #endif
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: chrome

    /// "You are here": the steps as a thin strip in the recipe's lanes (a tap jumps), and close. Nothing else at the top.
    private var topBar: some View {
        HStack(spacing: 12) {
            CookFlowStrip(reading: reading, index: $index)
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 60, height: 60)
                .contentShape(.rect)
        }
        .padding(.leading, 24)
        .padding(.trailing, 6)
    }

    /// A step a later step waits for, from the step after it until the step that waits (cooking 5): a soft accent banner.
    private var reminders: some View {
        let reminded = reading.rail.reminders(at: index).map { steps[$0] }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(reminded, id: \.key) { step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "bell.badge.fill").foregroundStyle(.tint)
                    Text(step.text).foregroundStyle(.primary.opacity(0.8))
                }
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.tint.opacity(0.1), in: .rect(cornerRadius: 14))
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, reminded.isEmpty ? 0 : 8)
        .animation(.easeOut(duration: 0.2), value: index)
        .accessibilityElement(children: .combine)
    }

    private func bottomBar(timers: [String: Date]) -> some View {
        // Timers of the other pages; the current page shows its own.
        let others = steps.indices.compactMap { i in
            i == index ? nil : timers[steps[i].key].map { RunningTimerBar.Entry(index: i, label: steps[i].label, end: $0) }
        }
        return VStack(spacing: 0) {
            if !others.isEmpty {
                RunningTimerBar(entries: others) { i in withAnimation { index = i } }
            }
            HStack {
                Button {
                    showAll = true
                } label: {
                    Label("All ingredients", systemImage: "checklist")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 8)
                        .frame(minHeight: 46) // + the glass padding: a 60 pt target
                        .contentShape(.capsule)
                }
                .buttonStyle(.glass)
                .padding(.leading, 24)
                Spacer()
                if index == steps.count - 1 {
                    Button { dismiss() } label: {
                        Text("Done")
                            .font(.title3.weight(.semibold))
                            .padding(.horizontal, 28)
                            .frame(minHeight: 60)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.glassProminent)
                    .padding(.trailing, 16)
                    .transition(.opacity)
                }
            }
            .padding(.bottom, 4)
            .animation(.easeOut(duration: 0.2), value: index)
        }
    }

    /// The right or left third turns the page.
    private func turn(_ forward: Bool) {
        if forward, index < steps.count - 1 {
            withAnimation { index += 1 }
        } else if !forward, index > 0 {
            withAnimation { index -= 1 }
        }
    }

    // MARK: timers (cooking 5)

    private func start(_ step: Step) {
        withAnimation { cookTimers.start(step, of: reading.recipe) }
    }

    private func cancel(_ step: Step) {
        withAnimation { cookTimers.cancel(step, of: reading.recipe) }
    }
}
