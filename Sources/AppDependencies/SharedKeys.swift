import Foundation
import Models
import Sharing

// MARK: - Shared persistence keys
//
// Keys live in `AppDependencies` (not `Models`) because they reference
// `AppGroup.containerURL` for file-backed storage in the App Group container.
// These slices are read by the iOS app, widget, and watch — file storage
// goes through the App Group container so all three targets see the same data.
//
// Each slice is split by build configuration:
//   • DEBUG   — local App Group persistence (the `.dev` container, see
//     `AppGroup`). Survives relaunch, but stays purely on-device: dev builds
//     never round-trip through a real iCloud account. One exception:
//     `galleryRecords` is in-memory in DEBUG (seeded with a 44-creature dev
//     roster, resets each launch) so the gallery always opens onto a full set.
//   • RELEASE — the irreplaceable slices (`currentTank`, `hydrationLog`,
//     `galleryRecords`, `daysActive`, `lifetimeTanksStarted`) mirror to the
//     user's private CloudKit DB on top of local App Group persistence, so a
//     delete + reinstall recovers them. The single-value slices (`currentTank`,
//     `daysActive`, `lifetimeTanksStarted`) use `.cloudKitMirroredFileStorage`
//     (one blob record, last-write-wins). The append-collections (`hydrationLog`,
//     `galleryRecords`) use `.cloudKitElementMirroredFileStorage` (one record
//     per element) so two devices appending between syncs union instead of one
//     clobbering the other's entries. `currentLifetimeSteps` re-derives from
//     HealthKit and `iapEntitlements` from StoreKit, so those stay local.
//
// The split keeps the DEBUG path purely on-device (never the network) while
// RELEASE syncs. Key identifiers and data shapes match across branches, so
// reducers, views, and tests are agnostic to the strategy.

#if DEBUG
extension SharedReaderKey where Self == FileStorageKey<Tank?>.Default {

    /// DEBUG — local App Group persistence (`.dev` container); never CloudKit.
    public static var currentTank: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "currentTank.json")),
            default: nil
        ]
    }
}
#else
extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<Tank?>.Default {

    /// The active in-progress tank. `nil` until the user starts their first
    /// tank. File-backed in the App Group container (so widget + watch can
    /// read) and mirrored to the user's private CloudKit DB, so a delete +
    /// reinstall recovers it.
    public static var currentTank: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "currentTank.json"),
                recordName: "currentTank"
            ),
            default: nil
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == AppStorageKey<Int>.Default {

    /// DEBUG — local App Group persistence; never CloudKit.
    public static var currentLifetimeSteps: Self {
        Self[.appStorage("currentLifetimeSteps"), default: 0]
    }
}

extension SharedReaderKey where Self == FileStorageKey<Int>.Default {

    /// DEBUG — local App Group file; never CloudKit. File-backed (not
    /// appStorage) so the key type matches the RELEASE CloudKit variant and the
    /// `CloudSyncFeature` binding auto-isolates in tests.
    public static var lifetimeTanksStarted: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "lifetimeTanksStarted.json")),
            default: 0
        ]
    }
}
#else
extension SharedReaderKey where Self == AppStorageKey<Int>.Default {

    /// The user's most recently observed cumulative HealthKit step count.
    /// Updated by HealthSync on every `HKObserverQuery` tick. Per-tank delta
    /// is computed by the Tank feature as
    /// `currentLifetimeSteps - tank.tankStartStepsSnapshot`. Re-derives from
    /// HealthKit on reinstall, so this one never needs CloudKit.
    public static var currentLifetimeSteps: Self {
        Self[.appStorage("currentLifetimeSteps"), default: 0]
    }
}

extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<Int>.Default {

    /// Lifetime count of tanks the user has started. Incremented at
    /// tank-creation time (not tank-completion) so abandoning the app
    /// mid-tank-1 doesn't reset the ramp. Drives the ordinal-based budgets:
    /// 1st tank = 40k steps / 15 water logs, 2nd = 50k / 23, 3rd-and-onward =
    /// 60k / 30 — `ProgressionBudgets` owns those numbers and wins over this
    /// restatement of them. ProgressionFeature does NOT read this directly — it reads
    /// `tank.tankOrdinal` (snapshot copy on the active Tank). Only the
    /// tank-creation flow writes this counter. File-backed locally and mirrored
    /// to the user's private CloudKit DB so the difficulty ramp survives a
    /// delete + reinstall.
    public static var lifetimeTanksStarted: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "lifetimeTanksStarted.json"),
                recordName: "lifetimeTanksStarted"
            ),
            default: 0
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<[GalleryRecord]>.Default {

    /// DEBUG — in-memory; resets each launch. `AppLaunch.bootstrap()` seeds it
    /// with the 44-creature dev roster (`MockGalleryRepository.seed`) at launch
    /// — written, not defaulted, so every binding (the gallery repo + Tank's
    /// archive view) agrees and completing a tank extends the roster. Completed
    /// tanks show in-session but don't survive relaunch. Never CloudKit.
    public static var galleryRecords: Self {
        Self[.inMemory("galleryRecords"), default: []]
    }
}

extension SharedReaderKey where Self == FileStorageKey<Set<DayKey>>.Default {

    /// DEBUG — local App Group persistence; never CloudKit.
    public static var daysActive: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "daysActive.json")),
            default: []
        ]
    }
}
#else
extension SharedReaderKey where Self == CloudKitElementMirroredFileStorageKey<GalleryRecord>.Default {

    /// Lifetime gallery — every matured creature the user has raised, in
    /// archive order. Appended to when the active tank reaches its terminal
    /// segments on both bars (AND-gated; Tank's archive flow ships separately).
    /// File-backed in the App Group container (so widget + watch can mirror the
    /// roster) and synced to the user's private CloudKit DB **one record per
    /// creature** (`cloudKitElementMirroredFileStorage`), so a second device's
    /// archived creatures union with this one's instead of clobbering a shared
    /// blob. Append-only/immutable, so the union is exact.
    public static var galleryRecords: Self {
        Self[
            .cloudKitElementMirroredFileStorage(
                AppGroup.containerURL.appending(path: "galleryRecords.json"),
                collection: "galleryRecords"
            ),
            default: []
        ]
    }
}

extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<Set<DayKey>>.Default {

    /// Set of calendar days on which the user produced any tracked activity
    /// (a water log, or a HealthKit step delta). Drives the "Days active"
    /// pill in the Gallery lifetime-stats header. Writers (HealthSync +
    /// WaterLog) extend later — until then this stays empty in the live
    /// path, and the gallery shows `0` for the days-active count. Synced to
    /// the user's private CloudKit DB.
    public static var daysActive: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "daysActive.json"),
                recordName: "daysActive"
            ),
            default: []
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// DEBUG — local App Group persistence; never CloudKit.
    public static var soundEnabled: Self {
        Self[.appStorage("soundEnabled"), default: false]
    }
}
#else
extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// Whether the in-scene ambient soundscape plays. **Off by default** —
    /// audio is opt-in via the speaker toggle on the tank scene (Pixfin's
    /// "earn attention" principle: nothing auto-plays sound). App-group
    /// AppStorage so the preference is one value shared across surfaces.
    public static var soundEnabled: Self {
        Self[.appStorage("soundEnabled"), default: false]
    }
}
#endif

// Identical in both configs (no DEBUG/#else split): appearance is a
// device-local UI preference, not user progress, so it's plain AppStorage and
// never CloudKit-mirrored (it shouldn't cross the device boundary, and it
// re-derives to the harmless `.system` default on a fresh install).
extension SharedReaderKey where Self == AppStorageKey<AppearanceMode>.Default {

    /// The app-wide Light/Dark override, chosen in Settings. `.system` (the
    /// default) defers to the device Appearance; `.light` / `.dark` force a
    /// scheme app-wide via `.preferredColorScheme` at the window root. Stored
    /// as the enum's `String` raw value.
    public static var appearanceMode: Self {
        Self[.appStorage("appearanceMode"), default: .system]
    }
}

// Identical in both configs (no DEBUG/#else split), for the same reason
// `appearanceMode` is: a device-local UI marker, not user progress. It must NOT
// be CloudKit-mirrored - "have I read this changelog" is per-device by nature,
// and syncing it would silently mark a release read on a phone because it was
// opened on an iPad.
extension SharedReaderKey where Self == AppStorageKey<String>.Default {

