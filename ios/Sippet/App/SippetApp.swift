import SippetCore
import SwiftUI
import UserNotifications

@main
struct SippetApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // A timer's fallback notification rings while the app is open too.
        UNUserNotificationCenter.current().delegate = ForegroundNotifications.shared
    }

    var body: some Scene {
        WindowGroup {
            Root(model: model)
                .modifier(Themed())
                .task { await model.launch() }
                .onChange(of: scenePhase) { _, phase in
                    Task { await model.sceneActive(phase == .active) }
                }
        }
    }
}

private struct Root: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .launching:
                ProgressView()
            case .signedOut:
                SignInScreen(model: model)
            case .signedIn, .lookingAround:
                LibraryScreen(model: model)
                    #if DEBUG
                    .modifier(DebugOpen(model: model))
                    .modifier(DebugOpenTable(store: model.store))
                    #endif
            }
        }
        .alert("Something went wrong", isPresented: $model.alertMessage.isPresent) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}

/// Shows local notifications while the app is in the foreground too.
final class ForegroundNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundNotifications()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
