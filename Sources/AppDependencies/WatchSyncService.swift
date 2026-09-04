import Dependencies
import Foundation
import Models
import Synchronization
import WidgetKit

#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

// MARK: - Events

/// Something the counterpart device did, surfaced to whichever reducer is
/// consuming `WatchSyncService.events()`.
public enum WatchSyncEvent: Sendable, Equatable {
    /// Watch side: the phone pushed a fresh gameplay snapshot.
    case snapshotReceived(WatchTankSnapshot)
    /// Phone side: the watch asked to log a glass of water.
    case logWaterRequested
    /// Phone side: the watch has no cached sprite for `key` and is asking for
    /// it. Sent when the wrist finds the sprite its snapshot calls for missing -
    /// after a watch reinstall, a cleared container, or a transfer that never
    /// arrived - none of which the phone can otherwise detect, since
    /// `CreatureSpriteOutbox` only records what it *sent*.
    case spriteRequested(key: String)
    /// Watch side: a growth-stage sprite arrived and is now in
    /// `CreatureSpriteCache`. Carries the key it was stored under so a view can
    /// tell whether the sprite it is waiting for is the one that landed.
    case spriteReceived(key: String)
    /// Either side: the counterpart's reachability changed.
    case reachabilityChanged(isReachable: Bool)
}

/// Outcome of a watch → phone log request.
public enum WatchLogDelivery: Sendable, Equatable {
    /// Sent live and acknowledged by the phone.
    case delivered
    /// Phone unreachable or the live send failed — handed to the guaranteed
    /// `transferUserInfo` queue, so it still reaches the phone (and grows the
    /// tank) once connectivity returns.
    case queued
}

// MARK: - Service

/// Two-way phone ⇄ watch bridge over `WCSession`.
///
/// Lives in `AppDependencies` because both the iOS app and the watch app drive
/// it. The phone is the source of truth: it `pushSnapshot`s the latest
/// `WatchTankSnapshot` (latest-state-wins via `updateApplicationContext`, which
/// the OS also delivers to a backgrounded watch + its complication), and the
/// watch `sendLogWater`s back — awaiting the phone's acknowledgement when
/// reachable, else queueing so an offline log still grows the tank later.
///
/// Reducers drive `activate` / `pushSnapshot` / `sendLogWater` through effects
/// and consume `events()`; tests swap in the `AppTesting` doubles. The live
/// impl degrades to a no-op where `WCSession` is unsupported (e.g. an iPad with
/// no paired watch, or the macOS host), so call sites never need to guard.
public protocol WatchSyncService: Sendable {
    /// Activate the underlying `WCSession`. Call once per launch on each device.
    func activate() async
    /// Phone → watch: publish the latest snapshot (latest delivery wins).
    func pushSnapshot(_ snapshot: WatchTankSnapshot) async
    /// Phone → watch: send the creature's current growth-stage sprite as PNG
    /// bytes, tagged with its `CreatureSpriteKey`. Queued and guaranteed rather
    /// than latest-wins: the watch does not carry the art catalog, so this is
    /// the only way the real creature ever reaches the wrist. Returns whether
    /// the transfer was accepted by the queue - the caller records the key only
    /// on `true`, so a rejected send is retried on the next change.
    func pushSprite(_ pngData: Data, key: String) async -> Bool
    /// Watch → phone: ask for the sprite named by `key`, because it is not in
    /// the local cache. Fire-and-forget - the phone answers with an ordinary
    /// `pushSprite`, so there is nothing to await.
    func requestSprite(key: String) async
    /// Watch → phone: request a water log. Awaits the phone's acknowledgement
    /// when reachable; otherwise (or on send failure) falls back to the
    /// guaranteed queue. The returned value says which path it took.
    func sendLogWater() async -> WatchLogDelivery
    /// A stream of inbound events from the counterpart device.
    func events() -> AsyncStream<WatchSyncEvent>
}

// MARK: - Snapshot store (shared with the complication)

/// The watch's local cache of the latest `WatchTankSnapshot`, written to the
/// App Group container on receipt so the watch app **and** its complication
/// (a separate extension process sharing the same container) render the same
/// state without re-requesting it. Only the receiving (watch) side writes it.
public enum WatchSnapshotStore {

    public static let url = AppGroup.containerURL.appending(path: "watch-snapshot.json")

    public static func load() -> WatchTankSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WatchTankSnapshot.self, from: data)
    }

    public static func save(_ snapshot: WatchTankSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}

// MARK: - Live implementation

/// `WCSession`-backed bridge. `@unchecked Sendable`: its only mutable state is
/// the set of stream continuations, guarded by a `Mutex`; `WCSession` itself is
/// thread-safe and its delegate callbacks arrive on a private queue, from which
/// we fan out to the continuations.
public final class WatchSyncServiceImpl: NSObject, WatchSyncService, @unchecked Sendable {

