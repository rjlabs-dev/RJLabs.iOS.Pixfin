//
//  RootFeature.swift
//  Pixfin
//
//  Created by Rokas on 27/04/2026.
//

import Analytics
import AppDependencies
import AppRoot
import Combine
import ComposableArchitecture
import Foundation
import GlanceShowcase
import Models
import Onboarding
import Paywall
import SharedUI
import SwiftUI

@Reducer
public struct RootFeature {

    @Reducer
    public enum Screen {
        case onboarding(OnboardingFeature)
        case app(AppFeature)
    }

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.appStorage("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = false
        /// The user's app-wide Light/Dark override (Settings → Appearance),
        /// shared through the `.appearanceMode` key. `RootView` reads it to drive
        /// `.preferredColorScheme` at the window root, so a change in Settings
        /// re-tints every surface live. `.system` (the default) follows the
        /// device Appearance.
        @Shared(.appearanceMode) public var appearanceMode: AppearanceMode
        public var screen: Screen.State
        @Shared(.iapEntitlements) var entitlement: Entitlement
        @Shared(.entitlementResolved) var entitlementResolved: Bool
        /// Read for the Home Screen gift, which waits for the free tanks to be done.
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        @Presents var onboardingGift: PaywallFeature.State?
        /// Kept until StoreKit has answered the subscription check.
        var pendingHomeScreenGift = false
        /// The bubble curtain of the tour's hand-off to the companion's tank, drawn over the
        /// whole app (`RootView`) while it is set. The tour finishes under it once it covers the
        /// screen, and it keeps streaming over the tank until the tank has settled, then rises
        /// clear and is dropped.
        var handOffCurtain: BubbleCurtain.Run?

        public init() {
            #if DEBUG
            // An App Store screenshot of a page deep in the tour opens the tour on that page,
            // over the answers its seed wrote (`UITestLaunchValue.onboardingPage`).
            if !_hasSeenOnboarding.wrappedValue,
               UITestLaunchArgument.uiTestRun.isEnabled,
               let page = UITestLaunchValue.onboardingPage.stringValue,
               let tour = OnboardingFeature.State(openingOn: page) {
                self.screen = .onboarding(tour)
                return
            }
            #endif
            self.screen = _hasSeenOnboarding.wrappedValue
                ? .app(.init())
                : .onboarding(.init())
        }
    }

    public enum Action {
        case launch
        case screen(Screen.Action)
        case openURL(URL)
        case homeScreenGiftRequested
        case giftShortcutVisibilityChanged(Bool)
        case onboardingGift(PresentationAction<PaywallFeature.Action>)
        /// The launch entitlement reconcile has answered: StoreKit's record is in
        /// `@Shared(.iapEntitlements)`, and `@Shared(.entitlementResolved)` says so.
        case entitlementReconciled(startedAt: ContinuousClock.Instant)
        /// The tank is on screen with its sky settled (`TankSettledPreferenceKey`): the
        /// hand-off curtain may let go of it.
        case handOffTankSettled
        /// The hand-off curtain lets go: the tank has settled, or it has been held as long as
        /// it ever is (`handOffCurtainLongestHold`).
        case handOffCurtainReleased
        /// The released curtain has risen clear over the top.
        case handOffCurtainCleared
    }

    /// How long the hand-off curtain waits once the tank has settled, so the frame that drew
    /// the settled tank is up before the bubbles start leaving.
    static let handOffSettleBeat: Duration = .milliseconds(200)
    /// The longest the hand-off curtain is held over the tank once it covers the screen, so a
    /// slow forecast never keeps the reader under bubbles.
    static let handOffCurtainLongestHold: Duration = .seconds(4)

    enum CancelID { case handOffRelease }