    /// The newest changelog version the user has been shown, as a marketing
    /// version string ("2.2.0"); the What's New screen marks anything above it
    /// as new and Settings badges its row.
    ///
    /// The default is the empty string, meaning **never recorded**, and that is
    /// deliberately read as "nothing is new" rather than "everything is new".
    /// It is the state of a fresh install and of any build that predates this
    /// key, neither of which has *missed* anything, and a wrong guess in the
    /// other direction would put a "New" badge on all six releases at once.
    /// Settings records the current version the first time it loads, so the
    /// next release is the first thing that can be unseen.
    public static var lastSeenChangelogVersion: Self {
        Self[.appStorage("lastSeenChangelogVersion"), default: ""]
    }
}

// Identical in both configs (no DEBUG/#else split) and, unlike the progress
// slices, deliberately NEVER CloudKit-mirrored. A credit synced to a second
// device could be spent twice - one tank per device off a single $0.99 - and
// the artifact it becomes (`Tank.variantID`) is mirrored anyway, so the morph
// still reaches the user's other devices. StoreKit's own unfinished transaction
// is the durable record behind this; the slice is a local cache of it, the same
// relationship `iapEntitlements` has to `Transaction.currentEntitlements`.
extension SharedReaderKey where Self == FileStorageKey<PendingMorph?>.Default {

    /// A paid-for colour morph that has not yet been spent on a tank.
    ///
    /// Written by `MorphPurchaseService` on a successful purchase and on the
    /// launch reconcile; cleared by the tank-creation commit that spends it.
    /// File-backed rather than appStorage because `PendingMorph` is a Codable
    /// struct, in the App Group container to match the other slices.
    public static var pendingMorph: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "pendingMorph.json")),
            default: nil
        ]
    }
}

// `iapEntitlements` is a *cache of StoreKit's truth*, not primary progress: the
// launch reconcile re-derives it from `Transaction.currentEntitlements` every
// launch, so it never needs CloudKit (StoreKit restores purchases across
// devices on its own) and is identical in both configs.
extension SharedReaderKey where Self == FileStorageKey<Entitlement>.Default {

    /// The app-wide premium entitlement, written ONLY by `SubscriptionService`
    /// implementations (purchase / restore / refresh / renewal updates).
    /// Features read it to gate premium surfaces; none of them write it.
    /// File-backed (not appStorage) because `Entitlement` is a Codable struct,
    /// in the App Group container to match the other slices.
    public static var iapEntitlements: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "iapEntitlements.json")),
            default: .notSubscribed
        ]
    }
}

// Whether the launch entitlement reconcile has produced a definitive answer
// *this install*. `false` until the first `reconcileAtLaunch` resolves; Settings
// shows a neutral "Checking…" (instead of "Free") while it's false and the user
// isn't premium, so a fresh-install lifetime owner is never labelled Free during
// StoreKit's sync lag. Local in both configs and never CloudKit — like
// `iapEntitlements`, it's re-derived each install (it clears on delete, which is
// correct: a reinstall hasn't reconciled yet either).
extension SharedReaderKey where Self == FileStorageKey<Bool>.Default {

    public static var entitlementResolved: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "entitlementResolved.json")),
            default: false
        ]
    }
}

#if DEBUG
extension SharedReaderKey where Self == FileStorageKey<[HydrationEntry]>.Default {

    /// DEBUG — local App Group persistence; never CloudKit. The sole
    /// reader/writer is `HydrationRepositoryImpl`; callers go through the
    /// repository, not this key directly.
    public static var hydrationLog: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "hydration-log.json")),
            default: []
        ]
    }
}
#else
extension SharedReaderKey where Self == CloudKitElementMirroredFileStorageKey<HydrationEntry>.Default {

    /// Lifetime hydration log — the union of every water log across all tanks,
    /// and the single source of truth for water (the per-tank water bar derives
    /// from the entries logged at/after each tank's `startedAt`). Written at log
    /// time, never derived. `HydrationRepositoryImpl` is the sole reader/writer;
    /// callers go through that repository, not this key directly.
    ///
    /// File-backed in the App Group container (so the widget can read it) and
    /// mirrored to the user's private CloudKit DB **one record per log entry**
    /// (`cloudKitElementMirroredFileStorage`), so two devices logging water
    /// between syncs union their entries instead of one clobbering the other's.
    /// Deletes (the manage-logs screen) propagate as per-element record deletes.
    public static var hydrationLog: Self {
        Self[
            .cloudKitElementMirroredFileStorage(
                AppGroup.containerURL.appending(path: "hydration-log.json"),
                collection: "hydrationLog"
            ),
            default: []
        ]
    }
}
#endif
