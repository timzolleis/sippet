import Foundation
import Observation
import SippetCore
import UIKit

/// The wiring of SippetCore: sign-in, the sync engine, and the library writes. Views hold no logic beyond view state.
@MainActor @Observable
final class AppModel {
    enum Phase { case launching, signedOut, signedIn }

    let tokens: TokenStore
    let store: LibraryStore
    private(set) var signIn: SignIn?
    private(set) var api: DeviceAPI?
    private(set) var sync: SyncEngine?
    /// Launch shows the library from disk while this finds the server; no "Offline" until it has tried.
    private(set) var isConnecting = false
    /// A refusal or failure for the cook, shown in an alert.
    var alertMessage: String?
    private var session: Phase = .launching

    init(tokens: TokenStore = .keychain(), store: LibraryStore = LibraryStore(file: AppConfig.libraryFile)) {
        DeviceName.defaultName = UIDevice.current.model
        self.tokens = tokens
        self.store = store
    }

    /// Signed out as soon as the sync engine is: a failed refresh keeps library.json (account rule 8), a deleted
    /// account has already forgotten it (account rule 9).
    var phase: Phase { sync?.signedOut != nil ? .signedOut : session }

    var isOffline: Bool {
        #if DEBUG
        if DemoLibrary.isOn { return DemoLibrary.isOffline }
        #endif
        return sync == nil || sync?.state == .offline
    }

    /// Launch: the library is already loaded from disk; decide signed in or out.
    func launch() async {
        #if DEBUG
        if DemoLibrary.isOn {
            try? store.replace(with: DemoLibrary.library)
            session = .signedIn
            return
        }
        if let token = ProcessInfo.processInfo.environment["SIPPET_REFRESH_TOKEN"], !token.isEmpty,
           (try? await tokens.refreshToken()) == nil {
            try? await tokens.storeRefreshToken(token)
        }
        #endif
        guard (try? await tokens.refreshToken()) != nil else { session = .signedOut; return }
        // The library is on disk: show it now. Until connect() has a sync engine, isOffline holds writes back.
        session = .signedIn
        isConnecting = true
        await connect()
        isConnecting = false
    }

    /// Scene active / background.
    func sceneActive(_ active: Bool) async {
        guard phase == .signedIn else { return }
        #if DEBUG
        if DemoLibrary.isOn { return }
        #endif
        if sync == nil { await connect() }
        if active { sync?.start() } else { sync?.stop() }
    }

    // MARK: connecting

    /// Builds SignIn, DeviceAPI and SyncEngine. Offline at launch uses the endpoints cached at the last sign-in.
    private func connect() async {
        let server = AppConfig.serverURL
        let found: SignIn?
        if let discovered = try? await SignIn.discover(server: server, tokens: tokens) {
            found = discovered
            OAuthEndpoints(discovered).cache()
        } else {
            found = OAuthEndpoints.cached?.signIn(server: server, tokens: tokens)
        }
        guard let signIn = found else { return }
        let api = DeviceAPI(baseURL: server, tokens: tokens, signIn: signIn, deviceName: { DeviceName.current() })
        self.signIn = signIn
        self.api = api
        sync = SyncEngine(api: api, store: store, deviceName: { DeviceName.current() })
        sync?.start()
    }

    private func disconnect() {
        sync?.stop()
        sync = nil
        api = nil
    }

    // MARK: sign in and out

    /// The first half of signing in: where the web authentication session goes, and what checks its answer.
    struct SignInAttempt {
        let signIn: SignIn
        let url: URL
        let verifier: PKCEVerifier
        let state: String
    }

    func beginSignIn() async throws -> SignInAttempt {
        let signIn = try await SignIn.discover(server: AppConfig.serverURL, tokens: tokens)
        OAuthEndpoints(signIn).cache()
        let (url, verifier, state) = signIn.authorizationURL()
        return SignInAttempt(signIn: signIn, url: url, verifier: verifier, state: state)
    }

    /// The second half, with the callback URL of the web authentication session.
    func finishSignIn(_ attempt: SignInAttempt, callback: URL) async throws {
        try await attempt.signIn.exchange(callback: callback, verifier: attempt.verifier, state: attempt.state)
        disconnect()
        await connect()
        session = .signedIn
    }

    func signOut() async {
        sync?.stop()
        await signIn?.signOut()
        try? store.reset()
        disconnect()
        signIn = nil
        session = .signedOut
    }

    /// The account is gone (deleted here or elsewhere): forget the library and the sign-in on this device.
    func forgetAccount() async {
        sync?.stop()
        try? store.reset()
        await api?.forgetSignIn()
        try? await tokens.clear()
        disconnect()
        signIn = nil
        session = .signedOut
    }

    // MARK: writes. The store changes only through catch-up (ios.md Sync).

    @discardableResult
    func edit(_ edits: [LibraryEdit]) async -> Bool {
        await write { (api) async throws(DeviceAPIError) in _ = try await api.editLibrary(edits) }
    }

    @discardableResult
    func trash(_ ids: [String]) async -> Bool {
        await write { (api) async throws(DeviceAPIError) in _ = try await api.trashRecipes(ids) }
    }

    @discardableResult
    func restore(_ ids: [String]) async -> Bool {
        await write { (api) async throws(DeviceAPIError) in _ = try await api.restoreRecipes(ids) }
    }

    /// Offline, nothing is sent or queued (sync rule 5); a refusal shows each problem's message.
    private func write(_ work: (DeviceAPI) async throws(DeviceAPIError) -> Void) async -> Bool {
        guard !isOffline else {
            alertMessage = String(localized: "Offline")
            return false
        }
        guard let api else { return false }
        do {
            try await work(api)
            return true
        } catch {
            switch error {
            case .refused(let problems):
                alertMessage = problems.map(\.message).joined(separator: "\n")
            case .offline:
                alertMessage = String(localized: "Offline")
            case .signedOut:
                disconnect()
                session = .signedOut
            case .accountDeleted:
                await forgetAccount()
            case .notFound:
                alertMessage = String(localized: "This recipe is gone.")
            case .changesNotReached, .server:
                alertMessage = String(localized: "The server didn't answer. Try again.")
            }
            return false
        }
    }
}

/// The OAuth endpoints found at the last sign-in, so a launch without network still has a SignIn to refresh with.
private struct OAuthEndpoints: Codable {
    var authorization: URL
    var token: URL
    var revocation: URL?
    var issuer: String?

    private static let defaultsKey = "oauthEndpoints"

    init(_ signIn: SignIn) {
        authorization = signIn.authorizationEndpoint
        token = signIn.tokenEndpoint
        revocation = signIn.revocationEndpoint
        issuer = signIn.issuer
    }

    static var cached: OAuthEndpoints? {
        UserDefaults.standard.data(forKey: defaultsKey).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func cache() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.defaultsKey) }
    }

    func signIn(server: URL, tokens: TokenStore) -> SignIn {
        SignIn(
            authorizationEndpoint: authorization, tokenEndpoint: token, revocationEndpoint: revocation, issuer: issuer,
            resource: server.appending(path: "mcp"), tokens: tokens)
    }
}
