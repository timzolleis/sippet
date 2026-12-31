import SippetCore
import SwiftUI

/// Sidebar | a stack rooted at the sidebar's choice. Recipes and folders push onto the stack with a zoom out of
/// their tile. iPhone collapses the sidebar into the same stack.
struct LibraryScreen: View {
    let model: AppModel
    @State private var navigation: LibraryNavigation
    @State private var organizer: Organizer
    @State private var showSettings = false
    @State private var columns: NavigationSplitViewVisibility = .automatic
    @Namespace private var zoom

    init(model: AppModel) {
        self.model = model
        let navigation = LibraryNavigation()
        _navigation = State(initialValue: navigation)
        _organizer = State(initialValue: Organizer(model: model, navigation: navigation))
    }

    private var store: LibraryStore { model.store }

    var body: some View {
        @Bindable var navigation = navigation
        NavigationSplitView(columnVisibility: $columns) {
            LibrarySidebar(store: store, showSettings: $showSettings)
        } detail: {
            NavigationStack(path: $navigation.path) {
                root
                    .navigationDestination(for: LibraryRoute.self, destination: destination)
                    .toolbar { simulateClaude }
            }
        }
        .environment(\.zoomNamespace, zoom)
        .environment(navigation)
        .environment(organizer)
        .modifier(OrganizePrompts(organizer: organizer))
        .overlay(alignment: .top) {
            LibraryBanners(store: store, notice: model.lastNotice, isOffline: model.isOffline && !model.isConnecting) { id in
                navigation.open(.recipe(id, zoom: nil))
            }
        }
        .sheet(isPresented: $showSettings) { SettingsScreen(model: model) }
        #if DEBUG
        .modifier(DebugLibraryScript(store: store, navigation: navigation, showSettings: $showSettings, columns: $columns))
        .task { await DemoChurn.run(store: store) }
        #endif
    }

    /// Looking around: Claude's next change, as it would arrive from a real library (ios.md Sample library).
    @ToolbarContentBuilder private var simulateClaude: some ToolbarContent {
        if let sample = model.sample, !isScreenshot {
            ToolbarItem(placement: .topBarTrailing) {
                // Words, not a lone sparkle: the toolbar drops a label's title, and a first look needs it.
                Button("Simulate Claude") { sample.simulateClaude() }
            }
        }
    }

    /// -SippetDemo screenshots show the library as a cook's, without the sample's controls.
    private var isScreenshot: Bool {
        #if DEBUG
        LaunchArguments.has("-SippetDemo")
        #else
        false
        #endif
    }

    @ViewBuilder private var root: some View {
        switch navigation.selection ?? .all {
        case .trash: TrashScreen(model: model)
        case let item: RecipeList(model: model, item: item)
        }
    }

    @ViewBuilder private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .recipe(let id, let source):
            recipePage(id).zoomed(from: source, in: zoom)
        case .list(let item):
            RecipeList(model: model, item: item).zoomed(from: LibraryRoute.folderZoom(item), in: zoom)
        }
    }

    @ViewBuilder private func recipePage(_ id: String) -> some View {
        if let recipe = store.recipes[id], recipe.trashedAt == nil {
            RecipeScreen(recipe: recipe).id(recipe.id)
        } else if store.recipes[id] != nil {
            ContentUnavailableView("In the trash", systemImage: "trash", description: Text("Restore it from the trash to read it again."))
        } else {
            ContentUnavailableView("This recipe is gone.", systemImage: "fork.knife")
        }
    }
}
