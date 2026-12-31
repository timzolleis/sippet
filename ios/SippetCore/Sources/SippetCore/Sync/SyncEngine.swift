import Foundation
import Observation

public enum SyncState: Sendable, Hashable {
    case offline, catchingUp, live
}

/// sync rule 4: what others changed, for the banner. The app words it in the device's language:
/// "Claude hat Zupfkuchen überarbeitet", "Claude changed 4 recipes".
public struct ChangeNotice: Sendable, Hashable {
    /// The newest change it reports, so two notices about the same recipe still differ.
    public var seq: Int
    public var author: String
    /// In the order they were changed, each once. Empty: the library itself (tags, collections).
    public var recipeIds: [String]
    /// Every reported change revised its recipes, rather than adding, trashing or filing them.
    public var isRevision: Bool

    public init(seq: Int, author: String, recipeIds: [String], isRevision: Bool) {
        self.seq = seq
        self.author = author
        self.recipeIds = recipeIds
        self.isRevision = isRevision
    }

    /// The changes not made by this device (`ownDevice`) nor by the trash, by whoever changed last; nil when none.
    public init?(_ changes: [ChangeView], ownDevice: String) {
        let others = changes.filter { $0.by.kind != .trash && !($0.by.kind == .device && $0.by.name == ownDevice) }
        guard let newest = others.last else { return nil }
        let theirs = others.filter { $0.by.name == newest.by.name }
        var ids: [String] = []
        for id in theirs.flatMap(\.recipeIds) where !ids.contains(id) { ids.append(id) }
        self.init(seq: newest.seq, author: newest.by.name, recipeIds: ids, isRevision: theirs.allSatisfy { $0.kind == .recipeRevised })
    }
}

/// Opens the live socket; yields each `{"seq": n}`. Fails with `LiveError.tokenExpired` on close 4401 or a 401 upgrade.
public typealias LiveConnector = @Sendable () async throws -> AsyncThrowingStream<Int, any Error>

public enum LiveError: Error, Sendable { case tokenExpired, accountDeleted, closed }

/// Close codes of the live socket (device-api.md Live).
enum LiveCloseCode {
    static let tokenExpired = 4401
    static let accountDeleted = 4410
}

/// The real socket: `URLSessionWebSocketTask` with an Authorization header (device-api.md Live).
public func webSocketLive(api: DeviceAPI, session: URLSession = .shared) -> LiveConnector {
    {
        let request = try await api.liveURLRequest()
        let task = session.webSocketTask(with: request)
        task.resume()
        return AsyncThrowingStream { continuation in
            let reader = Task {
                do {
                    while true {
                        let message = try await task.receive()
                        guard case .string(let text) = message else { continue }
                        if let seq = try? JSONDecoder().decode([String: Int].self, from: Data(text.utf8))["seq"] { continuation.yield(seq) }
                    }
                } catch {
                    let status = (task.response as? HTTPURLResponse)?.statusCode
                    let code = task.closeCode.rawValue
                    if status == 410 || code == LiveCloseCode.accountDeleted {
                        continuation.finish(throwing: LiveError.accountDeleted)
                    } else {
                        continuation.finish(throwing: status == 401 || code == LiveCloseCode.tokenExpired ? LiveError.tokenExpired : error)
                    }
                }
            }
            let keepAlive = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(25))
                    try? await task.send(.string("ping"))
                }
            }
            continuation.onTermination = { _ in
                reader.cancel()
                keepAlive.cancel()
                task.cancel(with: .goingAway, reason: nil)
            }
        }
    }
}

@MainActor @Observable
public final class SyncEngine {
    public private(set) var state: SyncState = .offline
    public private(set) var lastNotice: ChangeNotice?
    /// Why this device is signed out; the app shows SignInScreen.
    public private(set) var signedOut: SignedOut?

    public enum SignedOut: Sendable, Hashable {
        /// The refresh failed: the library stays on the device until the cook signs in or out (account rule 8).
        case refreshFailed
        /// The cook deleted the account: the library and the sign-in are gone from this device too (account rule 9).
        case accountDeleted
    }

