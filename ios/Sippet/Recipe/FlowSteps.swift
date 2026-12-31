import SippetCore
import SwiftUI

// MARK: steps

/// Zubereitung: numbered nodes on a rail, the sentence beside each, what goes in quietly under it.
/// With a flow, parallel parts run in their own lanes and meet at the step that takes both; at accessibility sizes (or
/// more than three lanes) the lanes collapse to one rail, and a step that brings parts together says so ("joins Teig").
struct FlowSteps: View {
    let reading: RecipeReading
    let cook: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var scaledBadge: CGFloat = 28

    private enum Item: Identifiable {
        case section(String, before: Int)
        case step(Int)
        var id: String {
            switch self {
            case .section(_, let before): "section-\(before)"
            case .step(let i): "step-\(i)"
            }
        }
    }

    private var recipe: DeviceRecipe { reading.recipe }

    var body: some View {
        let rail = reading.rail
        let collapsed = !recipe.hasFlow || typeSize.isAccessibilitySize || rail.lanes > 3
        let geometry = RailGeometry(badge: min(scaledBadge, 44), lanes: collapsed ? 1 : rail.lanes)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                switch item {
                case .section(let name, let before):
                    sectionRow(name, before: before, rail: rail, collapsed: collapsed, geometry: geometry)
                case .step(let i):
                    FlowStepRow(
                        index: i, reading: reading, collapsed: collapsed, geometry: geometry, cook: { cook(i) })
                }
            }
        }
    }

    /// A section label ("FÜLLUNG") where the steps enter a section; none when they leave one.
    private var items: [Item] {
        var items: [Item] = []
        var current: String?
        for (i, step) in recipe.steps.enumerated() {
            if step.section != current, let name = recipe.sectionName(step.section) {
                items.append(.section(name, before: i))
            }
            current = step.section
            items.append(.step(i))
        }
        return items
    }

    private func sectionRow(_ name: String, before i: Int, rail: FlowRail, collapsed: Bool, geometry: RailGeometry) -> some View {
        let lines: [RailLine] = collapsed
            ? (i > 0 ? [RailLine(lane: 0, dotted: !recipe.hasFlow ? false : !rail.takesFrom[i].contains(i - 1))] : [])
            : rail.below(i - 1).map { RailLine(lane: $0, dotted: false) }
        return Eyebrow(verbatim: name)
            .padding(.leading, geometry.width + geometry.gap)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) { PassingLines(lines: lines, geometry: geometry) }
            .accessibilityAddTraits(.isHeader)
    }
}

/// Lane positions: lane 0 under the first node, the others a little more than a node's radius apart, so a line passes
/// beside a node without touching it.
struct RailGeometry {
    let badge: CGFloat
    let lanes: Int
    var spacing: CGFloat { badge * 0.85 }
    var width: CGFloat { badge + CGFloat(lanes - 1) * spacing }
    var gap: CGFloat { 14 }
    /// The node's centre, from the row's top; the rows above end here.
    var nodeTop: CGFloat { 16 }
    func x(_ lane: Int) -> CGFloat { badge / 2 + CGFloat(lane) * spacing }
}

struct RailLine: Hashable {
    let lane: Int
    let dotted: Bool
}

private let railWidth: CGFloat = 2

/// Straight lines through a row with no node: section labels.
private struct PassingLines: View {
    let lines: [RailLine]
    let geometry: RailGeometry

    var body: some View {
        GeometryReader { geo in
            ForEach(lines, id: \.self) { line in
                Path { p in
                    p.move(to: CGPoint(x: geometry.x(line.lane), y: 0))
                    p.addLine(to: CGPoint(x: geometry.x(line.lane), y: geo.size.height))
                }
                .stroke(.tint.opacity(line.dotted ? 0.4 : 0.3), style: RailStyle.stroke(dotted: line.dotted))
            }
        }
        .frame(width: geometry.width)
        .accessibilityHidden(true)
    }
}

enum RailStyle {
    static func stroke(dotted: Bool) -> StrokeStyle {
        dotted
            ? StrokeStyle(lineWidth: railWidth, lineCap: .round, dash: [0.1, 6])
            : StrokeStyle(lineWidth: railWidth, lineCap: .round)
    }
}

/// One step: its node on the rail, the lines through its row, the sentence and what goes in.
private struct FlowStepRow: View {
    let index: Int
    let reading: RecipeReading
    let collapsed: Bool
    let geometry: RailGeometry
    let cook: () -> Void

