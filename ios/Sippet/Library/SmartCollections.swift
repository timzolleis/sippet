import SippetCore
import SwiftUI

/// How a smart collection's filter reads in the library (library 13).
extension RecipeFilter {
    /// Its symbol, from what it asks most visibly.
    var symbol: String {
        if maxTotalMinutes != nil { return "timer" }
        if tags != nil { return "tag" }
        if items?.isEmpty == false { return "carrot" }
        if hasFlow != nil { return "point.3.connected.trianglepath.dotted" }
        if text?.isEmpty == false { return "text.magnifyingglass" }
        return "sparkles"
    }

    /// "up to 30 min · vegan · not süß": the filter in a line, for the list's subtitle.
    var summary: String {
        var parts: [String] = []
        if let minutes = maxTotalMinutes { parts.append(String(localized: "up to \(Format.minutes(minutes))")) }
        if let tags {
            if let all = tags.all, !all.isEmpty { parts.append(all.joined(separator: " + ")) }
            if let any = tags.any, !any.isEmpty { parts.append(any.joined(separator: " / ")) }
            if let none = tags.none, !none.isEmpty { parts.append(String(localized: "not \(none.joined(separator: ", "))")) }
        }
        if let items, !items.isEmpty { parts.append(String(localized: "with \(items.joined(separator: ", "))")) }
        if let hasFlow { parts.append(hasFlow ? String(localized: "with a flow") : String(localized: "without a flow")) }
        if let text, !text.isEmpty { parts.append("“\(text)”") }
        return parts.joined(separator: " · ")
    }
}

/// A collection or smart collection as the library shows it: a sidebar row, a folder tile above All recipes.
struct Folder: Identifiable {
    let item: SidebarItem
    let name: String
    let recipeIds: [String]
    /// A smart collection's symbol; nil for a collection.
    let smartSymbol: String?
    var id: SidebarItem { item }

    /// Collections, then smart collections, each with its recipes.
    @MainActor static func all(in store: LibraryStore) -> [Folder] {
        store.organization.collections.map { collection in
            Folder(item: .collection(collection.name), name: collection.name,
                   recipeIds: store.recipes(inCollection: collection.name).map(\.id), smartSymbol: nil)
        } + store.organization.smartCollections.map { smart in
            Folder(item: .smart(smart.name), name: smart.name,
                   recipeIds: store.recipes(matching: smart).map(\.id), smartSymbol: smart.filter.symbol)
        }
    }
}
