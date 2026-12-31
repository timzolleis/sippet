import SippetCore
import SwiftUI

/// One page: "Schritt 6 von 10", what goes in with amounts, then the step in large type, then its facts; the step's
/// timer at the bottom.
struct CookPage<Timer: View>: View {
    let reading: RecipeReading
    let index: Int
    let turn: (Bool) -> Void
    @ViewBuilder let timer: () -> Timer
    @Environment(\.dynamicTypeSize) private var typeSize

    private var step: Step { reading.steps[index] }

    var body: some View {
        let (used, taken) = reading.inputs(step)
        let hasInputs = !used.isEmpty || !taken.isEmpty
        VStack(spacing: 0) {
            GeometryReader { geo in
                // Landscape: what goes in on the left, the step on the right, so the step stays on screen.
                let side = geo.size.width > geo.size.height && geo.size.width >= 560 && hasInputs
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        stepBadge
                        if side {
                            HStack(alignment: .top, spacing: 32) {
                                // As wide as the ingredients need, at most half; then they wrap.
                                ViewThatFits(in: .horizontal) {
                                    inputs(used, taken).fixedSize(horizontal: true, vertical: false)
                                    inputs(used, taken)
                                }
                                .frame(maxWidth: geo.size.width * 0.5, alignment: .leading)
                                stepBody
                            }
                        } else {
                            if hasInputs { inputs(used, taken) }
                            stepBody
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: side ? 1000 : 680, alignment: .topLeading)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { tap in
                        if tap.location.x > geo.size.width * 2 / 3 { turn(true) }
                        else if tap.location.x < geo.size.width / 3 { turn(false) }
                    })
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if step.duration != nil {
                timer()
                    .padding(.horizontal, 24)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 680)
            }
        }
    }

    private var stepBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(step.text)
                .font(textFont)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            // The timer below shows the duration.
            let facts = reading.facts(step, duration: false)
            if !facts.isEmpty {
                FactRow(facts: facts, spacing: 10).font(.title3)
            }
            if let made = madeLine {
                Label(made, systemImage: "arrow.turn.down.right")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Step 6 of 10" in an accent capsule, the section after it.
    private var stepBadge: some View {
        Flow(spacing: 10, lineSpacing: 8) {
            Text("Step \(index + 1) of \(reading.steps.count)")
                .foregroundStyle(.tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.tint.opacity(0.12), in: .capsule)
            if let section = reading.recipe.sectionName(step.section) {
                Text(verbatim: section)
                    .textCase(.uppercase)
                    .tracking(0.9)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    /// A sentence reads at title size; a bare label ("backen") is short enough to go larger.
    private var textFont: Font {
        step.text.count > 48
            ? .rounded(.title, weight: .medium)
            : .rounded(.largeTitle, weight: .semibold)
    }

    /// The ingredients this step uses, then what it takes from earlier steps. Plain steps (no flow) list nothing.
    @ViewBuilder private func inputs(_ used: [Ingredient], _ taken: [TakenPart]) -> some View {
        let rows = used.map { ($0.key, $0.amount.map(reading.amount), ingredientText($0)) }
            + taken.map { ($0.name, $0.amount.map(reading.amount), Text($0.name)) }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rows, id: \.0) { _, amount, text in
                    VStack(alignment: .leading, spacing: 0) {
                        if let amount { StackedAmount(amount: amount) }
                        text
                    }
                }
            }
            .font(.title3)
        } else {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 8) {
                ForEach(rows, id: \.0) { _, amount, text in
                    GridRow {
                        Group {
                            if let amount { StackedAmount(amount: amount).monospacedDigit() } else { Color.clear.frame(width: 0, height: 0) }
                        }
                        .fixedSize()
                        text.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.title3)
        }
    }

    /// "Ergibt 750 g Teig: 500 g Boden, 250 g Zupfteig".
    private var madeLine: String? {
        guard let result = step.result, let name = result.name else { return nil }
        let made = result.amount.map { "\(reading.amount($0)) \(name)" } ?? name
        let split = (result.split ?? []).map { p in p.amount.map { "\(reading.amount($0)) \(p.name)" } ?? p.name }
        let line = split.isEmpty ? made : "\(made): \(split.joined(separator: ", "))"
        return String(localized: "Makes \(line)")
    }
}
