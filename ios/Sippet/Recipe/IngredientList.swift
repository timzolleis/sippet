import SippetCore
import SwiftUI

/// One checkable line of an ingredient list: the amount for its column, the rest as text.
struct IngredientRowData: Identifiable {
    let id: String
    let amount: String?
    let text: Text
}

/// Rows a list shows together; with a step, the bracket "┤ 2 mischen" beside them.
struct IngredientRunData: Identifiable {
    let step: (number: Int, label: String)?
    let rows: [IngredientRowData]
    var id: String { rows.first?.id ?? "" }
}

/// A titled part of an ingredient list (a recipe section); untitled for loose ingredients.
struct IngredientSectionData: Identifiable {
    let title: String?
    let runs: [IngredientRunData]
    var id: String { title ?? "" }

    /// The recipe's ingredients by section (cooking 3); `byStep`: in runs by the step that uses them.
    static func of(_ recipe: DeviceRecipe, units: MeasurementSystem, byStep: Bool) -> [IngredientSectionData] {
        ingredientGroups(recipe, byStep: byStep).map { group in
            IngredientSectionData(title: group.section?.name, runs: group.runs.map { run in
                IngredientRunData(
                    step: run.step.map { ($0 + 1, recipe.steps[$0].label) },
                    rows: run.ingredients.map { ingredient in
                        IngredientRowData(
                            id: ingredient.key, amount: ingredient.amount.map { Format.amount($0, system: units) },
                            text: ingredientText(ingredient))
                    })
            })
        }
    }
}

/// Sections of rows, the bold amount column aligned across all of them, hairlines between rows. A tap fills the
/// row's circle and strikes it through (cooking 3). A run with a step has a thin bracket on the right with that step's
/// number and label ("300 g Mehl … 50 g Kakao ┤ 2 mischen"); at accessibility sizes, or in a column too narrow for
/// the bracket (iPad's left column, a small phone), the step goes under its run instead, so the items keep their width.
struct IngredientList: View {
    let sections: [IngredientSectionData]
    @Binding var checked: Set<String>
    @State private var amountWidth: CGFloat = 0
    @State private var width: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var checkWidth: CGFloat = 22
    /// Below this, a bracket column would squeeze the items.
    @ScaledMetric(relativeTo: .body) private var bracketMinWidth: CGFloat = 330

    private var stacked: Bool { typeSize.isAccessibilitySize || (width > 0 && width < bracketMinWidth) }
    private var hasSteps: Bool { sections.contains { $0.runs.contains { $0.step != nil } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 0) {
                    if let title = section.title {
                        Eyebrow(verbatim: title)
                            .padding(.bottom, 6)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(Array(section.runs.enumerated()), id: \.element.id) { r, run in
                        if r > 0 { divider }
                        runView(run)
                    }
                }
            }
        }
        .onPreferenceChange(AmountWidthKey.self) { amountWidth = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var divider: some View { Divider().padding(.leading, checkWidth + 12) }

    @ViewBuilder private func runView(_ run: IngredientRunData) -> some View {
        let rows = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(run.rows.enumerated()), id: \.element.id) { i, row in
                if i > 0 { divider }
                IngredientRow(row: row, checked: $checked, amountWidth: amountWidth, maxWidth: hasSteps ? 80 : 92)
            }
        }
        if let step = run.step {
            if stacked {
                VStack(alignment: .leading, spacing: 0) {
                    rows
                    StepTag(number: step.number, label: step.label, bracket: false)
                        .padding(.leading, checkWidth + 12)
                        .padding(.bottom, 8)
                }
            } else {
                HStack(alignment: .center, spacing: 6) {
                    rows
                    StepTag(number: step.number, label: step.label, bracket: true)
                        .frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            rows
        }
    }
}

private struct AmountWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// One checkable line: circle, amount in its column (tabular digits), the item. Reports its amount's width through
/// `AmountWidthKey`, so the list around it can align the column. At accessibility sizes the amount sits above the item.
private struct IngredientRow: View {
    let row: IngredientRowData
    @Binding var checked: Set<String>
    let amountWidth: CGFloat
    /// The amount column's cap at the default size; it scales with Dynamic Type.
    let maxWidth: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var checkWidth: CGFloat = 22