    /// Multiple `events()` callers are supported (e.g. the app reducer plus a
    /// future surface); each gets its own continuation, removed on teardown.
    private let continuations = Mutex<[UUID: AsyncStream<WatchSyncEvent>.Continuation]>([:])

    fileprivate static let snapshotKey = "snapshot"
    fileprivate static let spriteKeyMetadataKey = "spriteKey"
    fileprivate static let commandKey = "command"
    fileprivate static let logWaterCommand = "logWater"
    fileprivate static let requestSpriteCommand = "requestSprite"

    public override init() {
        super.init()
    }

    public func activate() async {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        #endif
    }

    public func pushSnapshot(_ snapshot: WatchTankSnapshot) async {
        #if canImport(WatchConnectivity)
        guard
            WCSession.isSupported(),
            let data = try? JSONEncoder().encode(snapshot)
        else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        // `updateApplicationContext` overwrites any pending context, so the
        // watch always wakes to the newest state — exactly the latest-wins
        // semantics a glance + complication want.
        try? session.updateApplicationContext([Self.snapshotKey: data])
        #endif
    }

    public func pushSprite(_ pngData: Data, key: String) async -> Bool {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return false }
        let session = WCSession.default
        guard session.activationState == .activated else { return false }
        // `transferFile` needs a file on disk, and it is the right channel here
        // rather than `updateApplicationContext`: that payload is capped around
        // 262 KB and a sprite runs 0.3 MB to 2 MB. File transfers are also
        // queued and survive the watch being unreachable, which suits an asset
        // the wrist cannot render without.
        let stagingURL = FileManager.default.temporaryDirectory
            .appending(path: "sprite-\(key)-\(UUID().uuidString).png")
        guard (try? pngData.write(to: stagingURL, options: [.atomic])) != nil else { return false }
        session.transferFile(stagingURL, metadata: [Self.spriteKeyMetadataKey: key])
        return true
        #else
        return false
        #endif
    }

    public func requestSprite(key: String) async {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let payload: [String: Any] = [
            Self.commandKey: Self.requestSpriteCommand,
            Self.spriteKeyMetadataKey: key,
        ]
        // Queue when unreachable rather than dropping: the whole point of the
        // request is that the wrist is stuck on a placeholder, and it stays
        // stuck until the phone hears about it.
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil, errorHandler: { _ in
                session.transferUserInfo(payload)
            })
        } else {
            session.transferUserInfo(payload)
        }
        #endif
    }

    public func sendLogWater() async -> WatchLogDelivery {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return .queued }
        let session = WCSession.default
        guard session.activationState == .activated else {
            return .queued
        }
        let payload: [String: Any] = [Self.commandKey: Self.logWaterCommand]
        guard session.isReachable else {
            session.transferUserInfo(payload)
            return .queued
        }
        // Bridge `sendMessage`'s reply/error callbacks into the async world so
        // we can await the phone's ack. Resume with `Void` (the reply body is
        // unused) to avoid ferrying a non-Sendable `[String: Any]` across the
        // continuation.
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                session.sendMessage(
                    payload,
                    replyHandler: { _ in continuation.resume() },
                    errorHandler: { continuation.resume(throwing: $0) }
                )
            }
            return .delivered
        } catch {
            // Live send failed mid-flight — fall back to the guaranteed queue
            // so the log is never dropped.
            session.transferUserInfo(payload)
            return .queued
        }
        #else
        return .queued
        #endif
    }

    public func events() -> AsyncStream<WatchSyncEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<WatchSyncEvent>.makeStream()
        continuations.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.continuations.withLock { _ = $0.removeValue(forKey: id) }
        }
        return stream
    }

    private func emit(_ event: WatchSyncEvent) {
        continuations.withLock { conts in
            for continuation in conts.values { continuation.yield(event) }
        }
    }

    #if canImport(WatchConnectivity)
    private func handleSnapshotPayload(_ payload: [String: Any]) {
        guard
            let data = payload[Self.snapshotKey] as? Data,
            let snapshot = try? JSONDecoder().decode(WatchTankSnapshot.self, from: data)
        else { return }
        // Persist on receipt so this device's complication reads the same
        // state even when the app isn't actively consuming the stream.
        WatchSnapshotStore.save(snapshot)
        // Refresh the watch complication now that fresh state has landed.
        WidgetCenter.shared.reloadAllTimelines()
        emit(.snapshotReceived(snapshot))
    }

    private func handleReceivedSprite(_ file: WCSessionFile) {
        guard
            let key = file.metadata?[Self.spriteKeyMetadataKey] as? String,
            // The inbox file is deleted as soon as this delegate call returns,
            // so read it here rather than handing the URL onward.
            let data = try? Data(contentsOf: file.fileURL)
        else { return }
        CreatureSpriteCache.save(pngData: data, key: key)
        // The complication draws from the same cache, so refresh it now that
        // the real creature is available to it.
        WidgetCenter.shared.reloadAllTimelines()
        emit(.spriteReceived(key: key))
    }

    private func handleCommandPayload(_ payload: [String: Any]) {
        switch payload[Self.commandKey] as? String {
        case Self.logWaterCommand:
            emit(.logWaterRequested)
        case Self.requestSpriteCommand:
            guard let key = payload[Self.spriteKeyMetadataKey] as? String else { return }
            emit(.spriteRequested(key: key))
        default:
            return
        }
    }
    #endif
}