    @Dependency(\.subscriptionService) var subscriptionService
    @Dependency(\.analyticsService) var analyticsService
    @Dependency(\.homeScreenQuickActionService) var homeScreenQuickActionService
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    public var body: some ReducerOf<Self> {
        core
            .ifLet(\.$onboardingGift, action: \.onboardingGift) { PaywallFeature() }
            .analytics { _, action in
                switch action {
                case .launch:
                    return [.track(.init(id: .subscriptionCheckStarted,
                                         properties: Self.subscriptionCheckProperties()))]
                case let .entitlementReconciled(startedAt):
                    return [.track(.init(id: .subscriptionCheckDelivered,
                                         properties: Self.subscriptionCheckProperties(startedAt: startedAt)))]
                default:
                    return []
                }
            }
            .analyticsTransitions { before, after, _ in
                // The tour creates AppFeature.State directly; its initial gate
                // decision therefore doesn't pass through AppFeature's reducer.
                guard case .onboarding = before.screen, case let .app(app) = after.screen,
                      let command = app.hardGateDiagnostic() else { return [] }
                return [command]
            }
    }

    /// Whether the Home Screen gift shortcut is on offer: to somebody StoreKit has answered
    /// for, who does not pay, and whose free tanks are done (`hasFinishedFreeTanks`).
    ///
    /// **Not during the free tanks.** The first two tanks cost nothing and nothing is gated
    /// until they are done, so a discount on the Home Screen before then offers a price for
    /// nothing the reader has been asked to pay for yet.
    static func offersHomeScreenGift(
        entitlement: Entitlement,
        entitlementResolved: Bool,
        currentTank: Tank?,
        tanksStarted: Int
    ) -> Bool {
        !entitlement.isPremium
            && entitlementResolved
            && hasFinishedFreeTanks(currentTank: currentTank, tanksStarted: tanksStarted)
    }

    /// Whether this install has seen its free tanks done: the last free one in hand is
    /// finished, or a paid one has been started since. A reinstall reads no until the launch
    /// restore brings the tank and its count back.
    static func hasFinishedFreeTanks(currentTank: Tank?, tanksStarted: Int) -> Bool {
        let freeTanks = PremiumGate.freeTankCount
        return (currentTank?.isCompleted == true && tanksStarted >= freeTanks) || tanksStarted > freeTanks
    }

    private static func subscriptionCheckProperties(
        startedAt: ContinuousClock.Instant? = nil
    ) -> [AnalyticsParameterId: AnalyticsValue] {
        @Shared(.iapEntitlements) var entitlement: Entitlement
        @Shared(.entitlementResolved) var resolved: Bool
        var properties: [AnalyticsParameterId: AnalyticsValue] = [
            .isPremium: .bool(entitlement.isPremium),
            .entitlementResolved: .bool(resolved),
        ]
        if let startedAt {
            let duration = startedAt.duration(to: .now).components
            let milliseconds = duration.seconds * 1_000 + duration.attoseconds / 1_000_000_000_000_000
            properties[.elapsedMs] = .int(max(0, Int(milliseconds)))
        }
        return properties
    }

