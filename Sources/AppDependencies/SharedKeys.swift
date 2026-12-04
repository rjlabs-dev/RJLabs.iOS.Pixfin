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
//     `galleryRecords` is in-memory in DEBUG (seeded with a 54-creature dev
//     roster, resets each launch) so the gallery always opens onto a full set.
//   • RELEASE — the irreplaceable slices (`currentTank`, `galleryRecords`,
//     `tankMemories`, `daysActive`, `lifetimeTanksStarted`, `planStartedOn`) mirror to the
//     user's private CloudKit DB on top of local App Group persistence, so a
//     delete + reinstall recovers them. The single-value slices (`currentTank`,
//     `daysActive`, `lifetimeTanksStarted`, `planStartedOn`) use
//     `.cloudKitMirroredFileStorage` (one blob record, last-write-wins). The
//     append-collections (`galleryRecords`, `tankMemories`) use `.cloudKitElementMirroredFileStorage` (one record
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
    /// mid-tank-1 doesn't reset the ramp. Drives the ordinal-based steps budget:
    /// 1st tank = 40k steps, 2nd = 50k, 3rd-and-onward = 60k — `ProgressionBudgets`
    /// owns those numbers and wins over this restatement of them. ProgressionFeature does NOT read this directly — it reads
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
extension SharedReaderKey where Self == FileStorageKey<DayKey?>.Default {

    /// DEBUG - local App Group file; never CloudKit. File-backed so the key type
    /// matches the RELEASE CloudKit variant, like `lifetimeTanksStarted`.
    public static var planStartedOn: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "planStartedOn.json")),
            default: nil
        ]
    }
}
#else
extension SharedReaderKey where Self == CloudKitMirroredFileStorageKey<DayKey?>.Default {

    /// The day the reader's walking plan started: the first day the Progress tab measures
    /// the plan from. `nil` until the app seats it, once, when the launch restore has
    /// answered without bringing one back - so a new reader's is the day they saw their
    /// plan, an existing reader's is the first launch of the build that introduced it, and
    /// a reinstall gets its old one back rather than today. Nothing ever overwrites it.
    ///
    /// **A day, never a number.** The plan's goal on that day is worked out again from
    /// Health whenever it is asked (`WalkPlanHistory`), by the same arithmetic that set it,
    /// because the plan's numbers are read, shown and dropped - never stored. Mirrored to
    /// the user's private CloudKit DB so a delete + reinstall keeps the plan's history.
    public static var planStartedOn: Self {
        Self[
            .cloudKitMirroredFileStorage(
                AppGroup.containerURL.appending(path: "planStartedOn.json"),
                recordName: "planStartedOn"
            ),
            default: nil
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<[GalleryRecord]>.Default {

    /// DEBUG — in-memory; resets each launch. `AppLaunch.bootstrap()` seeds it
    /// with the 54-creature dev roster (`MockGalleryRepository.seed`) at launch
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

    /// Set of calendar days on which the user produced any tracked activity:
    /// a day the active tank's steps moved, or a day a tank was started (both
    /// recorded by `TankFeature`). Drives the "Days active" count on the Progress
    /// tab and the Gallery lifetime-stats header. Synced to the user's
    /// private CloudKit DB.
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

// Identical in both configs (no DEBUG/#else split): a device-local preference, never
// CloudKit-mirrored. A new device starts with the buddy silent, like the sound.
extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// Whether the diving buddy reads its lines aloud with the system's speech voice. **Off by
    /// default**, like the soundscape: nothing talks until the reader asks for it, from the
    /// buddy's own offer or Settings' Sound section.
    public static var diverVoiceEnabled: Self {
        Self[.appStorage("diverVoiceEnabled"), default: false]
    }
}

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

// Identical in both configs (no DEBUG/#else split): a device-local preference,
// like `appearanceMode` below, never CloudKit-mirrored.
extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// Whether the active tank draws the weather sky, chosen in Settings. **On by
    /// default**: the sky still needs location allowed and a loaded forecast, so this
    /// only lets a reader turn it off. Off, the tank keeps its original layout and reads
    /// no location at all.
    public static var weatherEnabled: Self {
        Self[.appStorage("weatherEnabled"), default: true]
    }
}

// Identical in both configs (no DEBUG/#else split): which half of the Gallery a
// reader last looked at is a device-local UI marker, like `appearanceMode`, never
// progress, so it is plain AppStorage and never CloudKit-mirrored.
extension SharedReaderKey where Self == AppStorageKey<GallerySegment>.Default {

    /// The Gallery tab's segment, Collection or Memories, as the reader last left it. Restored
    /// when the tab loads; stored as the enum's `String` raw value.
    public static var gallerySegment: Self {
        Self[.appStorage("gallerySegment"), default: .collection]
    }
}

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

// Identical in both configs (no DEBUG/#else split): today's walk is re-derived
// from Health every day, so these three are device-local bookkeeping about it
// rather than progress. None is CloudKit-mirrored - a walk and its goal are read
// from the steps of the device that shows them, and "the cheer already played
// today" is a fact about this screen, not about the user.
extension SharedReaderKey where Self == FileStorageKey<DailyWalk?>.Default {

    /// Today's walk as the tank last read it from Health: today's steps against the
    /// day's goal, for the day it was read on. `nil` until the tank has read one, and
    /// again once Health says steps cannot be read, so no surface draws a walk that
    /// can no longer move.
    ///
    /// Written only by the tank, and only when a read says something new: every write
    /// is a file save and a snapshot pushed to the widget and the watch. Persisted so a
    /// relaunch draws the walk read earlier that day at once, and so `WatchSyncFeature`
    /// can carry it to the glance surfaces, which cannot read Health themselves. A
    /// file rather than app storage because it is a struct, in the App Group container
    /// beside the other slices.
    public static var dailyWalk: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "dailyWalk.json")),
            default: nil
        ]
    }
}

