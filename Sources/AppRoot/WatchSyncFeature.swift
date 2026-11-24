import AppDependencies
import Combine
import ComposableArchitecture
import Foundation
import Models
// `WatchTankSnapshot.creature`, the stage both glance surfaces draw.
import Progression
// `Species.uiImage(.stage(_:))` for the sprite the watch cannot bundle, and
// `UIImage.pngData()` to put it on the wire.
import SharedUI
import UIKit
import WidgetKit

/// Phone-side WCSession coordinator. No UI surface — `AppFeature` mounts it for
/// the app's lifetime, mirroring `HealthSyncFeature`.
///
/// The phone is the source of truth, so this feature:
///  1. Activates the `WCSession` on launch.
///  2. Builds a `WatchTankSnapshot` whenever **any** synced slice changes —
///     `currentTank` (stage advances, renames, new tanks), the gallery
///     roster, days-active, lifetime steps and today's walk - by observing each
///     `@Shared` value's publisher, and fans it to both glance surfaces: the
///     watch (over WCSession) and the iOS home-screen widget (App Group file +
///     WidgetKit reload — see `distribute`). `Shared.publisher` prepends the
///     current value on subscribe, so this also fires a launch refresh; the
///     bursts coalesce (`updateApplicationContext` keeps only the latest, and
///     WidgetKit coalesces reloads).
///  3. Re-pushes current state when the session activates or the watch
///     reconnects (`reachabilityChanged`) — the launch push in (2) can race
///     `WCSession` activation and be dropped, so this is what guarantees a
///     freshly launched phone resyncs the wrist (e.g. clears a stale tank).
@Reducer
public struct WatchSyncFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        @Shared(.daysActive) var daysActive: Set<DayKey>
        @Shared var currentLifetimeSteps: Int
        /// Today's walk as the tank last read it. The tank is its one writer; this only
        /// carries it to the glance surfaces, which cannot read Health themselves.
        @Shared var dailyWalk: DailyWalk?
        @SharedReader(.weatherEnabled) var weatherEnabled: Bool

        public init(
            currentLifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            dailyWalk: Shared<DailyWalk?> = Shared(wrappedValue: nil, .dailyWalk)
        ) {
            self._currentLifetimeSteps = currentLifetimeSteps
            self._dailyWalk = dailyWalk
        }
    }

    public enum Action: Sendable {
        case start
        /// The real activation/observation work, dispatched a beat after `start`
        /// so the WCSession + WidgetCenter calls land *after* the launch-critical
        /// window (see `.start`).
        case beginSync
        case sharedStateChanged
        case widgetWeatherPreferenceChanged
        case watchEvent(WatchSyncEvent)
    }

    @Dependency(\.watchSyncService) var watchSyncService
    @Dependency(\.applicationStateService) var applicationStateService
    @Dependency(\.date.now) var now
    @Dependency(\.continuousClock) var clock

    private enum CancelID { case deferredStart, events, observation }

    /// Fan the freshly-built projection to every glance surface from one place:
    /// the watch (over WCSession) and the iOS home-screen widget (cache the
    /// snapshot to the App Group file the widget reads, then ask WidgetKit to
    /// re-render). A single gameplay change updates both from the same
    /// `WatchTankSnapshot`, so they can't drift. The file write runs off the
    /// main thread inside the effect. The file is written every time, but in the
    /// background the reload is asked for only as `WidgetReloadThrottle` allows,
    /// since those reloads come out of the widget's daily budget.
    private func distribute(_ snapshot: WatchTankSnapshot) -> Effect<Action> {
        .run { [watchSyncService, applicationStateService, now] _ in
            WidgetSnapshotStore.save(snapshot)
            let isBackground = await applicationStateService.isBackground()
            if Self.widgetReloads.withValue({ $0.shouldReload(snapshot, isBackground: isBackground, now: now) }) {
                WidgetCenter.shared.reloadAllTimelines()
            }
            await watchSyncService.pushSnapshot(snapshot)
            // Sprite work runs last, after both glance surfaces already have
            // the fresh snapshot: it decodes and re-encodes a PNG, and the
            // numbers are what change on nearly every distribution while the
            // creature's appearance changes only on a stage advance.
            if Self.cacheSpriteForWidget(snapshot) {
                // The widget draws from the cache, so it needs a second reload
                // once a *new* sprite lands. Only on an actual change, which is
                // why this is gated rather than folded into the reload above.
                WidgetCenter.shared.reloadAllTimelines()
            }
            await Self.pushSpriteIfChanged(snapshot, using: watchSyncService)
        }
        // Deliberately NOT `.cancellable(cancelInFlight:)`, though latest-wins is the right
        // semantics here and would collapse the overlapping distributions around launch.
        // A `.run` body only stops at a cancellation-aware suspension point, and neither
        // the service calls nor the PNG encodes are one - so whether an overtaken
        // distribution is actually cut short comes down to scheduling. That makes it a
        // best-effort saving that also makes "both distributions push the snapshot"
        // nondeterministic, which is a poor trade for a test suite to carry.
        //
        // What the duplication costs, now that the sprite transfer itself is claimed:
        // `cacheSpriteForWidget` re-encodes the same PNG to the same bytes under the same
        // key. Wasted work bounded by how many distributions overlap, with an idempotent
        // result - worth fixing with a claim of its own if it ever shows up in a trace,
        // not worth trading determinism for.
    }

    /// The process's record of widget reloads, shared by every distribution: the budget
    /// it rations is the widget's, not any one store's.
    private static let widgetReloads = LockIsolated(WidgetReloadThrottle())

    /// Cache the creature's current sprite for the home-screen widget, which
    /// does not ship the art catalog.
    ///
    /// The widget extension deliberately does not link `CreatureArt`: Xcode
    /// copies an SPM resource bundle into every product that links its target,
    /// so a widget that could resolve sprites itself would carry a second ~93 MB
    /// copy of the catalog inside the app. It reads this instead.
    ///
    /// This is a *local* App Group write, the same container the widget already
    /// reads `WidgetSnapshotStore` from - so it introduces no new failure mode:
    /// a widget that cannot see this write cannot see its snapshot either, and
    /// would be rendering stale state regardless.
    ///
    /// Returns whether a new sprite was written, so the caller only asks
    /// WidgetKit for a second reload when there is something new to draw.
    @discardableResult
    private static func cacheSpriteForWidget(_ snapshot: WatchTankSnapshot) -> Bool {
        guard let creature = snapshot.creature else { return false }
        let key = CreatureSpriteKey.make(
            species: creature.species,
            stage: creature.stage,
            variantID: creature.variantID
        )
        guard CreatureSpriteCache.cachedKey() != key else { return false }
        guard
            let art = creature.species.uiImage(.stage(creature.stage), variant: creature.variantID),
            let png = CreatureSpriteTransfer.encode(art, maxDimension: CreatureSpriteTransfer.widgetMaxDimension)
        else { return false }
        CreatureSpriteCache.save(pngData: png, key: key)
        return true
    }

    /// Send the creature's growth-stage sprite to the watch, but only when it
    /// is not the one already sent.
    ///
    /// The watch does not link the art catalog - one compiled copy is 93 MB
    /// against a 75 MB ceiling for a watchOS variant - so this transfer is the
    /// only route by which the real creature reaches the wrist. It is
    /// deliberately not part of the snapshot: `distribute` runs on every step
    /// delivery, while the sprite changes only on a stage advance or a new
    /// tank, and a sprite is several thousand times the size of the snapshot
    /// JSON.
    ///
    /// The key is recorded only once the queue accepts the transfer, and
    /// `WatchSyncServiceImpl` clears it again if the transfer later fails *for a reason
    /// that could go the other way next time*, so a dropped send is retried on the next
    /// gameplay change rather than leaving the wrist on a placeholder until the next stage.
    ///
    /// The claim is taken before the encode and released in a `defer`, because reading the
    /// marker and writing it sit either side of a suspension point and this method runs
    /// concurrently with itself: several distributions land within a moment of each other
    /// around launch, and without the claim each read `nil` and each queued the same
    /// sprite. `CreatureSpriteOutbox.beginSend` carries the measurement.
    ///
    /// The bytes are produced by `CreatureSpriteTransfer`, which downscales to
    /// ~200 px before encoding. That is a transport decision, not an art one:
    /// the shipped catalog is untouched and every iOS surface still draws the
    /// full-resolution asset, but the wrist renders this in a 54 pt frame and a
    /// megabyte-scale `transferFile` can sit queued for minutes on battery.
    private static func pushSpriteIfChanged(
        _ snapshot: WatchTankSnapshot,
        using service: any WatchSyncService
    ) async {
        guard let creature = snapshot.creature else { return }
        let key = CreatureSpriteKey.make(
            species: creature.species,
            stage: creature.stage,
            variantID: creature.variantID
        )
        guard CreatureSpriteOutbox.beginSend(key: key) else { return }

        // Released whichever way this returns, including an unwind from cancellation -
        // a leaked claim would silence that key until the creature's next stage.
        var sent = false
        defer { CreatureSpriteOutbox.endSend(key: key, sent: sent) }

        guard
            let art = creature.species.uiImage(.stage(creature.stage), variant: creature.variantID),
            let png = CreatureSpriteTransfer.encode(art, maxDimension: CreatureSpriteTransfer.watchMaxDimension)
        else { return }
        sent = await service.pushSprite(png, key: key)
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                // Defer every WCSession + WidgetCenter call past the launch-
                // critical window. On a real device WCSession.activate() does a
                // synchronous WatchConnectivity XPC handshake with `wcd`; run
                // during app launch it stalls the main run loop and strands the
                // main-actor cooperative executor's suspended continuations —
                // every TCA .run effect armed at launch (creature animation,
                // ambient audio, progression) never resumes, so the tank renders
                // frozen and silent and taps do nothing. The simulator no-ops
                // activate() (no paired-watch daemon), which is exactly why this
                // only ever reproduced on device / TestFlight, never in DEBUG.
                // Waiting a beat lets the launch run loop settle before the
                // handshake runs; the watch resync is best-effort and the
                // `reachabilityChanged` re-push below covers the later first
                // snapshot. The delay is tunable — long enough to clear launch,
                // short enough that the wrist syncs promptly.
                return .run { [clock] send in
                    try? await clock.sleep(for: .seconds(2))
                    await send(.beginSync)
                }
                .cancellable(id: CancelID.deferredStart, cancelInFlight: true)

            case .beginSync:
                return .merge(
                    .run { [watchSyncService] _ in await watchSyncService.activate() },
                    .run { [watchSyncService] send in
                        for await event in watchSyncService.events() {
                            await send(.watchEvent(event))
                        }
                    }
                    .cancellable(id: CancelID.events, cancelInFlight: true),
                    // A step delivery distributes twice - the count, then the walk the tank
                    // reads off it - which costs little: the WCSession context keeps only
                    // the latest snapshot and WidgetKit coalesces the reloads, the same two
                    // facts the launch burst in the type's note relies on.
                    .publisher { [
                        tank = state.$currentTank,
                        gallery = state.$galleryRecords,
                        days = state.$daysActive,
                        steps = state.$currentLifetimeSteps,
                        walk = state.$dailyWalk,
                        weather = state.$weatherEnabled
                    ] in
                        Publishers.MergeMany([
                            tank.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            gallery.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            days.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            steps.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            walk.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            weather.publisher.removeDuplicates()
                                .map { _ in Action.widgetWeatherPreferenceChanged }.eraseToAnyPublisher(),
                        ])
                    }
                    .cancellable(id: CancelID.observation, cancelInFlight: true)
                )

            case .sharedStateChanged:
                return distribute(state.makeSnapshot(now: now))

            case .widgetWeatherPreferenceChanged:
                guard WidgetSnapshotStore.updateWeatherEnabled(state.weatherEnabled) else { return .none }
                return .run { _ in WidgetCenter.shared.reloadAllTimelines() }

            case .watchEvent(.reachabilityChanged):
                // Activation (or a watch reconnect) just completed — re-push
                // current state. The publisher's initial push on `.start` can
                // fire before the `WCSession` finishes activating and get
                // dropped by the activation guard, which would otherwise strand
                // the watch on a stale tank: after the phone relaunches with a
                // fresh (or empty) tank, nothing reaches the wrist until the
                // next progress event pushes again.
                return distribute(state.makeSnapshot(now: now))

            case .watchEvent(.spriteRequested):
                // The wrist is missing the sprite its snapshot calls for, which
                // the outbox marker cannot detect on its own - it records what
                // was sent, not what arrived, so a watch reinstall leaves the
                // phone convinced the art is already there and the placeholder
                // would stand until the next stage advance, days away on a
                // steady-state tank. Clearing the marker makes the push below
                // re-send. The requested key is deliberately ignored: what the
                // wrist needs is whatever the *current* snapshot calls for, and
                // a request for a stage that has since advanced should not send
                // stale art.
                CreatureSpriteOutbox.clear()
                return distribute(state.makeSnapshot(now: now))

            case .watchEvent(.snapshotReceived), .watchEvent(.spriteReceived):
                // The phone sends both; it never consumes either.
                return .none
            }
        }
    }
}

extension WatchSyncFeature.State {

    /// Build the watch projection from the current synced slices. The day
    /// counter and today's walk are projected by the shared `WatchTankSnapshot.make`
    /// factory (also used by both glance timeline providers) so the surfaces never
    /// drift, and all of them derive the steps bar and the creature's stage from the
    /// embedded tank and step count through the same rules the phone uses.
    func makeSnapshot(now: Date) -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: currentTank,
            currentLifetimeSteps: currentLifetimeSteps,
            dailyWalk: dailyWalk,
            // A completed tank's archived total, so its count stops where it finished.
            completedTankSteps: currentTank.flatMap { tank in
                galleryRecords.first { $0.tankID == tank.id }?.totalSteps
            },
            creaturesRaised: galleryRecords.count,
            daysActive: daysActive.count,
            now: now
        )
    }
}