    private var recipe: DeviceRecipe { reading.recipe }
    private var rail: FlowRail { reading.rail }
    private var plain: Bool { !recipe.hasFlow }
    private var step: Step { recipe.steps[index] }
    private var isLast: Bool { index == recipe.steps.count - 1 }
    private var lane: Int { collapsed ? 0 : rail.rows[index].lane }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if collapsed, let joins = joinsText {
                Label(joins, systemImage: "arrow.triangle.merge")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            Text(step.text)
                .font(.body)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
            if let inputs = inputsLine {
                inputs
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(waitLines, id: \.text) { line in
                Label(line.text, systemImage: line.icon)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let facts = reading.facts(step)
            if !facts.isEmpty {
                FactRow(facts: facts).font(.subheadline)
            }
        }
        // The first line of text sits level with the node.
        .padding(.top, geometry.nodeTop - geometry.badge / 2 + max(0, (geometry.badge - 22) / 2))
        .padding(.bottom, isLast ? 0 : 26)
        .padding(.leading, geometry.width + geometry.gap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) { lines }
        .overlay(alignment: .topLeading) {
            node.offset(x: geometry.x(lane) - geometry.badge / 2, y: geometry.nodeTop - geometry.badge / 2)
        }
        .contentShape(.rect)
        .contextMenu {
            Button("Cook from here", systemImage: "play.fill", action: cook)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAction(named: Text("Cook from here"), cook)
    }

    // MARK: rail

    /// A filled disc; a step something waits for (recipe rule 17) is a ring: do it ahead.
    private var node: some View {
        let waited = !rail.waitedBy[index].isEmpty
        // Sized from the node, which stops growing at accessibility sizes, so "10" always fits.
        return Text(index + 1, format: .number)
            .font(.system(size: geometry.badge * 0.5, weight: .bold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.7)
            .foregroundStyle(waited ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.systemBackground)))
            .frame(width: geometry.badge, height: geometry.badge)
            .background {
                if waited {
                    Circle().fill(Color(.systemBackground))
                    Circle().strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [3, 2.5]))
                } else {
                    Circle().fill(.tint)
                }
            }
            .accessibilityHidden(true)
    }

    private var lines: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let node = CGPoint(x: geometry.x(lane), y: geometry.nodeTop)
            let segments = segments(height: h, node: node)
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                segment.path.stroke(.tint.opacity(segment.dotted ? 0.4 : 0.3), style: RailStyle.stroke(dotted: segment.dotted))
            }
        }
        .frame(width: geometry.width)
        .accessibilityHidden(true)
    }

    private struct Segment {
        let path: Path
        let dotted: Bool
    }

    private func segments(height h: CGFloat, node: CGPoint) -> [Segment] {
        func straight(_ x: CGFloat, _ from: CGFloat, _ to: CGFloat) -> Path {
            Path { p in
                p.move(to: CGPoint(x: x, y: from))
                p.addLine(to: CGPoint(x: x, y: to))
            }
        }
        if collapsed {
            // One rail: solid where a step takes from the one before, dotted where it starts something new.
            var out: [Segment] = []
            if index > 0 {
                out.append(Segment(path: straight(node.x, 0, node.y), dotted: !plain && !rail.takesFrom[index].contains(index - 1)))
            }
            if !isLast {
                out.append(Segment(path: straight(node.x, node.y, h), dotted: !plain && !rail.takesFrom[index + 1].contains(index)))
            }
            return out
        }
        let row = rail.rows[index]
        var out: [Segment] = []
        for lane in row.passing { out.append(Segment(path: straight(geometry.x(lane), 0, h), dotted: false)) }
        if row.fromAbove { out.append(Segment(path: straight(node.x, 0, node.y), dotted: false)) }
        if row.toBelow { out.append(Segment(path: straight(node.x, node.y, h), dotted: false)) }
        for lane in row.into {
            let x = geometry.x(lane)
            out.append(Segment(path: Path { p in
                p.move(to: CGPoint(x: x, y: 0))
                p.addCurve(
                    to: node,
                    control1: CGPoint(x: x, y: node.y * 0.75),
                    control2: CGPoint(x: node.x + (x - node.x) * 0.35, y: node.y))
            }, dotted: false))
        }
        return out
    }

    // MARK: text

    /// "500 g Boden · 200 g vegane Butter": what comes in from earlier steps, then the ingredients it adds.
    private var inputsLine: Text? {
        func part(_ amount: Amount?, _ name: String) -> Text {
            amount.map { Text("\(Text(nbsp(reading.amount($0))).fontWeight(.semibold))\u{00A0}\(nbsp(name))") } ?? Text(nbsp(name))
        }
        let (used, taken) = reading.inputs(step)
        let parts = taken.map { part($0.amount, $0.name) } + used.map { part($0.amount, $0.item) }
        guard var line = parts.first else { return nil }
        for part in parts.dropFirst() { line = Text("\(line)\u{00A0}\u{00A0}·  \(part)") }
        return line
    }

    /// recipe rule 17, both ends: "Step 9 waits for this", "Waits for step 5".
    private var waitLines: [(text: String, icon: String)] {
        var lines: [(String, String)] = []
        if !rail.waitedBy[index].isEmpty {
            let numbers = rail.waitedBy[index].map { String($0 + 1) }.formatted(.list(type: .and))
            lines.append((rail.waitedBy[index].count == 1
                ? String(localized: "Step \(numbers) waits for this")
                : String(localized: "Steps \(numbers) wait for this"), "bell"))
        }
        if !rail.waitsFor[index].isEmpty {
            let numbers = rail.waitsFor[index].map { String($0 + 1) }.formatted(.list(type: .and))
            lines.append((String(localized: "Waits for step \(numbers)"), "hourglass"))
        }
        return lines
    }

    /// The collapsed rail can't show lanes meeting: "Joins Teig from steps 3 and 4".
    private var joinsText: String? {
        let others = rail.joins(index)
        guard !others.isEmpty else { return nil }
        var names: [String] = []
        for s in others {
            let name = rail.partName(s, in: recipe) ?? String(localized: "step \(s + 1)")
            if !names.contains(name) { names.append(name) }
        }
        let parts = names.formatted(.list(type: .and))
        let steps = others.map { String($0 + 1) }.formatted(.list(type: .and))
        return others.count == 1
            ? String(localized: "Joins \(parts) from step \(steps)")
            : String(localized: "Joins \(parts) from steps \(steps)")
    }

    private var spoken: String {
        var parts = [String(localized: "Step \(index + 1)"), step.text]
        if collapsed, let joins = joinsText { parts.insert(joins, at: 1) }
        let (used, taken) = reading.inputs(step)
        let inputs = taken.map { Format.taken($0, system: reading.units) } + used.map { Format.ingredientLine($0, system: reading.units) }
        if !inputs.isEmpty { parts.append(inputs.joined(separator: ", ")) }
        parts += waitLines.map(\.text)
        parts += reading.facts(step).map(\.text)
        return parts.joined(separator: ". ")
    }
}
