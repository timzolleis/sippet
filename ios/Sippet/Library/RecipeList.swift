import SippetCore
import SwiftUI

/// A tag the search narrows to; picked from the suggestions.
struct TagToken: Identifiable, Hashable {
    let name: String
    var id: String { name.lowercased() }
}

/// All recipes (with the collections as folders above), a collection, a smart collection, or a tag.
struct RecipeList: View {
    let model: AppModel
    let item: SidebarItem
    @State private var search = ""
    @State private var tokens: [TagToken] = []
    @State private var tagsFor: DeviceRecipe?
    @State private var collectionsFor: DeviceRecipe?
    /// The dragged order, kept on screen until a catch-up brings the server's order.
    @State private var pendingOrder: [String]?
    @Environment(LibraryNavigation.self) private var navigation
    @Environment(\.openURL) private var openURL

    private var store: LibraryStore { model.store }

    private var collection: String? {
        if case .collection(let name) = item { name } else { nil }
    }

    private var smart: SmartCollectionView? {
        guard case .smart(let name) = item else { return nil }
        return store.organization.smartCollections.first { $0.name == name }
    }

    /// The list before search: what the sidebar's choice holds.
    private var recipes: [DeviceRecipe] {
        switch item {
        case .all, .trash: store.library
        case .collection(let name): store.recipes(inCollection: name)
        case .smart: smart.map(store.recipes(matching:)) ?? []
        case .tag(let name): store.recipes(taggedWith: name)
        }
    }

    private var query: String { search.trimmingCharacters(in: .whitespaces) }
    private var isSearching: Bool { !query.isEmpty || !tokens.isEmpty }

    private var serverOrder: [String] {
        store.organization.collections.first { $0.name == collection }?.recipeIds ?? []
    }

    /// What the list shows: searched, narrowed to the picked tags, in the dragged order while it's on its way.
    private func shown(from recipes: [DeviceRecipe]) -> [DeviceRecipe] {
        var list = recipes
        if !query.isEmpty { list = store.search(query, in: list) }
        if !tokens.isEmpty {
            list = list.filter { recipe in
                let tags = Set(store.tags(of: recipe.id).map { $0.lowercased() })
                return tokens.allSatisfy { tags.contains($0.id) }
            }
        }
        guard !isSearching, let pendingOrder else { return list }
        let byId = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        let pending = Set(pendingOrder)
        return pendingOrder.compactMap { byId[$0] } + list.filter { !pending.contains($0.id) }
    }

    /// Tags not picked yet whose name holds the typed text; none before typing, so the results stay in view.
    private var suggestedTokens: [TagToken] {
        guard !query.isEmpty else { return [] }
        let picked = Set(tokens.map(\.id))
        return store.organization.tags.map { TagToken(name: $0.name) }.filter { token in
            !picked.contains(token.id) && item != .tag(token.name) && token.name.localizedStandardContains(query)
        }
    }

