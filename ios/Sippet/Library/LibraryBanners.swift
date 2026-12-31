import SippetCore
import SwiftUI

/// Over the library's top edge: what others changed, for 4 s (sync 4), and an "Offline" pill while offline (sync 5).
/// A notice about one recipe opens it.
struct LibraryBanners: View {
    let store: LibraryStore
    let notice: ChangeNotice?
    let isOffline: Bool
    let open: (String) -> Void
    @State private var shown: ChangeNotice?

    var body: some View {
        VStack(spacing: 8) {
            if let shown {
                Button {
                    if shown.recipeIds.count == 1 { open(shown.recipeIds[0]) }
                    self.shown = nil
                } label: {
                    Label(text(shown), systemImage: "sparkles")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if isOffline {
                Label("Offline", systemImage: "wifi.slash")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .glassEffect(.regular, in: .capsule)
                    .transition(.opacity)
            }
        }
        .padding(.top, 4)
        .animation(.snappy, value: shown)
        .animation(.snappy, value: isOffline)
        .accessibilityElement(children: .contain)
        .onChange(of: notice) { _, notice in
            if let notice { shown = notice }
        }
        .task(id: shown) {
            guard shown != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { shown = nil }
        }
    }

    /// "Claude revised Zupfkuchen", "Claude changed 4 recipes", in the device's language.
    private func text(_ notice: ChangeNotice) -> String {
        if notice.recipeIds.count == 1, let title = store.recipes[notice.recipeIds[0]]?.title {
            return notice.isRevision
                ? String(localized: "\(notice.author) revised \(title)")
                : String(localized: "\(notice.author) changed \(title)")
        }
        if notice.recipeIds.isEmpty { return String(localized: "\(notice.author) changed the library") }
        return String(localized: "\(notice.author) changed \(notice.recipeIds.count) recipes")
    }
}