    @ObservationIgnored private let api: DeviceAPI
    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private let deviceName: @Sendable () -> String
    @ObservationIgnored private let connect: LiveConnector
    @ObservationIgnored private let maxDelay: Double
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private var catchUpTask: Task<Void, Never>?
    @ObservationIgnored private var newestKnown = 0

    /// `deviceName` tells this device's own changes from others' (no notice for them).
    public init(
        api: DeviceAPI, store: LibraryStore, deviceName: @escaping @Sendable () -> String,
        live: LiveConnector? = nil, session: URLSession = .shared, maxReconnectDelay: Double = 30
    ) {
        self.api = api
        self.store = store
        self.deviceName = deviceName
        self.connect = live ?? webSocketLive(api: api, session: session)
        self.maxDelay = maxReconnectDelay
    }

    /// Scene active: catch up, then listen.
    public func start() {
        guard runTask == nil else { return }
        signedOut = nil
        runTask = Task { await run() }
    }

    /// Scene in background: close the socket.
    public func stop() {
        runTask?.cancel()
        runTask = nil
        catchUpTask?.cancel()
        catchUpTask = nil
        state = .offline
    }

    /// One catch-up now (pull to refresh, after a write). Waits for it.
    public func catchUp() async throws(DeviceAPIError) {
        try await catchUpOnce()
    }

    // MARK: loop

    private func run() async {
        var delay = 1.0
        while !Task.isCancelled {
            do {
                state = .catchingUp
                try await catchUpOnce()
                let stream = try await connect()
                state = .live
                delay = 1
                for try await seq in stream { noticed(seq) }
                throw LiveError.closed
            } catch DeviceAPIError.signedOut {
                await signOutDetected(.refreshFailed)
                return
            } catch DeviceAPIError.accountDeleted, LiveError.accountDeleted {
                await signOutDetected(.accountDeleted)
                return
            } catch LiveError.tokenExpired {
                do { try await api.refreshTokens() } catch DeviceAPIError.signedOut {
                    await signOutDetected(.refreshFailed)
                    return
                } catch {}
            } catch is CancellationError {
                return
            } catch {
                state = .offline
                try? await Task.sleep(for: .seconds(delay))
                delay = min(delay * 2, maxDelay)
            }
        }
    }

    private func signOutDetected(_ reason: SignedOut) async {
        if reason == .accountDeleted {
            try? store.reset()
            await api.forgetSignIn()
        }
        signedOut = reason
        state = .offline
        runTask = nil
        catchUpTask?.cancel()
        catchUpTask = nil
    }

    /// A `{"seq": n}` message: catch up if n is newer. At most one catch-up runs; a newer n meanwhile makes it run again.
    func noticed(_ seq: Int) {
        newestKnown = max(newestKnown, seq)
        guard catchUpTask == nil, seq > (store.seq ?? 0) else { return }
        catchUpTask = Task {
            do {
                while (store.seq ?? 0) < newestKnown, !Task.isCancelled { try await catchUpOnce() }
            } catch DeviceAPIError.signedOut {
                await signOutDetected(.refreshFailed)
            } catch DeviceAPIError.accountDeleted {
                await signOutDetected(.accountDeleted)
            } catch {
                // the live loop notices a broken connection; the next start catches up again
                state = .offline
            }
            catchUpTask = nil
        }
    }

    // MARK: catch-up

    private func catchUpOnce() async throws(DeviceAPIError) {
        guard let seq = store.seq else {
            try await reload()
            return
        }
        let changes: ChangesAfter
        do {
            changes = try await api.listChangesAfter(seq)
        } catch DeviceAPIError.changesNotReached {
            try await reload()
            return
        }
        do { try store.apply(changes) } catch { throw .server }
        lastNoticeFrom(changes)
    }

    private func reload() async throws(DeviceAPIError) {
        let library = try await api.getLibrary()
        do { try store.replace(with: library) } catch { throw .server }
    }

    // MARK: notice (sync rule 4)

    private func lastNoticeFrom(_ changes: ChangesAfter) {
        if let notice = ChangeNotice(changes.changes, ownDevice: deviceName()) { lastNotice = notice }
    }
}