extension SharedReaderKey where Self == AppStorageKey<Int>.Default {

    /// The daily walking goal the tank last worked out, in steps; `0` until it has
    /// worked one out. Written only by the tank, which reads it from the last week in
    /// Health (`DailyWalkGoal`). Read by the walk reminders, whose text states it and
    /// is fixed when they are queued - so this is what a reminder queued at launch,
    /// before the tank has read anything, says.
    public static var dailyWalkGoal: Self {
        Self[.appStorage("dailyWalkGoal"), default: 0]
    }

    /// The last day the met goal was cheered on screen, as `DayKey.compactValue`
    /// (`20260924`); `0` when it never has been. Persisted rather than held in the
    /// tank's state so a goal met while the app was closed is cheered once, on the
    /// first look at it that day, and not again on every relaunch after that.
    public static var dailyWalkCheeredDay: Self {
        Self[.appStorage("dailyWalkCheeredDay"), default: 0]
    }

    /// The day the diving buddy last began one of its demos (the camera, or a touch on the
    /// companion; a demo is never repeated, even one cut off), as `DayKey.compactValue`; 0 for none
    /// since 2026-11-30. The next touch demo waits for a later day, one demo a day at most.
    /// Persisted so the wait outlives a launch.
    public static var diverTapDemoDay: Self {
        Self[.appStorage("diverTapDemoDay"), default: 0]
    }

    /// The touches on the companion the reader knows, one bit each (`TankFeature.CreatureTouch`):
    /// shown by the diving buddy's demo of it (marked as the demo begins), or made by the reader
    /// before it came. A touch known is never demonstrated. Persisted so each demo is shown once.
    public static var diverCreatureTouchesKnown: Self {
        Self[.appStorage("diverCreatureTouchesKnown"), default: 0]
    }
}

// Identical in both configs (no DEBUG/#else split): the diving buddy's bookkeeping is
// about what this screen has shown, like the cheered day above, so neither is
// CloudKit-mirrored. A second device's buddy tells its own story from the start.
extension SharedReaderKey where Self == FileStorageKey<DiverLineHistory>.Default {

    /// What the diving buddy has said on its tank visits: how far its hello story has got,
    /// the lines each pool has used this round, and today's count of lines drawn by taps.
    /// Written by the tank each time the buddy picks a line, and read back for the next
    /// pick, so a relaunch neither restarts the story nor repeats a line early. A file
    /// rather than app storage because it is a struct.
    public static var diverLineHistory: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "diverLineHistory.json")),
            default: .fresh
        ]
    }
}

extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// Whether the diving buddy has told the reader that a tap on it says another line, or the
    /// reader found that out by tapping it. Said once, after its first hello on the tank the
    /// tour hands over to; persisted so a relaunch never says it again.
    public static var diverTapTipSaid: Self {
        Self[.appStorage("diverTapTipSaid"), default: false]
    }

    /// Whether the reader has answered the diving buddy's offer to read its lines aloud, the
    /// onboarding tour's step after the tap tip. Persisted so it is asked once.
    public static var diverVoiceOfferAnswered: Self {
        Self[.appStorage("diverVoiceOfferAnswered"), default: false]
    }

    /// Whether the reader has answered the diving buddy's sound offer, made once after the
    /// onboarding tour (until 2026-11-23 it was the tour's step after the tap tip, which is why a
    /// reader who answered it then is never asked again). Persisted so it is asked once.
    public static var diverSoundOfferAnswered: Self {
        Self[.appStorage("diverSoundOfferAnswered"), default: false]
    }

    /// Whether the diving buddy has shown the onboarding tour's demo, its step after the voice
    /// offer: the camera keeping a memory of the day (until 2026-11-30 the whole creature-tap
    /// demo, every touch and then the camera, which is why a reader who saw it then is owed none
    /// of the touch demos that now follow it on later days). Persisted so it is shown once.
    public static var diverCreatureTapDemoShown: Self {
        Self[.appStorage("diverCreatureTapDemoShown"), default: false]
    }

    /// Whether the diving buddy has said that Settings can switch the weather sky on, the tip
    /// after the onboarding tour for a reader who has it off. Persisted so it is said once.
    public static var diverWeatherTipSaid: Self {
        Self[.appStorage("diverWeatherTipSaid"), default: false]
    }

    /// Whether the diving buddy has said that Settings can set walk reminders, the tip after the
    /// onboarding tour for a reader with none on. Persisted so it is said once.
    public static var diverRemindersTipSaid: Self {
        Self[.appStorage("diverRemindersTipSaid"), default: false]
    }

    /// Whether the diving buddy has asked for an App Store rating, on its buttons: on the fourth
    /// tap in a row on a first tank past 15,000 steps, or else on that tank's completed screen.
    /// Set only once "Rate Pixfin" is tapped, so a request cut off by leaving the tank is asked
    /// again; never reset with a tank.
    public static var diverReviewOfferMade: Self {
        Self[.appStorage("diverReviewOfferMade"), default: false]
    }

    /// Whether a first tank's completed screen has said its rating request, after the
    /// congratulation and the tank's numbers. Set as the request is said, so a request cut off
    /// (another screen, the app quit) comes back on its own, with no second congratulation.
    public static var diverCompletionReviewOfferSaid: Self {
        Self[.appStorage("diverCompletionReviewOfferSaid"), default: false]
    }

    /// Whether the diving buddy has offered to share a second tank's completion, Share and
    /// Not now under its line. Set as the offer is said, so an offer cut off before it was
    /// answered is not made again; the talk-through around it still replays. Only a second tank
    /// is offered, so once per install; never reset with a tank.
    public static var diverShareOfferMade: Self {
        Self[.appStorage("diverShareOfferMade"), default: false]
    }
}

// Identical in both configs (no DEBUG/#else split): the tour's answers record one
// install's run through onboarding, not the user's progress, so they are never
// CloudKit-mirrored. A reinstall or a second device runs its own tour, and a restored
// answer would describe a tour the reader of that device never took.
extension SharedReaderKey where Self == FileStorageKey<OnboardingProfile>.Default {

    /// The reader's answers to the onboarding tour. Each question page writes its own
    /// field when its Continue is tapped; the pages after it, the plan and the paywall
    /// read them. Every field starts `nil`, which means "not asked".
    public static var onboardingProfile: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "onboardingProfile.json")),
            default: OnboardingProfile()
        ]
    }
}

// Identical in both configs (no DEBUG/#else split): a draft is one device's unfinished
// choice, never progress, so it is not CloudKit-mirrored.
extension SharedReaderKey where Self == FileStorageKey<NewTankDraft?>.Default {

    /// The tank the reader chose and named in the new-tank flow and that the hard paywall
    /// stopped at the naming confirm (`NewTankDraft`). `nil` until then, and again once any
    /// tank starts. Every paywall opens on it while it is here, and a purchase starts it.
    public static var newTankDraft: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "newTankDraft.json")),
            default: nil
        ]
    }
}

#if DEBUG
extension SharedReaderKey where Self == FileStorageKey<[TankMemory]>.Default {

    /// DEBUG - local App Group persistence; never CloudKit.
    public static var tankMemories: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "tankMemories.json")),
            default: []
        ]
    }
}
#else
extension SharedReaderKey where Self == CloudKitElementMirroredFileStorageKey<TankMemory>.Default {

    /// Every memory kept from every tank, in the order they were made (`TankMemory`): one per
    /// day per tank, metadata only. The photos are files beside it (`MemoryPhotoRepository`),
    /// with their own copy in iCloud. Memories are progress the reader cannot make again, so
    /// each one is mirrored to the private CloudKit DB as its own record, like the gallery: a
    /// reinstall gets them back, and two devices' memories union instead of one overwriting
    /// the other's.
    public static var tankMemories: Self {
        Self[
            .cloudKitElementMirroredFileStorage(
                AppGroup.containerURL.appending(path: "tankMemories.json"),
                collection: "tankMemories"
            ),
            default: []
        ]
    }
}
#endif

// `iapEntitlements` is a *cache of StoreKit's truth*, not primary progress: the
// launch reconcile re-derives it from `Transaction.currentEntitlements` every
// launch, so it never needs CloudKit (StoreKit restores purchases across
// devices on its own) and is identical in both configs.
extension SharedReaderKey where Self == FileStorageKey<Entitlement>.Default {

    /// The app-wide premium entitlement, written ONLY by `SubscriptionService`
    /// implementations (purchase / restore / refresh / renewal updates).
    /// Features read it - the hard paywall's gate and the `is_premium`
    /// analytics property; none of them write it, and nothing past the gate
    /// locks on it.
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
