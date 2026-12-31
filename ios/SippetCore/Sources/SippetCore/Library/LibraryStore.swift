import Foundation
import Observation

/// What library.json holds.
private struct Snapshot: Codable {
    var seq: Int?
    var recipes: [DeviceRecipe]
    var organization: LibraryOrganization
}

/// The device's copy of the library (sync rules 5, 6).
///
/// Every read a screen makes (lists, counts, tags of a recipe, search) comes from an index built once when the
/// library changes, which it does only through `commit`. A body may ask as often as it
/// likes.
@MainActor @Observable
public final class LibraryStore {
    public private(set) var seq: Int?
    public private(set) var recipes: [String: DeviceRecipe] = [:]
    public private(set) var organization = LibraryOrganization()
    private var index = Index([:], LibraryOrganization())

    /// Not trashed, by title.
    public var library: [DeviceRecipe] { index.library }

    /// By purgeAt, soonest first.
    public var trash: [DeviceRecipe] { index.trash }

    @ObservationIgnored private let file: URL

    /// Loads library.json at launch, before any network. A missing or unreadable file is an empty library.
    public init(file: URL) {
        self.file = file
        guard let data = try? Data(contentsOf: file), let snapshot = try? SippetJSON.decoder().decode(Snapshot.self, from: data) else { return }
        commit(seq: snapshot.seq, recipes: byId(snapshot.recipes), organization: snapshot.organization)
    }

    public func tags(of recipeId: String) -> [String] { index.tagsByRecipe[recipeId] ?? [] }

    /// cooking 9: every word in the title, an ingredient, or a step. Words under 3 letters match the title only.
    /// Trashed recipes never appear.
    public func search(_ text: String, in recipes: [DeviceRecipe]) -> [DeviceRecipe] {
        let words = text.split(whereSeparator: \.isWhitespace).map { searchable(String($0)) }
        return recipes.filter { recipe in
            guard recipe.trashedAt == nil else { return false }
            let text = index.searchText[recipe.id] ?? SearchText(recipe)
            return words.allSatisfy { word in
                word.count < 3 ? text.title.contains(word) : text.everything.contains(word)
            }
        }
    }

    /// In the collection's order; trashed recipes left out.
    public func recipes(inCollection name: String) -> [DeviceRecipe] {
        guard let collection = organization.collections.first(where: { $0.name.lowercased() == name.lowercased() }) else { return [] }
        return collection.recipeIds.compactMap { recipes[$0] }.filter { $0.trashedAt == nil }
    }

    public func recipes(matching smart: SmartCollectionView) -> [DeviceRecipe] {
        library.filter { recipeMatchesFilter($0, tags: tags(of: $0.id), filter: smart.filter) }
    }

    public func recipes(taggedWith tag: String) -> [DeviceRecipe] {
        guard let view = organization.tags.first(where: { $0.name.lowercased() == tag.lowercased() }) else { return [] }
        let ids = Set(view.recipeIds)
        return library.filter { ids.contains($0.id) }
    }

    /// Replace everything (sync rule 6); writes library.json.
    public func replace(with library: LibraryAtChange) throws {
        commit(seq: library.seq, recipes: byId(library.recipes), organization: library.organization)
        try save()
    }

    /// Upsert recipes, delete purged ones, replace the organization, set seq; writes library.json.
    public func apply(_ changes: ChangesAfter) throws {
        var recipes = recipes
        for recipe in changes.recipes { recipes[recipe.id] = recipe }
        for id in changes.purgedRecipeIds { recipes[id] = nil }
        commit(seq: changes.seq, recipes: recipes, organization: changes.organization)
        try save()
    }

    /// Sign out: forget everything and delete library.json.
    public func reset() throws {
        commit(seq: nil, recipes: [:], organization: LibraryOrganization())
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    /// The one way the library changes: the index follows in the same step.
    private func commit(seq: Int?, recipes: [String: DeviceRecipe], organization: LibraryOrganization) {
        self.seq = seq
        self.recipes = recipes
        self.organization = organization
        index = Index(recipes, organization)
    }

    private func save() throws {
        let snapshot = Snapshot(seq: seq, recipes: Array(recipes.values), organization: organization)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SippetJSON.encoder().encode(snapshot).write(to: file, options: .atomic)
    }
}

/// What the store derives from its recipes and organization.
private struct Index {
    var library: [DeviceRecipe] = []
    var trash: [DeviceRecipe] = []
    var tagsByRecipe: [String: [String]] = [:]
    /// Folded once per change, not per keystroke.
    var searchText: [String: SearchText] = [:]

    init(_ recipes: [String: DeviceRecipe], _ organization: LibraryOrganization) {
        library = recipes.values.filter { $0.trashedAt == nil }.sorted(by: byTitle)
        trash = recipes.values.filter { $0.trashedAt != nil }.sorted {
            switch ($0.purgeAt, $1.purgeAt) {
            case (let a?, let b?) where a != b: a < b
            case (nil, _?): false
            case (_?, nil): true
            default: byTitle($0, $1)
            }
        }
        for tag in organization.tags {
            for id in tag.recipeIds { tagsByRecipe[id, default: []].append(tag.name) }
        }
        searchText = recipes.mapValues(SearchText.init)
    }
}

/// A recipe's title and all its words, folded for search (case and accents don't matter).
private struct SearchText {
    let title: String
    let everything: String

    init(_ recipe: DeviceRecipe) {
        title = searchable(recipe.title)
        everything = searchableText(of: recipe)
    }
}

private func byId(_ recipes: [DeviceRecipe]) -> [String: DeviceRecipe] {
    Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
}

private func byTitle(_ a: DeviceRecipe, _ b: DeviceRecipe) -> Bool {
    let order = a.title.localizedStandardCompare(b.title)
    return order == .orderedSame ? a.id < b.id : order == .orderedAscending
}
