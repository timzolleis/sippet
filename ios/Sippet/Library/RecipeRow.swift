import SippetCore
import SwiftUI

/// The recipe's art tile, the title, then time and tags.
/// At accessibility sizes the tile sits above the text and time and tags stack, so words don't break.
struct RecipeRow: View {
    let recipe: DeviceRecipe
    let tags: [String]
    let zoom: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var tile: CGFloat = 52

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        let side = min(tile, 72)
        layout {
            RecipeArtTile(id: recipe.id, size: side)
                .zoomSource(zoom, cornerRadius: side * 0.26)
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(.rounded(.headline))
                    .lineLimit(large ? nil : 2)
                if recipe.totalMinutes != nil || !tags.isEmpty {
                    let meta = large
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                    meta {
                        if let minutes = recipe.totalMinutes {
                            Label(Format.minutes(minutes), systemImage: "clock")
                                .labelStyle(SmallIconLabelStyle())
                                .fixedSize()
                        }
                        if !tags.isEmpty { tagLine(tags).lineLimit(large ? 3 : 1) }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: Text {
        var parts = [recipe.title]
        if let minutes = recipe.totalMinutes { parts.append(Format.minutes(minutes)) }
        if !tags.isEmpty { parts.append(String(localized: "Tags: \(tags.joined(separator: ", "))")) }
        return Text(verbatim: parts.joined(separator: ", "))
    }
}
