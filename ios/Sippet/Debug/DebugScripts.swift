#if DEBUG
import SippetCore
import SwiftUI

/// Launch arguments for screenshots and recordings. `-Flag value` pairs; `UserDefaults` sees them too.
enum LaunchArguments {
    static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }

    static func value(_ flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        return args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
}

/// `-SippetSelect sidebar|trash|collection:<name>|smart:<name>|tag:<name>`, `-SippetSettings`, `-SippetColumns` (iPad: sidebar shown),
/// `-SippetPush recipe:<title prefix>|folder:<name>` (after `-SippetPushDelay <s>`, default 0.6; `-SippetPop <s>`
/// pops again after that long).
struct DebugLibraryScript: ViewModifier {
    let store: LibraryStore
    let navigation: LibraryNavigation
    @Binding var showSettings: Bool
    @Binding var columns: NavigationSplitViewVisibility

    func body(content: Content) -> some View {
        content.task { await run() }
    }

    private func run() async {
        if LaunchArguments.has("-SippetSettings") { showSettings = true }
        if LaunchArguments.has("-SippetColumns") { columns = .all }
        if let select = LaunchArguments.value("-SippetSelect") {
            let name = select.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            switch select.split(separator: ":").first {
            case "sidebar": navigation.choose(nil)
            case "trash": navigation.choose(.trash)
            case "collection": navigation.choose(.collection(name))
            case "smart": navigation.choose(.smart(name))
            case "tag": navigation.choose(.tag(name))
            default: break
            }
        }
        guard let push = LaunchArguments.value("-SippetPush") else { return }
        try? await Task.sleep(for: .seconds(Double(LaunchArguments.value("-SippetPushDelay") ?? "") ?? 0.6))
        let name = push.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        if push.hasPrefix("folder:") {
            let isSmart = store.organization.smartCollections.contains { $0.name == name }
            navigation.open(.list(isSmart ? .smart(name) : .collection(name)))
        } else if let recipe = store.library.first(where: { $0.title.lowercased().hasPrefix(name.lowercased()) }) {
            navigation.open(.recipe(recipe.id, zoom: LibraryRoute.recipeZoom(recipe.id, in: navigation.selection ?? .all)))
        }
        if let pop = Double(LaunchArguments.value("-SippetPop") ?? "") {
            try? await Task.sleep(for: .seconds(pop))
            navigation.path.removeAll()
        }
    }
}

/// `-SippetSheet tags|collections` opens the sheet for the first recipe; `-SippetSearch <text>` types into the search;
/// `-SippetScrollEnd` starts at the end.
struct DebugListScript: ViewModifier {
    @Binding var search: String
    @Binding var tagsFor: DeviceRecipe?
    @Binding var collectionsFor: DeviceRecipe?
    let shown: [DeviceRecipe]

    func body(content: Content) -> some View {
        content
            .defaultScrollAnchor(DebugScroll.anchor)
            .task {
                if let text = LaunchArguments.value("-SippetSearch") { search = text }
                guard let sheet = LaunchArguments.value("-SippetSheet"), let first = shown.first else { return }
                if sheet == "tags" { tagsFor = first } else { collectionsFor = first }
            }
    }
}
#endif