#if canImport(WatchConnectivity)
extension WatchSyncServiceImpl: WCSessionDelegate {

    public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        emit(.reachabilityChanged(isReachable: session.isReachable))
    }

    public func sessionReachabilityDidChange(_ session: WCSession) {
        emit(.reachabilityChanged(isReachable: session.isReachable))
    }

    public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handleSnapshotPayload(applicationContext)
    }

    public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleCommandPayload(message)
    }

    public func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        handleCommandPayload(message)
        replyHandler([:])
    }

    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleCommandPayload(userInfo)
    }

    public func session(_ session: WCSession, didReceive file: WCSessionFile) {
        handleReceivedSprite(file)
    }

    public func session(
        _ session: WCSession,
        didFinish fileTransfer: WCSessionFileTransfer,
        error: Error?
    ) {
        // Clean up the staging copy either way; on a *retryable* failure also drop
        // the sent marker so the next snapshot change tries again rather than
        // assuming the watch has a sprite it never received.
        try? FileManager.default.removeItem(at: fileTransfer.file.fileURL)
        if let error, Self.isRetryable(error) { CreatureSpriteOutbox.clear() }
    }

    /// Whether a failed file transfer is worth attempting again.
    ///
    /// The four codes below describe the standing state of the device rather than a
    /// hiccup: no watch paired, no watch app, no counterpart, no session support. They
    /// will answer the same way on the next attempt and on every attempt after it, which
    /// for most users is *every* attempt there will ever be - the watch app is an
    /// optional companion, and nothing about logging water on the phone changes that.
    ///
    /// Clearing the marker for them turns each later gameplay change into another full
    /// round of work for a transfer that cannot land: decode the stage sprite, downscale
    /// it, write it to `tmp/`, hand it to `WCSession`, watch it refuse. A single dev
    /// session shows three attempts at one creature's first stage.
    ///
    /// Leaving the marker set costs nothing, because the phone is not the only party that
    /// can start a transfer. The watch asks for a sprite whenever the key its snapshot
    /// calls for is not in its cache - which is exactly the state a watch installed later
    /// wakes up in - so pairing or installing the app recovers the art without the phone
    /// having to guess when that happened.
    static func isRetryable(_ error: Error) -> Bool {
        // A non-`WCError` is something unrecognised, so assume it can pass.
        guard let code = (error as? WCError)?.code else { return true }
        switch code {
        case .deviceNotPaired, .watchAppNotInstalled, .companionAppNotInstalled, .sessionNotSupported:
            return false
        default:
            return true
        }
    }

    #if os(iOS)
    // Required on iOS so the session can hand off to a newly-paired watch.
    public func sessionDidBecomeInactive(_ session: WCSession) {}

    public func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
    #endif
}
#endif

// MARK: - No-op (test default + unsupported platforms)

/// The dependency `testValue`: a silent service so reducers under test never
/// touch `WCSession`. Richer doubles (recording sent payloads, asserting
/// not-called) live in `AppTesting`.
struct NoopWatchSyncService: WatchSyncService {
    func activate() async {}
    func pushSnapshot(_ snapshot: WatchTankSnapshot) async {}
    func pushSprite(_ pngData: Data, key: String) async -> Bool { false }
    func requestSprite(key: String) async {}
    func sendLogWater() async -> WatchLogDelivery { .queued }
    func events() -> AsyncStream<WatchSyncEvent> { AsyncStream { $0.finish() } }
}

extension DependencyValues {

    public var watchSyncService: any WatchSyncService & Sendable {
        get { self[WatchSyncServiceKey.self] }
        set { self[WatchSyncServiceKey.self] = newValue }
    }

    public enum WatchSyncServiceKey: DependencyKey {
        // No DEBUG/release split: WCSession must be the real impl to exercise
        // watch ⇄ phone sync on-device in dev builds (it degrades to a no-op
        // where WCSession is unsupported). Tests get the silent default below
        // or an explicit AppTesting double.
        public static let liveValue: any WatchSyncService & Sendable = WatchSyncServiceImpl()
        public static let testValue: any WatchSyncService & Sendable = NoopWatchSyncService()
    }
}
