import SippetCore
import SwiftUI

/// Which tags a recipe has, or which collections it's in: a toggle per name, plus new names. Save sends one batch of
/// edits (library 1, 3–5 for tags; 7–10 for collections). A name typed but not added yet counts on Save.
struct MembershipSheet: View {
    /// What Save changes: names switched on, names switched off, and new names switched on.
    struct Change {
        var added: [String]
        var removed: [String]
        var created: [String]
    }

    let recipe: DeviceRecipe
    let names: [String]
    let newNameTitle: LocalizedStringKey
    let isOffline: Bool
    let save: (Change) -> Void
    private let original: Set<String>
    @State private var selected: Set<String>
    @State private var created: [String] = []
    @State private var newName = ""
    @Environment(\.dismiss) private var dismiss

    init(
        recipe: DeviceRecipe, names: [String], selected: Set<String>, newNameTitle: LocalizedStringKey,
        isOffline: Bool, save: @escaping (Change) -> Void
    ) {
        self.recipe = recipe
        self.names = names
        self.newNameTitle = newNameTitle
        self.isOffline = isOffline
        self.save = save
        original = selected
        _selected = State(initialValue: selected)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(names + created, id: \.self) { name in
                        Toggle(name, isOn: Binding(
                            get: { selected.contains(name) },
                            set: { on in if on { selected.insert(name) } else { selected.remove(name) } }))
                    }
                }
                Section(newNameTitle) {
                    HStack {
                        TextField("Name", text: $newName).onSubmit(addName)
                        Button("Add", action: addName).disabled(trimmedName.isEmpty)
                    }
                }
            }
            .navigationTitle(recipe.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: commit).disabled(isOffline || (selected == original && trimmedName.isEmpty))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespaces) }

    private func addName() {
        let name = trimmedName
        guard !name.isEmpty else { return }
        if !names.contains(name), !created.contains(name) { created.append(name) }
        selected.insert(name)
        newName = ""
    }

    private func commit() {
        addName()
        let isNew = Set(created)
        save(Change(
            added: selected.subtracting(original).subtracting(isNew).sorted(),
            removed: original.subtracting(selected).sorted(),
            created: created.filter(selected.contains)))
        dismiss()
    }
}

extension MembershipSheet {
    /// A recipe's tags; a new tag is made by tagging (library 1, 3–5).
    static func tags(of recipe: DeviceRecipe, model: AppModel) -> MembershipSheet {
        let store = model.store
        return MembershipSheet(
            recipe: recipe, names: store.organization.tags.map(\.name), selected: Set(store.tags(of: recipe.id)),
            newNameTitle: "New tag", isOffline: model.isOffline
        ) { change in
            let edits = (change.added + change.created).map { LibraryEdit.tag(tag: $0, recipeIds: [recipe.id]) }
                + change.removed.map { LibraryEdit.untag(tag: $0, recipeIds: [recipe.id]) }
            Task { await model.edit(edits) }
        }
    }

    /// The collections a recipe is in; a new collection is created with it (library 7–10).
    static func collections(of recipe: DeviceRecipe, model: AppModel) -> MembershipSheet {
        let collections = model.store.organization.collections
        return MembershipSheet(
            recipe: recipe, names: collections.map(\.name),
            selected: Set(collections.filter { $0.recipeIds.contains(recipe.id) }.map(\.name)),
            newNameTitle: "New collection", isOffline: model.isOffline
        ) { change in
            let edits = change.added.map { LibraryEdit.addToCollection(collection: $0, recipeIds: [recipe.id]) }
                + change.removed.map { LibraryEdit.removeFromCollection(collection: $0, recipeIds: [recipe.id]) }
                + change.created.map { LibraryEdit.createCollection(name: $0, recipeIds: [recipe.id]) }
            Task { await model.edit(edits) }
        }
    }
}