    @ReducerBuilder<State, Action>
    private var core: some ReducerOf<Self> {
        Scope(\.screen, action: \.screen) {
            Screen.body
        }
        Reduce { state, action in
            switch action {
            case .launch:
                let shortcuts: Effect<Action> = .publisher { [
                    entitlement = state.$entitlement,
                    resolved = state.$entitlementResolved,
                    currentTank = state.$currentTank,
                    tanksStarted = state.$lifetimeTanksStarted
                ] in
                    entitlement.publisher
                        .combineLatest(resolved.publisher, currentTank.publisher, tanksStarted.publisher)
                        .map { entitlement, resolved, tank, started in
                            Self.offersHomeScreenGift(
                                entitlement: entitlement,
                                entitlementResolved: resolved,
                                currentTank: tank,
                                tanksStarted: started
                            )
                        }
                        .removeDuplicates()
                        .map(Action.giftShortcutVisibilityChanged)
                }
                // Reconcile the entitlement with StoreKit at process start, whichever
                // screen is up. The service publishes the slice every feature gates on,
                // and this first touch also starts its lifetime transaction-updates
                // listener, so renewals and refunds re-publish live.
                //
                // It is started here rather than from the app screen's launch
                // coordination below because of onboarding. The tour ends at the
                // hard paywall, and the gate has to know whether the user already
                // pays. On a reinstall nothing on disk can say: the App Group
                // container went with the app, so a subscriber's slice reads
                // `.notSubscribed` until StoreKit answers. Started from the app
                // screen, the reconcile only began once the tour had already handed
                // over, and subscribers met the paywall. Started here it runs during
                // the tour, so the answer is usually in by the end of it, and a gate
                // reached before then is held until `entitlementReconciled` below.
                //
                // `reconcileAtLaunch` tolerates the fresh-install window where StoreKit
                // hasn't synced the account's purchases yet: it re-reads on a short
                // backoff so a subscriber resolves here instead of only after the
                // paywall's later read. `.launch` is sent once per process, by the app
                // delegate, so this runs once.
                let startedAt = ContinuousClock.now
                let reconcile: Effect<Action> = .run { [subscriptionService, analyticsService] send in
                    await subscriptionService.reconcileAtLaunch()
                    analyticsService.enqueue([.track(.init(
                        id: .subscriptionCheckResolved,
                        properties: Self.subscriptionCheckProperties(startedAt: startedAt)
                    ))])
                    await send(.entitlementReconciled(startedAt: startedAt))
                    await analyticsService.flush()
                }

                // The rest of launch-time coordination (HealthKit step observer, watch
                // and cloud sync) belongs to the app screen - dispatched from here so it
                // runs on every launch without depending on a view. A background
                // relaunch usually does connect the scene and build the views, with
                // nobody looking, but not always, and a launch that connects no scene
                // must still arm the observer. Nothing armed here may assume the user is
                // looking; `AppFeature` waits for an activation before anything that
                // does. Not forwarded during onboarding; once that finishes and the app
                // screen mounts, the app screen's own view `.onLoad` arms coordination
                // (the idempotent guard dedupes the two).
                guard case .app = state.screen else { return .merge(reconcile, shortcuts) }
                return .merge(reconcile, shortcuts, .send(.screen(.app(.onLoad))))

            case let .giftShortcutVisibilityChanged(visible):
                let update: Effect<Action> = .run { [homeScreenQuickActionService] _ in
                    await homeScreenQuickActionService.setGiftVisible(visible)
                }
                if state.entitlement.isPremium { state.pendingHomeScreenGift = false }
                guard visible, state.pendingHomeScreenGift else { return update }
                return .merge(update, .send(.homeScreenGiftRequested))

            case .homeScreenGiftRequested:
                // A stale shortcut must never open an offer for someone who now pays.
                guard !state.entitlement.isPremium else {
                    state.pendingHomeScreenGift = false
                    return .none
                }
                // Nor before the free tanks are done: the shortcut is not on offer
                // then, and one left on the Home Screen by an earlier install says nothing.
                guard Self.hasFinishedFreeTanks(
                    currentTank: state.currentTank,
                    tanksStarted: state.lifetimeTanksStarted
                ) else {
                    state.pendingHomeScreenGift = false
                    return .none
                }
                state.pendingHomeScreenGift = true
                guard state.entitlementResolved else { return .none }
                state.pendingHomeScreenGift = false
                switch state.screen {
                case .app:
                    return .send(.screen(.app(.homeScreenGiftRequested)))
                case .onboarding:
                    // The shortcut works during the tour too, without losing its answers.
                    state.onboardingGift = PaywallFeature.State(
                        entryPoint: .homeScreenGift, presentation: .guided
                    )
                    return .send(.onboardingGift(.presented(.onLoad)))
                }

            case .onboardingGift(.presented(.delegate(.dismissed))):
                state.onboardingGift = nil
                return .none

            case .onboardingGift(.presented(.delegate(.subscribed))):
                state.onboardingGift = nil
                state.pendingHomeScreenGift = false
                state.$hasSeenOnboarding.withLock { $0 = true }
                // A shortcut purchase finishes the tour without starting its companion.
                // The app opens on the theme chooser and arms coordination on load.
                state.screen = .app(.init())
                return .none

            case .screen(.onboarding(.delegate(.handOffStarted))):
                // Once: a curtain already up is not started again.
                guard state.handOffCurtain == nil else { return .none }
                state.handOffCurtain = BubbleCurtain.Run(startedAt: now)
                return .run { [clock] send in
                    try await clock.sleep(for: .seconds(BubbleCurtain.coverTime) + Self.handOffCurtainLongestHold)
                    await send(.handOffCurtainReleased)
                }
                .cancellable(id: CancelID.handOffRelease, cancelInFlight: true)

            case .handOffTankSettled:
                guard let run = state.handOffCurtain, run.releasedAt == nil else { return .none }
                return .run { [clock] send in
                    try await clock.sleep(for: Self.handOffSettleBeat)
                    await send(.handOffCurtainReleased)
                }
                .cancellable(id: CancelID.handOffRelease, cancelInFlight: true)

            case .handOffCurtainReleased:
                guard var run = state.handOffCurtain, run.releasedAt == nil else { return .none }
                run.releasedAt = now
                state.handOffCurtain = run
                // It never lets go before it has covered the screen, so it is gone `clearTime`
                // after whichever comes later.
                let clearsAfter = (run.releasedAfter ?? BubbleCurtain.coverTime) + BubbleCurtain.clearTime
                let remaining = max(0, clearsAfter - now.timeIntervalSince(run.startedAt))
                return .run { [clock] send in
                    try await clock.sleep(for: .seconds(remaining))
                    await send(.handOffCurtainCleared)
                }
                .cancellable(id: CancelID.handOffRelease, cancelInFlight: true)

            case .handOffCurtainCleared:
                state.handOffCurtain = nil
                return .none

            case .screen(.onboarding(.delegate(.completed))):
                state.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                // Onboarding is replaced by the app, and the tour's reader goes
                // straight to their companion's tank: the tour no longer ends on
                // the paywall (2026-11-20), because the first tank is free - see
                // `PremiumGate`. The gate lets a fresh install through without
                // waiting on StoreKit, and the same call owes the tank of the
                // companion the tour chose, paid for or not. The app screen pays
                // it once the launch restore has answered - see `AppFeature`.
                app.evaluateHardGate(.onboardingCompleted)
                state.screen = .app(app)
                // No explicit onLoad dispatch: the app screen's view fires its
                // own `.onLoad` when it appears (the idempotent guard makes that
                // safe alongside the delegate's `.launch`).
                return state.pendingHomeScreenGift ? .send(.homeScreenGiftRequested) : .none

            // Only the app screen has anything to do with the answer - a held gate
            // to settle. During onboarding there is nothing to forward to, and nothing
            // is lost: the slice already says what StoreKit said, and the handover
            // reads it.
            case .entitlementReconciled:
                guard case .app = state.screen else { return .none }
                return .send(.screen(.app(.entitlementReconciled)))

            // Inbound deep links (widget tap-throughs today) belong to the app
            // screen — forward when it's mounted, ignore during onboarding.
            case let .openURL(url):
                guard case .app = state.screen else { return .none }
                return .send(.screen(.app(.openURL(url))))

            default:
                return .none
            }
        }
    }
}

