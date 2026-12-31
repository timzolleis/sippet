import SippetCore
import SwiftUI

/// Duration, temperature, equipment: an SF Symbol and quiet text.
struct Fact: Identifiable, Hashable {
    let text: String
    let icon: String
    var id: String { icon + text }

    /// A step's facts (cooking 4); cook mode leaves the duration to its timer.
    static func of(_ step: Step, in recipe: DeviceRecipe, units: MeasurementSystem, duration: Bool = true) -> [Fact] {
        var facts: [Fact] = []
        if duration, let d = step.duration { facts.append(Fact(text: Format.duration(d), icon: "clock")) }
        if let t = step.temperature { facts.append(Fact(text: Format.temperature(t, system: units), icon: "thermometer.medium")) }
        for key in step.equipment ?? [] {
            let name = recipe.equipmentName(key)
            facts.append(Fact(text: name, icon: equipmentIcon(name)))
        }
        return facts
    }

    /// The oven gets its own symbol; any other tool is a pan.
    private static func equipmentIcon(_ name: String) -> String {
        let lower = name.lowercased()
        return lower.contains("ofen") || lower.contains("oven") ? "oven" : "frying.pan"
    }
}

/// Small chips that wrap: the symbol in the accent, quiet text, a soft fill.
struct FactRow: View {
    let facts: [Fact]
    var spacing: CGFloat = 8

    var body: some View {
        Flow(spacing: spacing, lineSpacing: spacing) {
            ForEach(facts) { FactChip(fact: $0) }
        }
    }
}

struct FactChip: View {
    let fact: Fact

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: fact.icon).imageScale(.small).foregroundStyle(.tint)
            Text(fact.text).foregroundStyle(.secondary)
        }
        .fontWeight(.medium)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        // A capsule on one line; at accessibility sizes a chip may wrap, and stays a soft rectangle.
        .background(.fill.tertiary, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
