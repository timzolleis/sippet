import SippetCore
import SwiftUI

/// All recipes · Collections · Smart collections · Tags · Trash · Settings. Each with its count; collections show
/// their recipes' art, smart collections their filter's symbol, tags are chips in their colour.
struct LibrarySidebar: View {
    let store: LibraryStore
    @Binding var showSettings: Bool
    @Environment(LibraryNavigation.self) private var navigation
    @SceneStorage("sidebar.collections") private var collectionsOpen = true
    @SceneStorage("sidebar.smart") private var smartOpen = true
    @SceneStorage("sidebar.tags") private var tagsOpen = true

    var body: some View {
        let folders = Folder.all(in: store)
        let collections = folders.filter { $0.smartSymbol == nil }
        let smart = folders.filter { $0.smartSymbol != nil }
        let tags = store.organization.tags
        List(selection: Binding(get: { navigation.selection }, set: { navigation.choose($0) })) {
            SidebarRow(title: Text("All recipes"), count: store.library.count) { symbol("book") }
                .tag(SidebarItem.all)
            if !collections.isEmpty {
                Section("Collections", isExpanded: $collectionsOpen) {
                    ForEach(collections) { folder in
                        SidebarRow(title: Text(verbatim: folder.name), count: folder.recipeIds.count) {
                            CollectionThumb(recipeIds: folder.recipeIds)
                        }
                        .tag(folder.item)
                        .organizeMenu(.collection, folder.name)
                    }
                }
            }
            if !smart.isEmpty {
                Section("Smart collections", isExpanded: $smartOpen) {
                    ForEach(smart) { folder in
                        SidebarRow(title: Text(verbatim: folder.name), count: folder.recipeIds.count) {
                            SmartThumb(symbol: folder.smartSymbol ?? "sparkles")
                        }
                        .tag(folder.item)
                    }
                }
            }
            if !tags.isEmpty {
                Section("Tags", isExpanded: $tagsOpen) {
                    tagChips(tags)
                }
            }
            Section {
                SidebarRow(title: Text("Trash"), count: store.trash.count) { symbol("trash") }
                    .tag(SidebarItem.trash)
                Button("Settings", systemImage: "gearshape") { showSettings = true }
                    .foregroundStyle(.primary)
            }
        }
        .navigationTitle("Sippet")
        .animation(.snappy, value: store.organization)
        .animation(.snappy, value: store.trash.count)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).foregroundStyle(.tint)
    }

    /// One row of chips; each chip opens its tag and has the tag's menu.
    private func tagChips(_ tags: [TagView]) -> some View {
        Flow(spacing: 8, lineSpacing: 8) {
            ForEach(tags, id: \.name) { tag in
                let count = store.recipes(taggedWith: tag.name).count
                let selected = navigation.selection == .tag(tag.name)
                Button { navigation.choose(.tag(tag.name)) } label: {
                    TagChip(name: tag.name, count: count, selected: selected)
                }
                .buttonStyle(PressableStyle())
                .organizeMenu(.tag, tag.name) { TagChip(name: tag.name, count: count).padding(8) }
                .accessibilityLabel(Text(verbatim: tag.name))
                .accessibilityValue(Text("\(count) recipes"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
    }
}

/// Icon, name, count as a badge. At accessibility sizes the three stack, so the name keeps the row's width.
private struct SidebarRow<Icon: View>: View {
    let title: Text
    let count: Int
    @ViewBuilder let icon: Icon
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                icon
                title
                if count > 0 {
                    Text("\(count) recipes").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        } else {
            Label { title } icon: { icon }
                .badge(count)
        }
    }
}

/// A collection in the sidebar: its first four recipes' art as a mosaic; a quiet folder when it's empty.
private struct CollectionThumb: View {
    let recipeIds: [String]
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 30

    var body: some View {
        let side = min(size, 44)
        let ids = Array(recipeIds.prefix(4))
        Group {
            if ids.isEmpty {
                Image(systemName: "folder")
                    .font(.system(size: side * 0.45, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: side, height: side)
                    .background(Color(.tertiarySystemFill))
            } else {
                mosaic(ids, side: side)
            }
        }
        .clipShape(.rect(cornerRadius: side * 0.26))
        .overlay { RoundedRectangle(cornerRadius: side * 0.26).strokeBorder(.primary.opacity(0.06), lineWidth: 0.5) }
        .accessibilityHidden(true)
    }

    /// 1: whole; 2: halves; 3: one half, two quarters; 4: quarters.
    @ViewBuilder private func mosaic(_ ids: [String], side: CGFloat) -> some View {
        let gap: CGFloat = 1
        let half = (side - gap) / 2
        switch ids.count {
        case 1:
            RecipeArtView(id: ids[0]).frame(width: side, height: side)
        case 2:
            HStack(spacing: gap) {
                ForEach(ids, id: \.self) { RecipeArtView(id: $0).frame(width: half, height: side) }
            }
        case 3:
            HStack(spacing: gap) {
                RecipeArtView(id: ids[0]).frame(width: half, height: side)
                VStack(spacing: gap) {
                    ForEach(ids.dropFirst(), id: \.self) { RecipeArtView(id: $0).frame(width: half, height: half) }
                }
            }
        default:
            Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                GridRow { ForEach(ids.prefix(2), id: \.self) { RecipeArtView(id: $0).frame(width: half, height: half) } }
                GridRow { ForEach(ids.suffix(2), id: \.self) { RecipeArtView(id: $0).frame(width: half, height: half) } }
            }
        }
    }
}

/// A smart collection in the sidebar: its symbol on a tinted square, the same size as a collection's mosaic.
private struct SmartThumb: View {
    let symbol: String
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 30

    var body: some View {
        let side = min(size, 44)
        Image(systemName: symbol)
            .font(.system(size: side * 0.46, weight: .semibold))
            .foregroundStyle(.tint)
            .frame(width: side, height: side)
            .background(.tint.opacity(0.14), in: .rect(cornerRadius: side * 0.26))
            .accessibilityHidden(true)
    }
}