extension RootFeature.Screen.State: Equatable {
    /// Whether the app is up rather than the tour: what the swap between them animates on.
    var isApp: Bool {
        if case .app = self { true } else { false }
    }
}

public struct RootView: View {

    @Bindable var store: StoreOf<RootFeature>
    @State private var tankAtNight = false
    @State private var tankSettled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<RootFeature>) {
        self.store = store
    }

    public var body: some View {
        Group {
            #if DEBUG
            // Three App Store captures replace the app rather than living somewhere
            // in it: a memory share card drawn alone, and the widget and the watch,
            // which aren't reachable from inside it - the widget is a separate
            // extension process and the watch a separate device. Same shape as every
            // other screenshot override in the codebase - a DEBUG check at the exact
            // render site.
            if let card = memoryShowcaseCard {
                // 05_Memories: one memory share card, for the studio to cut out and fan.
                MemoryShowcaseView(card: card)
            } else if let page = watchShowcasePage {
                // The watch deck. watchOS has no XCUITest, so each page renders
                // inside a real watch point canvas here and is cropped out of
                // the capture to the exact watch pixel size by the lane.
                WatchShowcaseView(page: page)
            } else if UITestLaunchArgument.screenshotGlances.isEnabled {
                // 06_Glance, and the header's widget - the widget and the watch, for the
                // studio to cut out.
                GlanceShowcaseView(subject: glanceShowcaseSubject)
            } else {
                screen
            }
            #else
            screen
            #endif
        }
        // The hand-off from the tour's last page to the companion's tank: a curtain of bubbles
        // over the whole app, which the tour finishes under as it covers the screen, and which
        // keeps streaming over the tank until the tank has settled. Under Reduce Motion it draws
        // nothing and the swap cross-fades.
        .environment(\.pixfinHandOffCurtainUp, store.handOffCurtain != nil)
        .overlay {
            BubbleCurtain(run: store.handOffCurtain)
        }
        .onPreferenceChange(TankSettledPreferenceKey.self) { tankSettled = $0 }
        .onChange(of: tankSettled && store.handOffCurtain?.releasedAt == nil, initial: true) { _, release in
            if release, store.handOffCurtain != nil { store.send(.handOffTankSettled) }
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.4 : 0.15), value: store.screen.isApp)
        .fullScreenCover(item: $store.scope(\.onboardingGift, action: \.onboardingGift)) { childStore in
            PaywallView(store: childStore)
        }
        .onOpenURL { store.send(.openURL($0)) }
        .onPreferenceChange(TankNightPreferenceKey.self) { tankAtNight = $0 }
        // The user's preference sets the window's appearance, except that a tank on
        // screen under a night sky asks for dark: the status bar follows nothing else,
        // and dark text on the night sky is unreadable. Leaving the tab gives it back.
        .preferredColorScheme(tankAtNight ? .dark : preferredColorScheme)
    }

    #if DEBUG
    /// The watch page the App Store watch deck asked for, if any. Presence of a
    /// parseable value is what arms the showcase - there is no separate Bool
    /// flag.
    private var watchShowcasePage: WatchShowcaseView.Page? {
        UITestLaunchValue.screenshotWatchPage.stringValue.flatMap(WatchShowcaseView.Page.init(rawValue:))
    }

    /// The memory share card 05_Memories draws alone, if any - armed, like the watch page, by
    /// a parseable value rather than a separate flag.
    private var memoryShowcaseCard: MemoryShowcaseView.Card? {
        UITestLaunchValue.screenshotMemory.stringValue.flatMap(MemoryShowcaseView.Card.init(rawValue:))
    }

    /// Whose tank the glances showcase draws: Sunny unless the capture names another.
    private var glanceShowcaseSubject: GlanceShowcaseFixture.Subject {
        UITestLaunchValue.screenshotGlanceSubject.stringValue.flatMap(GlanceShowcaseFixture.Subject.init(rawValue:)) ?? .sunny
    }
    #endif

    @ViewBuilder
    private var screen: some View {
        switch store.screen {
        case .onboarding:
            if let store = store.scope(\.screen.onboarding, action: \.screen.onboarding) {
                OnboardingView(store: store)
                    .transition(.opacity)
            }
        case .app:
            if let store = store.scope(\.screen.app, action: \.screen.app) {
                AppView(store: store)
                    .transition(.opacity)
            }
        }
    }

    /// The user's app-wide appearance override, independent of the selected tab.
    private var preferredColorScheme: ColorScheme? {
        switch store.appearanceMode {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}
