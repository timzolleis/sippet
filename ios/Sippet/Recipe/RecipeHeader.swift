import SippetCore
import SwiftUI

/// The page's head: the title, quiet facts (total time, vessel, source), and the yield stepper and units menu
/// (cooking 6, 8). In the narrow left column of a wide page the title steps down a size, so long German words don't break.
struct RecipeHeader: View {
    let recipe: DeviceRecipe
    let yieldText: String
    let wide: Bool
    @Binding var yield: Double
    @Binding var units: MeasurementSystem

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(recipe.title)
                .font(.rounded(wide ? .title : .largeTitle, weight: .bold))
                .lineSpacing(-2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            facts
            Flow(spacing: 10, lineSpacing: 10) {
                yieldStepper
                unitsMenu
            }
            .padding(.top, 2)
        }
    }

    /// Total time, the vessel, the source: each a symbol on a disc and its value.
    @ViewBuilder private var facts: some View {
        let minutes = recipe.totalMinutes.map(Format.minutes)
        let vessel = recipe.vesselName
        if minutes != nil || vessel != nil || recipe.source != nil {
            Flow(spacing: 18, lineSpacing: 10) {
                if let minutes {
                    Label(minutes, systemImage: "clock")
                }
                if let vessel {
                    Label(vessel, systemImage: "circle.circle")
                }
                if let source = recipe.source {
                    Link(destination: source) {
                        Label(source.host()?.replacingOccurrences(of: "www.", with: "") ?? String(localized: "Source"),
                              systemImage: "safari")
                    }
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .labelStyle(BadgeLabelStyle())
        }
    }

    private func step(_ by: Double) { yield = min(999, max(1, yield + by)) }

    private var yieldStepper: some View {
        HStack(spacing: 0) {
            Button("Fewer", systemImage: "minus") { step(-1) }
                .disabled(yield <= 1)
            Text(yieldText)
                .monospacedDigit()
            Button("More", systemImage: "plus") { step(1) }
        }
        .font(.subheadline.weight(.semibold))
        .labelStyle(.iconOnly)
        .buttonStyle(StepperButtonStyle())
        .softCapsule()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(yieldText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    private var unitsMenu: some View {
        Menu {
            Picker("Units", selection: $units) {
                ForEach(MeasurementSystem.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "scalemass").foregroundStyle(.tint)
                Text(units.title)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .softCapsule()
        }
        .tint(.primary)
    }
}

private extension View {
    /// The header's two controls: a soft filled capsule.
    func softCapsule() -> some View {
        frame(minHeight: 44)
            .background(.fill.tertiary, in: .capsule)
            .contentShape(.capsule)
    }
}

private struct StepperButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
            .frame(minWidth: 44, minHeight: 44)
            .padding(.horizontal, 4)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.4 : 1)
    }
}

/// The header's facts: the symbol on a small accent disc, then the value.
private struct BadgeLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 26

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: size, height: size)
                .background(.tint.opacity(0.13), in: .circle)
            configuration.title
        }
    }
}