    var body: some View {
        let recipes = recipes
        let shown = shown(from: recipes)
        let folders = item == .all && !isSearching && !recipes.isEmpty ? Folder.all(in: store) : []
        List {
            if !folders.isEmpty {
                Section {
                    FolderGrid(folders: folders)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 20, trailing: 16))
                        .listRowSeparator(.hidden)
                } header: {
                    Text("Collections")
                }
            }
            Section {
                rows(shown)
            } header: {
                if !folders.isEmpty { Text("Recipes") }
            }
        }
        .listStyle(.plain)
        .headerProminence(.increased)
        // Moves, trashing, restoring and catch-ups slide rows in and out instead of redrawing the list.
        .animation(.snappy, value: shown.map(\.id))
        .overlay {
            if shown.isEmpty { empty }
        }
        .onChange(of: serverOrder) { pendingOrder = nil }
        .onChange(of: tokens) { search = "" }
        .navigationTitle(title)
        .navigationSubtitle(subtitle(count: shown.count))
        .searchable(text: $search, tokens: $tokens, prompt: Text("Title, ingredient or tag")) { token in
            Label(token.name, systemImage: "tag")
        }
        .searchSuggestions {
            // Tags as chips above the results; picking one turns it into a token.
            ForEach(suggestedTokens) { token in
                Label { Text(verbatim: token.name) } icon: {
                    Image(systemName: "tag.fill").foregroundStyle(TagColor(token.name).ink)
                }
                .searchCompletion(token)
            }
        }
        .toolbar {
            if collection != nil, !model.isOffline, !recipes.isEmpty { EditButton() }
        }
        .sheet(item: $tagsFor) { MembershipSheet.tags(of: $0, model: model) }
        .sheet(item: $collectionsFor) { MembershipSheet.collections(of: $0, model: model) }
        #if DEBUG
        .modifier(DebugListScript(search: $search, tagsFor: $tagsFor, collectionsFor: $collectionsFor, shown: shown))
        #endif
    }

    // MARK: rows

    private func rows(_ shown: [DeviceRecipe]) -> some View {
        ForEach(shown) { recipe in
            let zoom = LibraryRoute.recipeZoom(recipe.id, in: item)
            Button { navigation.open(.recipe(recipe.id, zoom: zoom)) } label: {
                RecipeRow(recipe: recipe, tags: store.tags(of: recipe.id), zoom: zoom)
                    .foregroundStyle(.primary)
            }
            .swipeActions(edge: .trailing) {
                Button("To the trash", systemImage: "trash", role: .destructive) { trash(recipe) }
                    .disabled(model.isOffline)
            }
            .swipeActions(edge: .leading) {
                Button("Tags…", systemImage: "tag") { tagsFor = recipe }
                    .tint(.indigo)
                    .disabled(model.isOffline)
            }
            .contextMenu {
                Group {
                    Button("Tags…", systemImage: "tag") { tagsFor = recipe }
                    Button("To collection…", systemImage: "folder.badge.plus") { collectionsFor = recipe }
                    if let collection {
                        // library 10
                        Button("Remove from \(collection)", systemImage: "folder.badge.minus") {
                            Task { await model.edit([.removeFromCollection(collection: collection, recipeIds: [recipe.id])]) }
                        }
                    }
                    Divider()
                    Button("To the trash", systemImage: "trash", role: .destructive) { trash(recipe) }
                }
                .disabled(model.isOffline)
            }
        }
        .onMove(perform: collection != nil && !isSearching && !model.isOffline ? { move(shown, from: $0, to: $1) } : nil)
    }

    private func trash(_ recipe: DeviceRecipe) {
        Task { await model.trash([recipe.id]) }
    }

    /// reorder_collection with the full order (library rule 11).
    private func move(_ shown: [DeviceRecipe], from offsets: IndexSet, to destination: Int) {
        guard let collection else { return }
        var ids = shown.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        let moved = Set(ids)
        let rest = serverOrder.filter { !moved.contains($0) }
        pendingOrder = ids
        Task {
            if await !model.edit([.reorderCollection(collection: collection, recipeIds: ids + rest)]) { pendingOrder = nil }
        }
    }

    // MARK: title and empty states

    private var title: Text {
        switch item {
        case .all, .trash: Text("All recipes")
        case .collection(let name), .smart(let name), .tag(let name): Text(verbatim: name)
        }
    }

    /// "9 recipes"; a smart collection adds its filter: "2 recipes · up to 30 min".
    private func subtitle(count: Int) -> Text {
        guard count > 0 || isSearching else { return Text(verbatim: "") }
        let recipes = String(localized: "\(count) recipes")
        guard let smart, !isSearching else { return Text(verbatim: recipes) }
        let filter = smart.filter.summary
        return Text(verbatim: filter.isEmpty ? recipes : "\(recipes) · \(filter)")
    }

    @ViewBuilder private var empty: some View {
        if isSearching {
            ContentUnavailableView.search(text: query.isEmpty ? tokens.map(\.name).joined(separator: ", ") : query)
        } else {
            switch item {
            case .all, .trash:
                ContentUnavailableView {
                    Label("No recipes yet", systemImage: "book.closed")
                } description: {
                    Text("Connect Claude, then ask it to save a recipe. It shows up here.")
                } actions: {
                    Button("Connect Claude") { openURL(AppConfig.accountURL) }
                        .buttonStyle(.borderedProminent)
                }
            case .collection(let name):
                ContentUnavailableView {
                    Label { Text("Nothing in \(name) yet") } icon: { Image(systemName: "folder") }
                } description: {
                    Text("Add recipes with To collection… in a recipe's menu.")
                }
            case .smart:
                ContentUnavailableView {
                    Label("No recipes match", systemImage: smart?.filter.symbol ?? "sparkles")
                } description: {
                    if let smart { Text(verbatim: smart.filter.summary) }
                }
            case .tag(let name):
                ContentUnavailableView {
                    Label { Text("No recipes tagged \(name)") } icon: { Image(systemName: "tag") }
                } description: {
                    Text("Tag recipes with Tags… in a recipe's menu.")
                }
            }
        }
    }
}
