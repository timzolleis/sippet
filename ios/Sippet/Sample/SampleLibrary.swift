import Foundation
import Observation
import SippetCore

/// "Look around" (ios.md Sample library): the sample recipes on this device, no account and no server. The cook's
/// organizing applies here, and "Simulate Claude" plays what Claude would change. Both go through
/// `LibraryStore.apply`, like a catch-up, so lists, the recipe page and the banner behave as with a real library.
@MainActor @Observable
final class SampleLibrary {
    let store: LibraryStore
    /// sync rule 4, as SyncEngine's: what "Claude" changed last.
    private(set) var lastNotice: ChangeNotice?
    @ObservationIgnored private var nextClaudeChange = 0

    init() {
        let file = URL.temporaryDirectory.appending(path: "sample-library.json")
        try? FileManager.default.removeItem(at: file)
        store = LibraryStore(file: file)
        try? store.replace(with: SampleRecipes.library)
    }

    // MARK: the cook's writes, applied here (the server's rules, simplified: no refusals)

    func edit(_ edits: [LibraryEdit]) {
        var organization = store.organization
        for edit in edits { Self.apply(edit, to: &organization) }
        commit(by: .device, kind: .libraryChanged, recipes: [], organization: organization)
    }

    func trash(_ ids: [String]) {
        let trashed = ids.compactMap { store.recipes[$0] }.map { recipe in
            var recipe = recipe
            recipe.trashedAt = .now
            recipe.purgeAt = .now.addingTimeInterval(30 * 86_400)
            return recipe
        }
        commit(by: .device, kind: .recipesTrashed, recipes: trashed, organization: store.organization)
    }

    func restore(_ ids: [String]) {
        let restored = ids.compactMap { store.recipes[$0] }.map { recipe in
            var recipe = recipe
            recipe.trashedAt = nil
            recipe.purgeAt = nil
            return recipe
        }
        commit(by: .device, kind: .recipesRestored, recipes: restored, organization: store.organization)
    }

    // MARK: Claude

    /// The next of four changes Claude makes in a real library: add a recipe, revise one, file recipes, tag them.
    /// After the fourth, the sample library starts over.
    func simulateClaude() {
        if nextClaudeChange == 0, store.recipes[SampleRecipes.kuerbissuppe.id] != nil {
            try? store.replace(with: SampleRecipes.library)
        }
        let change = nextClaudeChange
        nextClaudeChange = (nextClaudeChange + 1) % 4
        var organization = store.organization
        switch change {
        case 0:
            let soup = SampleRecipes.kuerbissuppe
            Self.apply(.tag(tag: "vegan", recipeIds: [soup.id]), to: &organization)
            commit(by: .claude, kind: .recipeAdded, recipes: [soup], organization: organization)
        case 1:
            guard var zupfkuchen = store.recipes["rcp_zupfkuchen"] else { return }
            if let sugar = zupfkuchen.ingredients.firstIndex(where: { $0.key == "zucker-teig" }) {
                zupfkuchen.ingredients[sugar].amount?.value = 150
            }
            zupfkuchen.revision += 1
            commit(by: .claude, kind: .recipeRevised, recipes: [zupfkuchen], organization: organization)
        case 2:
            let festive = ["rcp_zimtschnecken", "rcp_zupfkuchen", "rcp_bananenbrot"]
            Self.apply(.addToCollection(collection: "Weihnachten", recipeIds: festive), to: &organization)
            commit(by: .claude, kind: .libraryChanged, recipeIds: festive, recipes: [], organization: organization)
        default:
            let quick = store.library.filter { ($0.totalMinutes ?? .infinity) <= 30 }.map(\.id)
            Self.apply(.tag(tag: "schnell", recipeIds: quick), to: &organization)
            commit(by: .claude, kind: .libraryChanged, recipeIds: quick, recipes: [], organization: organization)
        }
    }

    // MARK: one path into the store

    private func commit(
        by author: ChangeAuthorKind, kind: ChangeKind, recipeIds: [String]? = nil, recipes: [DeviceRecipe],
        organization: LibraryOrganization
    ) {
        let seq = (store.seq ?? 0) + 1
        let name = author == .claude ? "Claude" : DeviceName.current()
        let change = ChangeView(
            seq: seq, at: .now, by: ChangeAuthor(kind: author, name: name), kind: kind,
            recipeIds: recipeIds ?? recipes.map(\.id))
        try? store.apply(ChangesAfter(seq: seq, changes: [change], recipes: recipes, purgedRecipeIds: [], organization: organization))
        if let notice = ChangeNotice([change], ownDevice: DeviceName.current()) { lastNotice = notice }
    }

    /// One library edit on the organization (mcp.md Library edits, without the refusals).
    private static func apply(_ edit: LibraryEdit, to organization: inout LibraryOrganization) {
        func adding(_ ids: [String], to list: [String]) -> [String] { list + ids.filter { !list.contains($0) } }
        switch edit {
        case .tag(let tag, let ids):
            if let i = organization.tags.firstIndex(where: { $0.name == tag }) {
                organization.tags[i].recipeIds = adding(ids, to: organization.tags[i].recipeIds)
            } else {
                organization.tags.append(TagView(name: tag, recipeIds: ids))
            }
        case .untag(let tag, let ids):
            if let i = organization.tags.firstIndex(where: { $0.name == tag }) { organization.tags[i].recipeIds.removeAll(where: ids.contains) }
        case .renameTag(let tag, let to):
            if let i = organization.tags.firstIndex(where: { $0.name == tag }) { organization.tags[i].name = to }
        case .mergeTags(let tag, let into):
            guard let from = organization.tags.firstIndex(where: { $0.name == tag }) else { return }
            let ids = organization.tags.remove(at: from).recipeIds
            apply(.tag(tag: into, recipeIds: ids), to: &organization)
        case .deleteTag(let tag):
            organization.tags.removeAll { $0.name == tag }
        case .createCollection(let name, let ids):
            organization.collections.append(CollectionView(name: name, recipeIds: ids ?? []))
        case .addToCollection(let name, let ids):
            if let i = organization.collections.firstIndex(where: { $0.name == name }) {
                organization.collections[i].recipeIds = adding(ids, to: organization.collections[i].recipeIds)
            }
        case .removeFromCollection(let name, let ids):
            if let i = organization.collections.firstIndex(where: { $0.name == name }) {
                organization.collections[i].recipeIds.removeAll(where: ids.contains)
            }
        case .reorderCollection(let name, let ids):
            if let i = organization.collections.firstIndex(where: { $0.name == name }) { organization.collections[i].recipeIds = ids }
        case .renameCollection(let name, let to):
            if let i = organization.collections.firstIndex(where: { $0.name == name }) { organization.collections[i].name = to }
        case .deleteCollection(let name):
            organization.collections.removeAll { $0.name == name }
        case .saveSmartCollection(let name, let newName, let filter):
            let saved = SmartCollectionView(name: newName ?? name, filter: filter)
            if let i = organization.smartCollections.firstIndex(where: { $0.name == name }) {
                organization.smartCollections[i] = saved
            } else {
                organization.smartCollections.append(saved)
            }
        case .deleteSmartCollection(let name):
            organization.smartCollections.removeAll { $0.name == name }
        }
    }
}
