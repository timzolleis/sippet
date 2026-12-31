import SwiftUI

/// A tag's colour: one of the recipe art's hue families (RecipeArt.swift), picked by the name, so a tag looks the
/// same everywhere. Fill and ink are OKLCH tones of the family: ink on fill and white on ink stay above 5:1.
struct TagColor {
    let fill: Color
    let ink: Color

    init(_ name: String) {
        let family = Self.families[Int(fnv1a(name.lowercased()) % UInt64(Self.families.count))]
        fill = Color(light: family.lightFill, dark: family.darkFill)
        ink = Color(light: family.lightInk, dark: family.darkInk)
    }

    /// berry, coral, sage, teal, sky, indigo, plum. Light fill L .93, ink L .48; dark fill L .30, ink L .80.
    private static let families: [(lightFill: UInt32, lightInk: UInt32, darkFill: UInt32, darkInk: UInt32)] = [
        (0xFFDDE9, 0x933861, 0x45202F, 0xF6A0C1),
        (0xFFDFDD, 0x99393B, 0x472020, 0xFDA19E),
        (0xD0F2DD, 0x007044, 0x0C3722, 0x7DD3A3),
        (0xC6F2EF, 0x006C6A, 0x003634, 0x58D4D0),
        (0xCFEDFF, 0x00658E, 0x043247, 0x71C9FA),
        (0xE0E7FF, 0x4555A6, 0x232B4C, 0xA7BAFF),
        (0xF5DFFC, 0x7B428C, 0x3A2341, 0xDCA7EC),
    ]
}

/// A tag as a tinted capsule with its count; filled when it's the open list.
struct TagChip: View {
    let name: String
    var count: Int?
    var selected = false

    var body: some View {
        let color = TagColor(name)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(name)
                .fontWeight(.medium)
                .multilineTextAlignment(.leading)
            if let count {
                Text(count, format: .number)
                    .monospacedDigit()
                    .opacity(0.7)
            }
        }
        .font(.subheadline)
        .foregroundStyle(selected ? AnyShapeStyle(Color(.systemBackground)) : AnyShapeStyle(color.ink))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(selected ? color.ink : color.fill, in: .capsule)
        .contentShape(.capsule)
    }
}

/// "● vegan  ● süß": each tag after a dot in its colour, for a row's quiet line.
func tagLine(_ tags: [String]) -> Text {
    tags.enumerated().reduce(Text(verbatim: "")) { line, entry in
        let dot = Text(Image(systemName: "circle.fill")).font(.system(size: 7)).foregroundStyle(TagColor(entry.element).ink)
        let gap = entry.offset == 0 ? "" : "   "
        return Text("\(line)\(gap)\(dot)\u{00A0}\(entry.element)")
    }
}
