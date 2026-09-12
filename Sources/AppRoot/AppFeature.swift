//
//  AppFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Analytics
import AppDependencies
import ComposableArchitecture
import Gallery
import HealthSync
import Paywall
import WhatsNew
import SharedUI
import Settings
import SwiftUI
import Tank

@Reducer
public struct AppFeature {

    @CasePathable
    public enum Tab: Hashable, Sendable {
        case tank
        case gallery
        case settings
    }

    @ObservableState
    public struct State: Equatable {
        var tank: TankNavigationStackFeature.State = .init()
        var gallery: GalleryListNavigationStackFeature.State = .init()
        var settings: SettingsFeature.State = .init()
        var healthSync: HealthSyncFeature.State = .init()
        var watchSync: WatchSyncFeature.State = .init()
        var cloudSync: CloudSyncFeature.State = .init()
        var selectedTab: Tab = .tank
        /// Tabs whose root view has already loaded and announced its own screen.
        ///
        /// A tab root announces itself from `.onLoad`, which fires on its first appearance.
        /// A switch to a tab for the *first* time therefore has two announcers - that
        /// `.onLoad` and `tabAppeared` - and shipped as a duplicate `$screen` pair 1ms apart
        /// on 2.1.2. Every later switch has only one, because `.onLoad` never fires again.
        ///
        /// Seeded with `.tank` because that is the tab on screen at launch, so its root has
        /// already announced by the time any switch can happen.
        var loadedTabs: Set<Tab> = [.tank]
        /// A CloudKit restore seated a tank this launch, so the tab's own `tank_viewed`
        /// reported no creature and owes a correction once the hydration log lands.
        ///
        /// Needed because neither restore action can trigger that correction alone.
        /// `restoredCurrentTank` is guarded on the tank being locally nil - which is exactly
        /// the condition that makes the launch report contextless - but it arrives before the
        /// hydration log, so the creature's stage would still read as newly hatched.
        /// `reconciledHydrationLog` has the right timing but fires on *every* launch, being a
        /// union rather than a restore, so keying off it alone would double-report for
        /// everyone. The flag is what pairs the right guard with the right moment.
        var restoredTankThisLaunch = false
        /// Guards `onLoad` to a single run per process. Both the app delegate's
        /// `.launch` (arms coordination on a UI-less background relaunch) and the
        /// view's `.onLoad` (foreground / post-onboarding) funnel through
        /// `onLoad`; this collapses the foreground double-call to one run.
        var didRunLaunch = false
        /// Whether the scene is active. Only a *return* to the foreground re-probes
        /// permission state (`.foregroundChanged`), so this remembers that the app was
        /// away: the launch's own inactive → active hop arrives with it already true
        /// and is deliberately not a return, since `.onLoad` has just run the probe.
        var isForeground = true
        /// The newest changelog version the reader has been shown. Read here to
        /// decide whether an update earned the auto-presented sheet, and written
        /// when it does; Settings owns the other half (its row badge, and the
        /// manual entry point).
        @Shared(.lastSeenChangelogVersion) var lastSeenChangelogVersion: String
        /// Whether the changelog is auto-presented over the tabs, and the
        /// boundary it marks against - snapshotted before the record advances,
        /// or the sheet would open with every marker already cleared. Same two
        /// fields, and the same order, as the Settings row's manual path.
        var whatsNewPresented = false
        var whatsNewSeenUpTo = ""

        public init() {}

        /// Presents the existing guided paywall modal over the Home tab.
        public mutating func presentGuidedPaywall(entryPoint: PaywallEntryPoint) {
            tank.presentGuidedPaywall(entryPoint: entryPoint)
        }
    }

