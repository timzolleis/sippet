import SippetCore
import SwiftUI

/// A column's root: the sidebar's choice.
enum SidebarItem: Hashable {
    case all, collection(String), smart(String), tag(String), trash

    /// Stable text for zoom ids.
    var key: String {
        switch self {
        case .all: "all"
        case .collection(let name): "collection:\(name)"
        case .smart(let name): "smart:\(name)"
        case .tag(let name): "tag:\(name)"
        case .trash: "trash"
        }
    }
}

/// What the detail stack pushes. `zoom` names the tile it grows out of; nil is a plain push.
enum LibraryRoute: Hashable {
    case recipe(String, zoom: String?)
    case list(SidebarItem)

    /// A folder tile's zoom id.
    static func folderZoom(_ item: SidebarItem) -> String { "folder/\(item.key)" }

    /// A recipe row's zoom id, unique per list: the same recipe can sit in several.
    static func recipeZoom(_ id: String, in list: SidebarItem) -> String { "\(list.key)/\(id)" }
}

/// Where the library is: the sidebar's choice and the stack on top of it. Rows and tiles push with `open` instead
/// of a NavigationLink, which a List draws with a chevron. In the environment as an object, so reading it doesn't
/// re-render a row whenever LibraryScreen does (a closure in the environment would).
@MainActor @Observable
final class LibraryNavigation {
    private(set) var selection: SidebarItem? = .all
    var path: [LibraryRoute] = []

    /// Choosing in the sidebar starts the stack over.
    func choose(_ item: SidebarItem?) {
        selection = item
        path = []
    }

    func open(_ route: LibraryRoute) { path.append(route) }

    /// A tag or collection was renamed: wherever it shows, it shows under its new name.
    func renamed(_ old: SidebarItem, to new: SidebarItem) {
        if selection == old { selection = new }
        path = path.map { $0 == .list(old) ? .list(new) : $0 }
    }

    /// A tag or collection was deleted: its list closes.
    func deleted(_ item: SidebarItem) {
        if selection == item { selection = .all }
        if let at = path.firstIndex(of: .list(item)) { path.removeSubrange(at...) }
    }
}

extension EnvironmentValues {
    /// The namespace the library's zoom transitions match in; nil outside LibraryScreen.
    @Entry var zoomNamespace: Namespace.ID?
}

extension View {
    /// Marks the view a zoom transition grows out of, clipped like the tile.
    func zoomSource(_ id: String, cornerRadius: CGFloat = 12) -> some View {
        modifier(ZoomSource(id: id, cornerRadius: cornerRadius))
    }

    /// The zoom out of the tile named `source`; a plain push without one.
    @ViewBuilder func zoomed(from source: String?, in namespace: Namespace.ID) -> some View {
        if let source {
            navigationTransition(.zoom(sourceID: source, in: namespace))
        } else {
            self
        }
    }
}

private struct ZoomSource: ViewModifier {
    let id: String
    let cornerRadius: CGFloat
    @Environment(\.zoomNamespace) private var namespace

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { $0.clipShape(.rect(cornerRadius: cornerRadius)) }
        } else {
            content
        }
    }
}
