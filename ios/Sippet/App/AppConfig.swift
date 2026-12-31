import Foundation
import SippetCore
import UIKit

enum AppConfig {
    static let productionURL = URL(string: "https://sippet.bastelboxx.de")!

    static var serverURL: URL {
        #if DEBUG
        // Xcode passes SIPPET_URL only when it launches the app; remember it for launches from the home screen.
        let key = "debugServerURL"
        if let text = ProcessInfo.processInfo.environment["SIPPET_URL"], let url = URL(string: text) {
            UserDefaults.standard.set(text, forKey: key)
            return url
        }
        if let text = UserDefaults.standard.string(forKey: key), let url = URL(string: text) { return url }
        #if targetEnvironment(simulator)
        return URL(string: "http://localhost:1337")!
        #else
        return productionURL // a phone can't reach the Mac's localhost
        #endif
        #else
        return productionURL
        #endif
    }

    static var language: Language { Language(code: Locale.preferredLanguages.first) }

    static var libraryFile: URL {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #if DEBUG
        if DemoLibrary.isOn { return dir.appending(path: "demo-library.json") }
        #endif
        return dir.appending(path: "library.json")
    }
}

/// The measurement system the cook prefers, kept in Settings.
extension MeasurementSystem {
    static let defaultsKey = "units"
}

/// What this device calls itself in the change history (Settings); "iPhone" or "iPad" until the cook names it.
nonisolated enum DeviceName {
    static let defaultsKey = "deviceName"

    static func current() -> String {
        let saved = UserDefaults.standard.string(forKey: defaultsKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return saved.isEmpty ? defaultName : saved
    }

    /// Read once on the main actor at launch: `UIDevice` is main-actor only, `current()` is called from the API actor.
    nonisolated(unsafe) static var defaultName = "iPhone"
}