    public enum Action: BindableAction {
        case binding(BindingAction<State>)
        case onLoad
        /// The app's UI actually appeared, as opposed to the process merely
        /// starting. Sent by `AppView` and forwarded straight to `.onLoad`.
        ///
        /// Distinct from `.onLoad` because that one is also dispatched by the
        /// app delegate, which runs on a **UI-less HealthKit background
        /// relaunch** of a terminated app. Auto-presenting there would set a
        /// flag nobody can see and record the changelog as read against it, so
        /// the update would be silently spent - the one failure mode a
        /// once-per-update prompt cannot afford.
        ///
        /// Sent alongside `.onLoad` rather than forwarding to it: this branch is
        /// a pure decision with no fan-out, and keeping it that way is what lets
        /// it be tested without standing up every launch dependency.
        case appScreenAppeared
        /// The changelog sheet opened by itself, carrying the version it was
        /// opened *from*.
        ///
        /// A follow-up action rather than analytics read off `.appScreenAppeared`,
        /// because the analytics closure runs before the base reducer: at that
        /// point the decision has not been taken and the recorded version has
        /// not moved, so nothing there can say whether a sheet appeared. Same
        /// reason `screenReappeared` exists on `SettingsFeature`.
        case whatsNewAutoPresented(from: String)
        /// The scene entered / left the foreground (`scenePhase == .active`), observed
        /// by the root view. App-level rather than per tab because the readers of
        /// permission state live on different tabs, and a tab that is not selected
        /// cannot be relied on to observe the phase for itself.
        case foregroundChanged(Bool)
        /// A tab became the visible one, so the screen it shows must announce itself again.
        ///
        /// Sent rather than derived, because the analytics closure runs *before* the base
        /// reducer: on the raw binding action `selectedTab` still holds the tab being left.
        /// Re-entering as its own action means the switch has already been applied by the
        /// time anything reads it, which is also what lets the payload be trusted.
        case tabAppeared(Tab)
        case tank(TankNavigationStackFeature.Action)
        case gallery(GalleryListNavigationStackFeature.Action)
        case settings(SettingsFeature.Action)
        case healthSync(HealthSyncFeature.Action)
        case watchSync(WatchSyncFeature.Action)
        case cloudSync(CloudSyncFeature.Action)
        case widgetConfigsLoaded([WidgetFamilyKind])
        case openURL(URL)
        case widgetOpened(WidgetFamilyKind)
        /// The user tapped one of Pixfin's notifications. Delivered by
        /// `NotificationPresenter`'s delegate callback, which is the only place
        /// iOS reports a tap at all.
        case notificationOpened(PushNotificationKind)
    }

    public init() {}

