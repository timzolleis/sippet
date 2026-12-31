import SippetCore
import SwiftUI

// The recipe page and cook mode: plain backgrounds, SF Rounded, one accent.

extension Font {
    /// Titles and headings; the screens set `.fontDesign(.rounded)` for the rest.
    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

/// An SF Symbol on a soft accent disc: headings, the header's facts.
struct IconBadge: View {
    let systemName: String
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: side * 0.46, weight: .semibold))
            .foregroundStyle(.tint)
            .frame(width: side, height: side)
            .background(.tint.opacity(0.13), in: .circle)
            .accessibilityHidden(true)
    }
}

/// "Zutaten" with its symbol on a disc.
struct SectionHeading: View {
    let title: LocalizedStringKey
    let systemName: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            IconBadge(systemName: systemName)
            Text(title)
                .font(.rounded(.title2, weight: .bold))
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A small caps label: section names, "Schritt 3 von 11".
struct Eyebrow: View {
    let text: Text
    init(_ text: Text) { self.text = text }
    init(verbatim: String) { text = Text(verbatim: verbatim) }

    var body: some View {
        text
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.9)
            .foregroundStyle(.secondary)
    }
}

/// Lines break between words of a list, never inside "1 Pck. Vanillezucker" or "170 °C".
func nbsp(_ s: String) -> String { s.replacingOccurrences(of: " ", with: "\u{00A0}") }

/// "¼ TL (2 g)": the amount bold, the second amount in parentheses regular and quiet.
func amountLabel(_ amount: String, weight: Font.Weight = .bold) -> Text {
    if let open = amount.range(of: " (") {
        let main = nbsp(String(amount[..<open.lowerBound]))
        let second = " " + nbsp(String(amount[amount.index(after: open.lowerBound)...]))
        return Text("\(Text(main).fontWeight(weight))\(Text(second).foregroundStyle(.secondary))")
    }
    return Text(nbsp(amount)).fontWeight(weight)
}

/// "Zitronensaft, auspressen – optional": the item in full colour, prep, note, and optional quiet.
func ingredientText(_ ingredient: Ingredient) -> Text {
    let detail = Format.ingredientDetail(ingredient)
    return detail.isEmpty ? Text(ingredient.item) : Text("\(Text(ingredient.item))\(Text(detail).foregroundStyle(.secondary))")
}

/// "800 g" over a smaller "2 Becher": keeps the amount column narrow where the type is large (cook mode).
struct StackedAmount: View {
    let amount: String

    var body: some View {
        if let open = amount.range(of: " ("), amount.hasSuffix(")") {
            VStack(alignment: .leading, spacing: 0) {
                amountLabel(String(amount[..<open.lowerBound]))
                Text(amount[open.upperBound..<amount.index(before: amount.endIndex)])
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        } else {
            amountLabel(amount)
        }
    }
}
