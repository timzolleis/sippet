import SippetCore
import SwiftUI

// Renaming and deleting tags and collections (library 6, 8, 12), reachable from the sidebar, the chips, and the
// folder tiles. The prompts live once, on LibraryScreen.

/// A tag or collection the cook renames or deletes.
struct OrganizeTarget: Identifiable, Hashable {
    enum Kind { case tag, collection }
    let kind: Kind
    let name: String
    var id: String { "\(kind)-\(name)" }
    var item: SidebarItem { kind == .tag ? .tag(name) : .collection(name) }

    func renamed(_ name: String) -> OrganizeTarget { OrganizeTarget(kind: kind, name: name) }

    func renameEdit(to name: String) -> LibraryEdit {
        kind == .tag ? .renameTag(tag: self.name, to: name) : .renameCollection(collection: self.name, to: name)
    }

    var deleteEdit: LibraryEdit {
        kind == .tag ? .deleteTag(tag: name) : .deleteCollection(collection: name)
    }
}

/// The open rename or delete prompt, and what follows when the server takes it.
@MainActor @Observable
final class Organizer {
    var renaming: OrganizeTarget?
    var newName = ""
    var deleting: OrganizeTarget?

    @ObservationIgnored private let model: AppModel
    @ObservationIgnored private let navigation: LibraryNavigation

    init(model: AppModel, navigation: LibraryNavigation) {
        self.model = model
        self.navigation = navigation
    }

    func startRename(_ target: OrganizeTarget) {
        guard !model.isOffline else { model.alertMessage = String(localized: "Offline"); return }
        newName = target.name
        renaming = target
    }

    func startDelete(_ target: OrganizeTarget) {
        guard !model.isOffline else { model.alertMessage = String(localized: "Offline"); return }
        deleting = target
    }

    func rename() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard let target = renaming, !name.isEmpty, name != target.name else { return }
        Task {
            guard await model.edit([target.renameEdit(to: name)]) else { return }
            navigation.renamed(target.item, to: target.renamed(name).item)
        }
    }

    func delete(_ target: OrganizeTarget) {
        Task {
            guard await model.edit([target.deleteEdit]) else { return }
            navigation.deleted(target.item)
        }
    }
}

/// The rename alert and the delete dialog.
struct OrganizePrompts: ViewModifier {
    @Bindable var organizer: Organizer

    func body(content: Content) -> some View {
        content
            .alert(organizer.renaming?.kind == .collection ? "Rename collection" : "Rename tag",
                   isPresented: $organizer.renaming.isPresent) {
                TextField("Name", text: $organizer.newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { organizer.rename() }
            }
            .confirmationDialog(
                "Delete?", isPresented: $organizer.deleting.isPresent, titleVisibility: .visible,
                presenting: organizer.deleting
            ) { target in
                Button("Delete “\(target.name)”", role: .destructive) { organizer.delete(target) }
            } message: { _ in
                Text("The recipes stay in your library.")
            }
    }
}

extension View {
    /// Rename… and Delete as a context menu and as VoiceOver actions.
    func organizeMenu(_ kind: OrganizeTarget.Kind, _ name: String) -> some View {
        modifier(OrganizeMenu<EmptyView>(target: OrganizeTarget(kind: kind, name: name), preview: nil))
    }

    /// `preview` is for views inside a List row (a folder tile, a chip): without it the menu lifts the whole row.
    func organizeMenu(_ kind: OrganizeTarget.Kind, _ name: String, @ViewBuilder preview: () -> some View) -> some View {
        modifier(OrganizeMenu(target: OrganizeTarget(kind: kind, name: name), preview: preview()))
    }
}

private struct OrganizeMenu<Preview: View>: ViewModifier {
    let target: OrganizeTarget
    let preview: Preview?
    @Environment(Organizer.self) private var organizer

    func body(content: Content) -> some View {
        Group {
            if let preview {
                content.contextMenu { items } preview: { preview }
            } else {
                content.contextMenu { items }
            }
        }
        .accessibilityAction(named: "Rename…") { organizer.startRename(target) }
        .accessibilityAction(named: "Delete") { organizer.startDelete(target) }
    }

    @ViewBuilder private var items: some View {
        Button("Rename…", systemImage: "pencil") { organizer.startRename(target) }
        Button("Delete", systemImage: "trash", role: .destructive) { organizer.startDelete(target) }
    }
}