    @Dependency(\.subscriptionService) var subscriptionService
    @Dependency(\.morphPurchaseService) var morphPurchaseService
    @Dependency(\.widgetInfoService)   var widgetInfoService
    // Only for the encyclopedia's "use this look" hop: the Tank tab resolves
    // its own morph roster on load, and a user who launched onto the Gallery
    // tab has never triggered that - so the hop re-derives it rather than
    // trusting a possibly-empty array.
    @Dependency(\.variantRepository)   var variantRepository

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(\.tank, action: \.tank, TankNavigationStackFeature.init)
        Scope(\.gallery, action: \.gallery, GalleryListNavigationStackFeature.init)
        Scope(\.settings, action: \.settings, SettingsFeature.init)
        Scope(\.healthSync, action: \.healthSync, HealthSyncFeature.init)
        Scope(\.watchSync, action: \.watchSync, WatchSyncFeature.init)
        Scope(\.cloudSync, action: \.cloudSync, CloudSyncFeature.init)
        Reduce { state, action in
            switch action {

            case .appScreenAppeared:
                // A hotfix earns the Settings badge, not an interruption, so
                // this asks the stricter question than the badge does. And a
                // suppressed hotfix deliberately does NOT record: leaving the
                // version alone is what lets its entry keep badging, and what
                // makes the next feature release present *both* of them.
                guard Changelog.hasUnseenFeatureRelease(
                    since: state.lastSeenChangelogVersion
                ) else { return .none }

                // Snapshot, then record - the order the marker depends on.
                let openedFrom = state.lastSeenChangelogVersion
                state.whatsNewSeenUpTo = openedFrom
                state.$lastSeenChangelogVersion.withLock { $0 = Changelog.latestVersion }
                state.whatsNewPresented = true
                return .send(.whatsNewAutoPresented(from: openedFrom))

            case .whatsNewAutoPresented:
                // Reported, not acted on - see the analytics closure.
                return .none

            case .onLoad:
                // Idempotent: launch coordination runs once per process. The app
                // delegate's `.launch` arms it on every launch (including a
                // UI-less HealthKit background relaunch); the view's `.onLoad`
                // arms it on foreground / post-onboarding. The guard collapses
                // the foreground double-call to a single run.
                guard !state.didRunLaunch else { return .none }
                state.didRunLaunch = true
                return .merge(
                    .send(.healthSync(.start)),
                    .send(.watchSync(.start)),
                    .send(.cloudSync(.start)),
                    .run { [widgetInfoService] send in
                        await send(.widgetConfigsLoaded(widgetInfoService.installedFamilies()))
                    },
                    // Notification taps, for the lifetime of the process. The
                    // stream is created and buffered at type-load rather than
                    // here, because a tap is frequently what launched the app —
                    // so it is delivered before this subscription exists, and
                    // would otherwise be dropped exactly when it matters most.
                    .run { send in
                        for await kind in NotificationPresenter.openedNotifications {
                            await send(.notificationOpened(kind))
                        }
                    },
                    // Reconcile @Shared(.iapEntitlements) with StoreKit on
                    // launch — the service publishes the slice every feature
                    // gates on, and this first touch also starts its lifetime
                    // transaction-updates listener (renewals / refunds
                    // re-publish live). `reconcileAtLaunch` tolerates the
                    // fresh-install / new-Apple-ID window where StoreKit hasn't
                    // synced the account's purchases yet: it re-reads on a short
                    // backoff so a lifetime owner resolves here instead of only
                    // after the paywall's later read.
                    .run { [subscriptionService] _ in
                        await subscriptionService.reconcileAtLaunch()
                    },
                    // Morph transactions are deliberately left unfinished until
                    // a tank spends them, and `SubscriptionServiceImpl` no
                    // longer touches products it does not own - so this is the
                    // only thing that picks up an Ask-to-Buy approval, a
                    // purchase interrupted before its credit was written, or
                    // one replayed after a reinstall. There is exactly one
                    // `Transaction.updates` iterator in the app and it is not
                    // this; `Transaction.unfinished` is the "at any time"
                    // counterpart to that launch-only replay.
                    .run { [morphPurchaseService] _ in
                        await morphPurchaseService.reconcileUnfinished()
                    }
                )

            // Coming back from the Health app (or iOS Settings) is the only way a
            // permission changes while the process is alive, and nothing in the
            // system tells the app when it happens - so the return is the moment to
            // ask again. HealthSync re-probes steps access, which re-arms the step
            // observer and, through `healthAccessChanged`, takes down the tank's
            // connect prompt; Settings re-reads its three status rows, which cover
            // water-write and notifications as well. Edge-triggered on the
            // transition rather than on every activation, so the launch's own
            // inactive → active hop does not double the launch probe. A presented
            // Stats sheet is the tank's to refresh, off its own foreground signal.
            case let .foregroundChanged(isForeground):
                let returned = isForeground && !state.isForeground
                state.isForeground = isForeground
                guard returned else { return .none }
                return .merge(
                    .send(.healthSync(.refreshAccess)),
                    .send(.settings(.refreshStatus))
                )

            // Switching tabs reveals a screen, and nothing else announces it.
            //
            // A tab's root announces itself from `.onLoad`, which is `@State`-backed and so
            // fires once per view identity - and `TabView` keeps every tab alive, so only
            // the *first* visit to a tab ever announced it. Every later visit left
            // `$screen_name` reading whichever tab the user came from, which is how Settings
            // events came to arrive stamped `gallery` and `tank`.
            //
            // `BindingReducer()` is composed ahead of this, so `selectedTab` is already the
            // new tab here and the payload is the destination rather than the origin.
            case .binding(\.selectedTab):
                return .send(.tabAppeared(state.selectedTab))

            case let .tabAppeared(tab):
                // Recorded *after* the analytics closure has read it, which is what makes
                // the first-visit suppression below work without any ordering of its own.
                let firstVisit = state.loadedTabs.insert(tab).inserted
                // The tab's own view event re-fires alongside the screen, so the two count
                // the same thing. Left to itself, `$screen` counts tab visits while
                // `tank_viewed` and friends count app launches - `.onLoad` is `@State`-backed
                // and a tab view is never destroyed - and two denominators for one tab is a
                // trap, especially for `tank_viewed`, which every tank-tab rate divides by.
                //
                // Suppressed on a first visit for the same reason the screen is: the root's
                // own `.onLoad` is reporting it at this very moment.
                guard !firstVisit else { return .none }
                // Which destination came back is the stack's to decide, not this reducer's:
                // a tab keeps its navigation stack while it is away, so returning to one
                // mid-flow reveals a pushed screen rather than the root, and only the stack
                // can see which. `tabReappeared` on each stack routes it, the same walk
                // `revealedScreen` does for the `$screen` announced above.
                //
                // **Whether the pushed screen then re-reports itself is a per-stack answer,
                // and the two stacks give different ones.** The Gallery's destinations are
                // browse surfaces - a roster appearing again really is a roster appearing
                // again - so they re-report, and before that `screen: gallery_species_roster`
                // outran `gallery_species_roster_viewed` by exactly the tab switches. The
                // Tank's four are the steps of a linear funnel, where re-reporting a step
                // the user never left would inflate every rate measured against it, so that
                // stack announces the screen and stops. Settings has no screen-bearing
                // destinations, so it is always itself.
                switch tab {
                case .tank:     return .send(.tank(.tabReappeared))
                case .gallery:  return .send(.gallery(.tabReappeared))
                case .settings: return .send(.settings(.tabReappeared))
                }

            // Widget adoption: families fetched once on launch; the `.analytics`
            // modifier records `widget_active` from the result.
            case .widgetConfigsLoaded:
                return .none

            // Widget tap-through: a `.widgetURL` deep link opened the app. Parse
            // the family; if it's ours, surface the Home/Tank tab (where the
            // widget's content lives) and let `.analytics` record `widget_opened`.
            case let .openURL(url):
                guard let family = WidgetDeepLink.family(from: url) else { return .none }
                return .send(.widgetOpened(family))

            // A tapped notification is always about the tank — the milestone
            // push celebrates a completion, a reminder asks for a water log, and
            // both live on the Home tab. Surfacing it mirrors the widget
            // tap-through; `.analytics` records `push_opened`.
            case .notificationOpened:
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                // Guarded: a cold launch from the tap already starts on Tank and the freshly
                // loaded view announces itself, so an unguarded send would double-count it.
                return switched ? .send(.tabAppeared(.tank)) : .none

            case .widgetOpened:
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                return switched ? .send(.tabAppeared(.tank)) : .none

            // Gallery → Tank: "Raise this one next" on a browsed species.
            // Cross-tab routing is AppFeature's job - the Gallery only
            // announces the intent, because it cannot start a tank - while what
            // a pre-seeded flow looks like belongs to the Tank stack, so this
            // hands the species over and lets `openNewTankFlow` decide. Per the
            // parent-to-child rule that is a `mutating` helper, not a poke at
            // `state.tank.path`.
            //
            // The helper is a no-op while a tank is in flight (mid-tank
            // abandonment is forbidden), so the tab still switches and the user
            // lands on the tank they already have - which is the honest answer
            // to "raise this next" in that state.
            case let .gallery(.delegate(.raiseSpeciesRequested(species))):
                let switched = state.selectedTab != .tank
                let depthBefore = state.tank.path.count
                state.selectedTab = .tank
                state.tank.openNewTankFlow(preferredSpecies: species)
                // Only announce when the flow did *not* open. A freshly pushed picker
                // announces itself on its own load, so sending here as well would double
                // count it - but when the helper no-ops (a tank is already in flight) the
                // user lands on the tank they have, and nothing else would say so.
                let pushed = state.tank.path.count != depthBefore
                return switched && !pushed ? .send(.tabAppeared(.tank)) : .none

            // Gallery → Tank: "Use this look" on a browsed colour morph.
            //
            // Same shape as the raise hop above and for the same reasons: the
            // Gallery announces the intent because it cannot open the offer
            // sheet (Tank owns it, so a purchase outlives the screen that
            // started it), and what the Tank tab looks like on arrival belongs
            // to the Tank stack, so the helper decides.
            //
            // The helper is a no-op unless a tank of that species is still
            // running and can still draw the variety, so the tab switches
            // either way and the user lands on the tank they have - which is
            // the honest answer when the creature finished between the tap and
            // this line. Announced only when nothing opened, exactly as above:
            // a presented sheet announces itself.
            case let .gallery(.delegate(.wearMorphRequested(species, variantID))):
                let switched = state.selectedTab != .tank
                state.selectedTab = .tank
                let opened = state.tank.openMorphOffer(
                    species: species,
                    variantID: variantID,
                    using: variantRepository
                )
                return switched && !opened ? .send(.tabAppeared(.tank)) : .none

            // Tank → HealthSync: every water log mirrors to Apple Health via
            // the count-based write (HealthSync owns the canonical sample
            // size internally).
            case let .tank(.tank(.delegate(.waterLogged(entry)))):
                return .send(.healthSync(.waterLogged(entry)))

            // Tank-completion broadcast → refresh the Gallery's roster.
            //
            // This hook used to return `.none`, on the belief that the Gallery
            // "auto-mirrors via @Shared(.galleryRecords)". It does not: that
            // feature reads the slice through `galleryRepository` once and holds
            // the result, so nothing invalidated the snapshot and a creature
            // archived mid-session was missing from the grid - and from every
            // count `gallery_viewed` reported - until the app was relaunched. A
            // device log showed `records_count: 0` on every gallery open after a
            // tank had demonstrably archived.
            //
            // It belongs here rather than in either feature because it is a
            // cross-TAB signal and `AppFeature` is the only reducer that can see
            // both sides of it - the same shape as the HealthSync forwards above.
            // Asking on the completion rather than waiting for the user to arrive
            // is what keeps the Gallery's own arrival report honest: its counts
            // are read before its reload lands, so the roster has to already be
            // current by then.
            case .tank(.tank(.delegate(.tankCompleted))):
                return .send(.gallery(.gallery(.rosterRefreshRequested)))

            // New tank created → re-anchor HealthSync's step observer at the
            // new tank's startedAt so steps count per-tank (not the previous
            // tank's window).
            case .tank(.tank(.delegate(.tankStarted))):
                return .send(.healthSync(.reanchor))

            // CloudKit restored the active tank on a fresh install / new device.
            // It's seated *after* HealthSync's launch auth ran (when there was no
            // tank, so the observer stayed unarmed) — re-anchor now at the
            // restored tank's startedAt so steps count per-tank instead of
            // leaking the whole device-lifetime total.
            case .cloudSync(.restoredCurrentTank):
                state.restoredTankThisLaunch = true
                return .send(.healthSync(.reanchor))

            // CloudKit restored the hydration log. This is a *collection* fetch,
            // so it lands well after the single-record `currentTank` (seconds
            // later for a large log) — and, critically, writing @Shared(.hydrationLog)
            // directly fires no TankFeature action, so nothing re-derives the
            // creature's water-driven growth stage. Without this nudge the
            // SpriteKit creature stays frozen at whatever stage it had when the
            // tank was seated with an empty log (a stage-1 hatchling on reinstall),
            // even though the live-derived water bar + mood caption read correctly.
            // Re-run progression's launch coordination: `.start` re-syncs crossing
            // memory and runs the launch-completion reconcile, and the reducer's
            // post-action `pushSimulationInputs` re-pushes the now-correct water
            // segment so the sprite jumps to the restored stage. Forwarded straight
            // to `progression(.start)` (not `.onLoad`) to avoid re-emitting the
            // `screen(.tank)` analytics event on every restore. Restore-only —
            // `.reconciledHydrationLog` is dispatched solely from CloudSync's launch
            // restore, never from a normal in-app water log.
            case .cloudSync(.reconciledHydrationLog):
                guard state.restoredTankThisLaunch else {
                    return .send(.tank(.tank(.progression(.start))))
                }
                // Restore launch: the tank and its log are both in place now, so let the tab
                // re-report itself. Cleared as it is consumed - the correction is owed once.
                // Concatenated rather than merged so the re-report cannot land before the
                // progression re-sync it describes.
                state.restoredTankThisLaunch = false
                return .concatenate(
                    .send(.tank(.tank(.progression(.start)))),
                    .send(.tank(.tank(.cloudRestoreCompleted)))
                )

            // Watch → phone: a wrist water-log request runs the canonical
            // quick-add path (persist → progression → stage / completion →
            // HealthKit mirror), exactly like tapping "Log" on the phone —
            // tagged `.watch` so analytics can attribute wrist logs apart from
            // phone-screen taps.
            case .watchSync(.delegate(.logWaterRequested)):
                return .send(.tank(.tank(.quickAddWaterTapped(.watch))))

            // HealthSync → Tank: a new lifetime step count (HealthKit observer
            // tick, foreground or background) re-evaluates per-tank progression
            // so a steps-finish-last tank completes — and, when the app isn't
            // on-screen, fires the completion push. The per-tank delta + segment
            // math lives in ProgressionFeature, which reads the same @Shared
            // lifetime step counter HealthSync just wrote.
            case .healthSync(.delegate(.stepsUpdated)):
                return .send(.tank(.tank(.progression(.stepsChanged))))

            // HealthSync owns the steps-read probe; the two surfaces that have
            // something to say about it are fed from here rather than probing
            // again, so they cannot disagree with the observer or each other.
            //
            // The tank one is load-bearing rather than cosmetic: completion is
            // AND-gated on the steps bar, so with no access a tank can never
            // finish, and a bar pinned at 0 looks exactly like a tank whose owner
            // hasn't walked yet. Without the prompt that is silent and permanent.
            case let .healthSync(.delegate(.healthAccessChanged(canReadSteps))):
                state.tank.tank.reduce(canReadSteps: canReadSteps)
                state.settings.reduce(stepsAccessible: canReadSteps)
                return .none

            default:
                return .none
            }
        }
        .analytics { state, action in
            // `state.tank.tank.creatureContext` is what the user is coming back
            // TO, and both re-entry events below carry it: a widget tap and a
            // push tap are the same question asked of two surfaces - which
            // creature, how grown, in which scene - and the answer only means
            // something against the tank view event, which reports the identical
            // payload. The widget in particular draws the creature, its two bars
            // and a "Day N · stage" caption, so "does tap-through rise as the
            // creature nears mature" is the whole glanceable-joy question, and
            // `family` alone cannot answer it.
            //
            // Read inside each case rather than hoisted above the switch: this
            // closure runs for EVERY action in the app (every tab feature is
            // composed into this reducer), and the water segment behind the
            // stage is a filter over the lifetime hydration log. Hoisting it
            // would pay that scan on every action to serve two of them.
            switch action {
            // Fires only where the sheet actually opened: the reducer sends this
            // follow-up from the presenting branch alone, so it counts
            // interruptions rather than launches. `from_version` is the update
            // that earned it; the version moved *to* is the build itself, which
            // every event already carries.
            case let .whatsNewAutoPresented(fromVersion):
                return [.track(.init(
                    id: .whatsNewAutoPresented,
                    properties: [.fromVersion: .string(fromVersion)]
                ))]

            case let .widgetConfigsLoaded(families):
                guard !families.isEmpty else { return [] }
                // Adoption, not engagement: this is which families are
                // installed, so it takes no creature context.
                return [.track(.init(
                    id: .widgetActive,
                    properties: [
                        .widgetCount: .int(families.count),
                        .widgetFamilies: .string(
                            families.map(\.rawValue).sorted().joined(separator: ",")
                        ),
                    ]
                ))]

            case let .widgetOpened(family):
                var properties = state.tank.tank.creatureContext
                properties[.family] = .string(family.rawValue)
                return [.track(.init(id: .widgetOpened, properties: properties))]

            // Closes the re-engagement loop: `tank_completion_push_scheduled`
            // says a push went out, and this says it brought someone back.
            //
            // A milestone push lands on a completed tank, so its stage is
            // terminal by construction; the context earns its place on the
            // reminder half, where "do reminders get opened when the creature is
            // one log from advancing" is a real question.
            case let .notificationOpened(kind):
                var properties = state.tank.tank.creatureContext
                properties[.pushKind] = .string(kind.rawValue)
                return [.track(.init(id: .pushOpened, properties: properties))]

            // The revealed screen is the tab's own current one, not its root: a tab keeps
            // its navigation stack while it is away, so returning to one mid-flow reveals
            // the pushed picker or roster. Settings has no screen-bearing destinations - it
            // pushes legal documents, which announce nothing - so it is always itself.
            case let .tabAppeared(tab):
                // Silent on a tab's first appearance: its root is loading right now and
                // announces itself, so announcing here too would double count it. The set is
                // still pre-base at this point - the reducer inserts after this runs - so a
                // first visit reads as absent and every later one as present.
                guard state.loadedTabs.contains(tab) else { return [] }
                let screen: AnalyticsScreen = switch tab {
                case .tank:     state.tank.currentScreen
                case .gallery:  state.gallery.currentScreen
                case .settings: .settings
                }
                return [.screen(screen)]

            default:
                return []
            }
        }
    }
}