    var body: some View {
        let isChecked = checked.contains(row.id)
        Button {
            withAnimation(.easeOut(duration: 0.15)) {
                if isChecked { checked.remove(row.id) } else { checked.insert(row.id) }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isChecked ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .frame(width: checkWidth)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            if let amount = row.amount { amountLabel(amount).monospacedDigit() }
                            row.text
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            amountLabel(row.amount ?? "")
                                .monospacedDigit()
                                .background {
                                    amountLabel(row.amount ?? "").monospacedDigit().fixedSize().hidden()
                                        .background(GeometryReader { Color.clear.preference(key: AmountWidthKey.self, value: $0.size.width) })
                                }
                                .frame(width: amountWidth > 0 ? min(amountWidth, maxWidth * scale) : nil, alignment: .leading)
                            row.text
                        }
                    }
                }
                .lineSpacing(2)
                .strikethrough(isChecked, color: theme.accent)
                .opacity(isChecked ? 0.38 : 1)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

/// "┤ 2 mischen": a hairline bracket over the run's height, the step's number and label beside its middle.
private struct StepTag: View {
    let number: Int
    let label: String
    let bracket: Bool
    /// Room for "2 verkneten" on one line; longer labels wrap.
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 80

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            if bracket {
                Bracket()
                    .stroke(.tint.opacity(0.45), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
                    .frame(width: 10)
                    .padding(.vertical, 10)
            } else {
                Image(systemName: "arrow.turn.down.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tint.opacity(0.6))
            }
            // A label is short ("mischen"); a long one keeps three lines, the steps below have it in full.
            Text("\(Text(number, format: .number).fontWeight(.bold).foregroundStyle(.tint))\u{202F}\u{202F}\(label)")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(bracket ? 3 : nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: bracket ? labelWidth : nil, alignment: .leading)
        }
        .padding(.vertical, bracket ? 0 : 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(number), \(label)"))
    }
}

/// "]" with a stub to the right at its middle.
nonisolated private struct Bracket: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            let x = rect.minX + 4
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: x, y: rect.minY))
            p.addLine(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.move(to: CGPoint(x: x, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// A checkable list in a sheet: Einkaufen on the recipe page, "Alle Zutaten" in cook mode.
struct IngredientSheet: View {
    let title: LocalizedStringKey
    let sections: [IngredientSectionData]
    @Binding var checked: Set<String>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                IngredientList(sections: sections, checked: $checked)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension IngredientSectionData {
    /// itemTotals: "380 g Zucker" with the parts per section quiet after it (cooking 3).
    static func shopping(_ recipe: DeviceRecipe, units: MeasurementSystem) -> [IngredientSectionData] {
        let rows = itemTotals(recipe).map { total in
            let amounts = total.totals.map { Format.amount($0, system: units) }.joined(separator: " + ")
            let parts: [String] = total.bySection.compactMap { part in
                guard let amount = part.amount else { return nil }
                let value = Format.amount(amount, system: units)
                return recipe.sectionName(part.sectionKey).map { "\(value) \($0)" } ?? value
            }
            let text = total.bySection.count > 1 && !parts.isEmpty
                ? Text("\(Text(total.item))\(Text(" (\(parts.joined(separator: ", ")))").foregroundStyle(.secondary))")
                : Text(total.item)
            return IngredientRowData(id: total.item, amount: amounts.isEmpty ? nil : amounts, text: text)
        }
        return [IngredientSectionData(title: nil, runs: [IngredientRunData(step: nil, rows: rows)])]
    }
}