public struct AppView: View {

    @Bindable var store: StoreOf<AppFeature>

    /// Forwarded as `.foregroundChanged` so a return from the Health app (or iOS
    /// Settings) re-probes permission state - the root is the one view that is
    /// always on screen, whichever tab the user left from.
    @Environment(\.scenePhase) private var scenePhase

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        TabView(selection: $store.selectedTab) {
            TankNavigationStack(
                store: store.scope(\.tank, action: \.tank)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Tank", bundle: .module)
                } icon: {
                    Image(systemName: "fish")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.tank)
            }
            .tag(AppFeature.Tab.tank)

            GalleryListNavigationStack(
                store: store.scope(\.gallery, action: \.gallery)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Gallery", bundle: .module)
                } icon: {
                    Image(systemName: "square.grid.2x2")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.gallery)
            }
            .tag(AppFeature.Tab.gallery)

            SettingsView(
                store: store.scope(\.settings, action: \.settings)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Settings", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape")
                }
                .accessibilityIdentifier(AccessibilityID.Tab.settings)
            }
            .tag(AppFeature.Tab.settings)
        }
        // Over the tabs rather than inside one: it is not about the tank, the
        // gallery or settings, and it has to be able to open whichever tab the
        // user was last on.
        .sheet(isPresented: $store.whatsNewPresented) {
            NavigationStack {
                WhatsNewView(seenUpTo: store.whatsNewSeenUpTo)
                    // The screen itself carries no close affordance - pushed
                    // from Settings it gets the system back chevron, and a
                    // second exit beside that is the two-back-buttons trap. So
                    // the sheet presenter supplies one, which is where the
                    // convention puts it.
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { store.whatsNewPresented = false }
                                .accessibilityIdentifier(AccessibilityID.WhatsNew.close)
                        }
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            store.send(.foregroundChanged(phase == .active))
        }
        .onLoad {
            store.send(.onLoad)
            // Separate from `.onLoad`, which the app delegate also dispatches on
            // a UI-less background relaunch. Only this one means a screen exists
            // to present the changelog on.
            store.send(.appScreenAppeared)
        }
    }
}
