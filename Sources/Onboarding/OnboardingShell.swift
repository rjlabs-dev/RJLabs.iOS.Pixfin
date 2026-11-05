import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Models
import SharedUI
import SwiftUI
import TankBackground

// MARK: - The shell

/// The tour's screen: one page at a time, over one backdrop, under the shell's top band
/// and above its pinned bar of controls. The reference app's chrome over Pixfin's water.
///
/// **It replaced a paged `TabView`, and the swipe went with it.** A swipe could cross the
/// Health page without Apple's sheet ever being shown, which is what the old `via`
/// property existed to count and why the pace page had to be kept out of the pager until
/// Health had answered. Only the controls move the reader now: forward on each page's own,
/// back on the arrow in the top band, with a horizontal push between pages
/// (`OnboardingPushTransition`), and a cross-fade under Reduce Motion.
///
/// **One backdrop, owned here rather than by the pages**: Still Water until the reader has
/// a companion, then the water that creature's carousel tank was drawn in. It changes with
/// each tank tapped on the companion page, and page one keeps it if the reader goes back
/// (`OnboardingFeature.State.backdropJourneyID`). The pages used to draw a journey each.
///
/// Extracted from `OnboardingView` so snapshot tests can render it with
/// `reduceMotion: true` and still the water: `accessibilityReduceMotion` is read-only, so
/// the suite cannot inject it through the environment. The Settings replay's close button
/// lives in `OnboardingView`'s toolbar, which is the one thing this does not cover.
struct OnboardingScreenContent: View {

    @Bindable var store: StoreOf<OnboardingFeature>

    /// Stills the backdrop's particles and turns the push between pages into a cross-fade,
    /// and on page one holds its device still, crossfading its screen instead of swinging it.
    let reduceMotion: Bool

    /// Pins the device the tour is drawn for in snapshots: the device page one draws, and whether
    /// the Health and plan pages take their iPad wording. `nil` reads the real device, which is
    /// what ships - the simulator running the suite must not decide which device, or which string,
    /// is under test.
    let forcedDevice: MockupDevice?

    /// Pins the day the plan page counts its target's day from, and the day page one's device is
    /// dated from, in snapshots. `nil` reads the clock, which is what ships - a baseline must not
    /// change with the day it is recorded on.
    let forcedToday: Date?

    /// Opens the plan page scrolled to `anchor` in snapshots, so a capture can show its end: on
    /// a phone the page runs past the pinned bar. `nil` opens it at the top, which is what ships.
    let forcedPlanScrollAnchor: UnitPoint?

    /// The commit page's hold: how far the ring round its button has filled, and which way it is
    /// going. Held here, beside the tricks it sets off, because the button in the pinned bar moves
    /// it and the tank on the page plays what it reaches. The reducer learns only that the button
    /// went down, came up, and that the hold is complete.
    ///
    /// Opened still at `forcedFillFraction` in snapshots, as the plan page pins its day, and
    /// not begun otherwise.
    @State private var commitWater: OnboardingCommitWater

    /// The trick the commit page's companion is playing, handed to its tank as the hold reaches
    /// each one, and the finale as it completes (`OnboardingCommitWater`'s tricks). Its id counts
    /// up, so a trick played again after a hold let go plays again. `nil` before the first.
    @State private var commitCue: CreatureShowcaseView.Cue?

    /// Moves VoiceOver focus to the arriving page's title, so a move announces the new
    /// page instead of leaving focus behind on the old one.
    @AccessibilityFocusState private var focusedStep: OnboardingFeature.Step?

    /// The naming page's field, held here rather than on the page because the shell is
    /// what sees the page arrive and leave: it raises the keyboard a beat after the page
    /// arrives and takes it down the moment the page starts to leave (`focusNameField`).
    @FocusState private var isNameFieldFocused: Bool

    /// The posture an iPhone Duo's hinge reports (`onHingePostureChange`), which page one's device
    /// follows: folded or open, as the reader holds it now. `nil` on a device with no hinge.
    @State private var duoPosture: DuoPosture?

    /// Under VoiceOver the naming page's field is not focused on arrival: the arrival
    /// moves VoiceOver to the page's title, and a field taking the keyboard would pull it
    /// away before the page had been read out. The field is the next thing to swipe to.
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    /// Re-probe permission status when the app returns to the foreground, so a reader who
    /// allowed access in the Health app (from the blocked Health page, or the plan page)
    /// sees the page update - on the plan page, into the plan their week sets - and a reader
    /// back from the notification settings the reminders page sent them to is led on, as is a
    /// reader back from Settings with location turned on for the weather page.
    @Environment(\.scenePhase) private var scenePhase

    /// How long a move between pages takes: the push, or the cross-fade under Reduce Motion.
    /// What the companion page waits out before its words type in (`OnboardingTypewriter.leadIn`).
    /// `nonisolated` because a view's statics are on the main actor and the typewriter's timing,
    /// which reads this one, is not.
    nonisolated static let moveDuration: Double = 0.35

    /// Spelled out rather than left to the memberwise init: Swift makes that one `private`
    /// when any stored property is, and the two wrappers above are - so without this the
    /// snapshot suite (a different module) couldn't construct it.
    ///
    /// `forcedFillFraction` pins the commit page's hold in snapshots, still at that level - 0 not
    /// begun, 1 complete - where a baseline could otherwise catch its ring anywhere. `nil` opens it
    /// not begun, which is what ships.
    init(
        store: StoreOf<OnboardingFeature>,
        reduceMotion: Bool,
        forcedDevice: MockupDevice? = nil,
        forcedToday: Date? = nil,
        forcedPlanScrollAnchor: UnitPoint? = nil,
        forcedFillFraction: Double? = nil
    ) {
        self.store = store
        self.reduceMotion = reduceMotion
        self.forcedDevice = forcedDevice
        self.forcedToday = forcedToday
        self.forcedPlanScrollAnchor = forcedPlanScrollAnchor
        self._commitWater = State(initialValue: OnboardingCommitWater(still: forcedFillFraction ?? 0))
    }

    /// The device page one draws: the one a snapshot pins, or the reader's own. Asked of the view
    /// on every render rather than kept, since a Duo's kind changes under the tour: fold it on page
    /// one and the device on the wheel folds with it.
    private var conceptDevice: MockupDevice {
        if let forcedDevice { return forcedDevice }
        return .current(duoPosture: duoPosture)
    }

    /// The Health and plan pages' iPad wording, as `forcedDevice` pins it: an iPad has no step
    /// counter. `nil` where nothing is pinned, and each page reads the real device.
    private var forcedIsPad: Bool? {
        forcedDevice.map { device in
            switch device {
            case .iPhone, .iPhoneDuoFolded, .iPhoneDuoOpen: false
            case .iPad:                                     true
            }
        }
    }

    var body: some View {
        // The width is what a page slides across, and the height is the whole screen the
        // tour gets, which grows the pictures on an iPad. The full screen's height, safe areas
        // included, is what the companion page's tanks are a third of and page one's device is
        // at most half of - and how far page one's ground runs on under the pinned bar.
        GeometryReader { container in
            OnboardingShellColumn(
                topBar: topBar,
                onBack: { store.send(.backTapped) },
                page: {
                    pages(
                        screen: container.size,
                        fullScreenHeight: container.size.height
                            + container.safeAreaInsets.top
                            + container.safeAreaInsets.bottom,
                        sideInsets: OnboardingConceptGround.Outsets(
                            leading: container.safeAreaInsets.leading,
                            trailing: container.safeAreaInsets.trailing
                        )
                    )
                },
                bar: {
                    OnboardingStepControls(
                        store: store,
                        reduceMotion: reduceMotion,
                        commitWater: $commitWater,
                        commitCue: $commitCue
                    )
                }
            )
        }
        .background {
            OnboardingBackdrop(journeyID: store.backdropJourneyID, reduceMotion: reduceMotion)
                .ignoresSafeArea()
        }
        // Declares the water's brightness so the over-water text on every page and in both
        // bars adapts: white over Still Water in either appearance, and dark in Light mode
        // over a companion's journey that is bright there.
        .sceneOverlayBackdrop(
            brightInLightMode: OnboardingBackdrop.isBrightInLightMode(journeyID: store.backdropJourneyID)
        )
        // Every move animates: the page pushes (or fades), the progress bar fills, and the
        // bars swap their controls.
        .animation(.smooth(duration: Self.moveDuration), value: store.step)
        // A container of its own, so the root id stays on it. An identifier on a plain
        // stack would be handed down to every element inside and replace their own ids.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Onboarding.root)
        .onChange(of: store.step) { _, newStep in
            // Move VoiceOver focus to the arriving page's title.
            focusedStep = newStep
        }
        // A second `onChange` rather than a line in the one above: that one is an
        // accessibility side effect, this one is the funnel's arrival signal, and they
        // should be readable (and removable) apart. No `initial: true` - the first arrival
        // rides `.onLoad`, so it lands *after* the screen event rather than before it,
        // which for the Settings replay is the difference between the first step being
        // attributed to `onboarding` or to `settings`.
        .onChange(of: store.step) { oldStep, newStep in
            store.send(.stepAppeared(from: oldStep, to: newStep))
        }
        .task(id: store.step) { await focusNameField() }
        .onChange(of: scenePhase) { _, newPhase in
            // Returning from the Health app (e.g. the reader turned Steps on there)
            // re-reads permission status so the page reflects it, and returning from the
            // notification settings the reminders page opened leads on.
            if newPhase == .active { store.send(.refreshPermissionStatus) }
        }
        .alert($store.scope(\.errorAlert.alert, action: \.errorAlert.alert))
        // How to turn on Steps in iOS Settings, from "Open Health".
        .sheet(isPresented: $store.showsHealthAccessGuide) {
            HealthAccessGuideSheet {
                store.send(.healthAccessGuideGoToSettingsTapped)
            }
        }
        .onHingePostureChange { duoPosture = $0 }
        .onLoad { store.send(.onLoad) }
    }

    // MARK: Pages

    /// The page on screen, pushed in and out as the reader moves. Keyed by its step, so a
    /// move replaces the page rather than updating it in place, and that replacement is
    /// what the transition animates.
    ///
    /// `fullScreenHeight` is the screen's height with its safe areas, which the companion
    /// page's tanks are a third of, as the paywall's are.
    ///
    /// `sideInsets` are the screen's side safe areas, the folded iPhone Duo's column down the
    /// right: page one's ground runs on into them, and a page travels across them as well as the
    /// tour's width, so it leaves the screen entirely and that ground never paints over the page
    /// coming in beside it.
    private func pages(screen: CGSize, fullScreenHeight: CGFloat, sideInsets: OnboardingConceptGround.Outsets) -> some View {
        ZStack {
            page(
                for: store.step,
                screenHeight: screen.height,
                fullScreenHeight: fullScreenHeight,
                sideInsets: sideInsets
            )
                // Its own container, for the page's root id - on every page, from here,
                // so no page has to remember to set one.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AccessibilityID.Onboarding.page(store.step.accessibilityName))
                .id(store.step)
                .transition(OnboardingPushTransition(
                    store: store,
                    width: screen.width + sideInsets.leading + sideInsets.trailing,
                    reduceMotion: reduceMotion
                ))
        }
    }

    @ViewBuilder
    private func page(
        for step: OnboardingFeature.Step,
        screenHeight: CGFloat,
        fullScreenHeight: CGFloat,
        sideInsets: OnboardingConceptGround.Outsets
    ) -> some View {
        switch step {
        case .concept:
            // The drawn device - the reader's own kind, an iPhone or an iPad - turning through the
            // tank, the plan and the Gallery. Its turning is held by the page's view, which lives
            // while the page is up: the store sends turns until the view's task ends, whichever way
            // the page goes.
            OnboardingConceptScreen(
                turns: store.conceptTurns,
                reduceMotion: reduceMotion,
                now: forcedToday ?? Date(),
                device: conceptDevice,
                fullScreenHeight: fullScreenHeight,
                groundOutsets: sideInsets,
                focusedStep: $focusedStep,
                runCarousel: { await store.send(.conceptCarouselStarted).finish() },
                onStep: { store.send(.conceptSlideStepped(forward: $0)) }
            )
        case .companion:
            // Its words type in on the way forward, as the reader's first look at the page. A
            // return from the naming page, Reduce Motion and VoiceOver get them whole.
            OnboardingCompanionScreen(
                chosenSpeciesID: store.companion?.id,
                reduceMotion: reduceMotion,
                isActive: store.step == .companion,
                typesHeader: OnboardingTypewriter.typesOnArrival(
                    direction: store.moveDirection,
                    reduceMotion: reduceMotion,
                    voiceOverEnabled: voiceOverEnabled
                ),
                screenHeight: fullScreenHeight,
                sideInsets: sideInsets,
                focusedStep: $focusedStep,
                // Animated, so the water the tap brings in and the ink over it change together,
                // the ink easing as the water cross-fades (`OnboardingBackdrop`).
                onChoose: { store.send(.companionChosen($0), animation: .smooth(duration: Self.moveDuration)) }
            )
        case .naming:
            // Its creature answers a touch as the meet page's does, and the touch counts with this
            // page's step.
            OnboardingNamingScreen(
                name: $store.companionName,
                companion: store.companion,
                reduceMotion: reduceMotion,
                screenHeight: fullScreenHeight,
                isNameFocused: $isNameFieldFocused,
                onCreatureGesture: creatureGestureHandler,
                focusedStep: $focusedStep
            )
        case .meet:
            // The companion and its name as the tour kept them, read back from the answers,
            // which the water behind the page follows as well. The bar under it reports its
            // drag, and the reducer walks the companion toward it a stage at a time.
            OnboardingMeetScreen(
                companion: store.keptCompanion,
                name: store.keptCompanionName,
                growth: store.meetGrowth,
                reduceMotion: reduceMotion,
                screenHeight: screenHeight,
                onCreatureGesture: creatureGestureHandler,
                onGrowthDragBegan: { store.send(.meetGrowthDragBegan) },
                onGrowthSegmentReached: { store.send(.meetGrowthSegmentReached($0)) },
                onGrowthAdjusted: { store.send(.meetGrowthAdjusted($0)) },
                focusedStep: $focusedStep
            )
        case .companionShare:
            OnboardingCompanionShareScreen(
                introduction: store.companionIntroduction,
                focusedStep: $focusedStep
            )
        case .goal:
            // "Pick all that apply." is the line every page taking several answers carries.
            OnboardingQuestionScreen(
                title: Text("Onboarding.Goal.Title", bundle: .module),
                subtitle: Text("Onboarding.Common.PickAllThatApply", bundle: .module),
                selection: store.goals,
                step: .goal,
                focusedStep: $focusedStep,
                onTap: { store.send(.goalTapped($0)) }
            )
        case .activity:
            // One answer, so the line under the title says why the question is asked rather
            // than how many to pick. Each row carries a caption of its own.
            OnboardingQuestionScreen(
                title: Text("Onboarding.Activity.Title", bundle: .module),
                subtitle: Text("Onboarding.Activity.Subtitle", bundle: .module),
                selection: store.activity,
                step: .activity,
                focusedStep: $focusedStep,
                onTap: { store.send(.activityTapped($0)) }
            )
        case .obstacles:
            // Several answers, so the goal page's line: "Pick all that apply." is worded to sit
            // under obstacles as well as hopes.
            OnboardingQuestionScreen(
                title: Text("Onboarding.Obstacles.Title", bundle: .module),
                subtitle: Text("Onboarding.Common.PickAllThatApply", bundle: .module),
                selection: store.obstacles,
                step: .obstacles,
                focusedStep: $focusedStep,
                onTap: { store.send(.obstacleTapped($0)) }
            )
        case .howItHelps:
            // The obstacles and the name as the tour kept them, read back from the answers,
            // as the meet page reads its companion.
            OnboardingHowItHelpsScreen(
                obstacles: store.keptObstacles,
                name: store.keptCompanionName,
                focusedStep: $focusedStep
            )
        case .otherApps:
            // No line under the title, as the reference app's page has none: a yes-or-no
            // question needs no instruction.
            OnboardingQuestionScreen(
                title: Text("Onboarding.OtherApps.Title", bundle: .module),
                selection: store.otherApps,
                step: .otherApps,
                focusedStep: $focusedStep,
                onTap: { store.send(.otherAppsTapped($0)) }
            )
        case .otherAppsReason:
            // Several answers, as the obstacles page takes: a reader may have stopped for more
            // than one reason, so the line under the title is that page's.
            OnboardingQuestionScreen(
                title: Text("Onboarding.OtherAppsReason.Title", bundle: .module),
                subtitle: Text("Onboarding.Common.PickAllThatApply", bundle: .module),
                selection: store.otherAppsReason,
                step: .otherAppsReason,
                focusedStep: $focusedStep,
                onTap: { store.send(.otherAppsReasonTapped($0)) }
            )
        case .different:
            // The reasons and the name as the tour kept them, read back from the answers, as the
            // how-it-helps page reads its obstacles: the reasons only while the yes that asked
            // for them stands.
            OnboardingDifferentScreen(
                reasons: store.keptOtherAppsReasons,
                name: store.keptCompanionName,
                focusedStep: $focusedStep
            )
        case .source:
            // One answer, so the line under the title says why the question is asked rather
            // than how many to pick: it is the one question that feeds Pixfin rather than the
            // reader, and it says so.
            OnboardingQuestionScreen(
                title: Text("Onboarding.Source.Title", bundle: .module),
                subtitle: Text("Onboarding.Source.Subtitle", bundle: .module),
                selection: store.source,
                step: .source,
                focusedStep: $focusedStep,
                onTap: { store.send(.sourceTapped($0)) }
            )
        case .placement:
            // The companion, its name and its water as the tour kept them, read back from the
            // answers as the meet page reads them, on the widget and the watch above the rows.
            // The rows are the ones on offer - no Apple Watch without a watch paired - and the
            // ticks the ones among them.
            OnboardingPlacementScreen(
                companion: store.keptCompanion,
                name: store.keptCompanionName,
                journeyID: store.profile.companionJourneyID,
                options: store.placementOptions,
                selection: store.offeredPlacements,
                screenHeight: screenHeight,
                focusedStep: $focusedStep,
                onTap: { store.send(.placementTapped($0)) }
            )
        case .healthKit:
            // The name the tour kept, or in the Settings replay the running tank's creature's,
            // which is the one the steps would grow there.
            OnboardingHealthKitScreen(
                name: store.readersCompanionName,
                focusedStep: $focusedStep,
                forcedIsPad: forcedIsPad
            )
        case .walkTime:
            // One answer, and a time with it: the chosen row draws the time picker in its
            // caption's place, set to the time the reader keeps. The line under the title says
            // who the time is for, in the name the tour kept - the replay never reaches this
            // page, so the tour's own answers are the only ones to read.
            OnboardingQuestionScreen(
                title: Text("Onboarding.WalkTime.Title", bundle: .module),
                subtitle: OnboardingWalkTimeCopy.subtitle(name: store.keptCompanionName),
                selection: store.walkTimeSelection,
                step: .walkTime,
                focusedStep: $focusedStep,
                detail: { option in
                    OnboardingWalkTimePicker(row: option, answer: store.walkTime) { hour, minute in
                        store.send(.walkTimeChanged(hour: hour, minute: minute))
                    }
                },
                onTap: { store.send(.walkTimeTapped($0)) }
            )
        case .weather:
            // The name and the walk time as the tour kept them - in the Settings replay the
            // running tank's creature's name, and no time, since the replay asks no questions -
            // over the companion's tank, and the line under the title led by the weather when the
            // reader named it on the obstacles page.
            OnboardingWeatherScreen(
                name: store.readersCompanionName,
                companion: store.readersCompanion,
                walkTime: store.showsCloseButton ? nil : store.keptWalkTimeOfDay,
                // Not in the replay, which asks nothing, so an answer from the install's first
                // tour would be quoted back months later.
                saidWeather: !store.showsCloseButton && store.keptObstacles.contains(.weather),
                reduceMotion: reduceMotion,
                screenHeight: fullScreenHeight,
                focusedStep: $focusedStep
            )
        case .reminders:
            // The name and the time as the tour kept them. The page is on the path only once a
            // time is kept, so the time is always there; the walk-time page's lunch suggestion,
            // 12:30, stands in only for a state the tour cannot reach.
            let time = store.keptWalkTimeOfDay ?? (hour: 12, minute: 30)
            OnboardingRemindersScreen(
                name: store.keptCompanionName,
                companion: store.reminderCompanion,
                todaySteps: store.todaySteps,
                hour: time.hour,
                minute: time.minute,
                today: forcedToday ?? Date(),
                focusedStep: $focusedStep
            )
        case .building:
            // The loader the reducer opened the page with, its rows decided then. The name and
            // the reminder's time as the tour kept them; the reminder row is drawn only when the
            // reminders page set one, so its time is always the kept one. A page opened without a
            // loader - which the tour never does - draws this reader's rows, none begun.
            OnboardingBuildingScreen(
                loader: store.planLoader ?? OnboardingFeature.PlanLoader(rows: store.planLoaderRows),
                name: store.keptCompanionName,
                reminderTime: store.keptWalkTimeOfDay.map { OnboardingWalkTimeClock.date(hour: $0.hour, minute: $0.minute) },
                focusedStep: $focusedStep
            )
        case .plan:
            // The plan as the tour has it now: the week's, or the answers'. The name and the
            // creature are the tour's, or in the Settings replay the running tank's. Its line
            // draws itself in on the way forward, as the reader's first look at where the plan
            // goes; Reduce Motion gets it drawn.
            OnboardingPlanScreen(
                content: store.planContent,
                plan: store.plan,
                today: forcedToday ?? Date(),
                reduceMotion: reduceMotion,
                drawsLine: OnboardingPlanDrawing.drawsOnArrival(
                    direction: store.moveDirection,
                    reduceMotion: reduceMotion
                ),
                showsHowWeSetIt: $store.showsHowWeSetIt,
                focusedStep: $focusedStep,
                forcedIsPad: forcedIsPad,
                forcedScrollAnchor: forcedPlanScrollAnchor
            )
        case .commit:
            // The companion and its name as the tour kept them, grown up in the tank the
            // paywall's free week opens on, at that page's size: a third of the whole screen at
            // most, as the carousel's tanks are. Its tricks are this shell's, set off by the hold
            // button in the pinned bar, and the reducer says when the hold is complete.
            OnboardingCommitScreen(
                companion: store.keptCompanion,
                name: store.keptCompanionName,
                cue: commitCue,
                isFull: store.commitHold.isFull,
                reduceMotion: reduceMotion,
                screenHeight: fullScreenHeight,
                focusedStep: $focusedStep
            )
        }
    }

    /// Raises the naming page's keyboard a beat after the page arrives, and takes it down
    /// the moment any other page does. Run on every move, and cancelled by the next one.
    ///
    /// **A beat after, because a focus set during the push is dropped**, as it is on a
    /// freshly pushed screen in the new-tank flow. **Down at once**, so a Continue or a back
    /// arrow tapped with the keyboard up lowers it while the pages slide, rather than
    /// leaving it over the arriving page until the naming page has gone. And a Continue
    /// tapped inside that beat cancels the wait, so the keyboard never rises over a page
    /// on its way out.
    private func focusNameField() async {
        guard store.step == .naming else {
            isNameFieldFocused = false
            return
        }
        guard !voiceOverEnabled else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, store.step == .naming else { return }
        isNameFieldFocused = true
    }

    /// Forwards a touch on the naming or meet page's companion into the reducer, which
    /// counts it. The reaction itself has already played in the scene.
    private func creatureGestureHandler(
        _ creature: CreatureShowcaseView.Creature,
        _ gesture: CreatureShowcaseView.Gesture
    ) {
        store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: gesture))
    }

    // MARK: Top band

    private var topBar: OnboardingTopBar.Model {
        // The reader's own path, which a returning subscriber's is the shortest of.
        let path = store.path
        let progress = OnboardingFlow.progress(of: store.step, on: path)
        return OnboardingTopBar.Model(
            showsChrome: OnboardingFlow.showsTopChrome(on: store.step),
            position: progress?.position ?? 1,
            count: progress?.count ?? path.count,
            isBackEnabled: !store.isBusy,
            // The companion the tour kept, on the question pages, hopping at every answer that
            // changes.
            badge: store.badgeCompanion.map {
                OnboardingTopBar.Badge(species: $0, nudge: store.companionNudge, reduceMotion: reduceMotion)
            }
        )
    }

}

// MARK: - The backdrop

/// The tour's one backdrop: Still Water until the reader has a companion - the app's
/// "nothing chosen yet" water, which the theme step of the new-tank flow draws for the same
/// reason - and then that companion's water, the journey its carousel tank was drawn in,
/// which is also the tank the purchase starts.
///
/// **A change of water cross-fades whole.** Each journey is its own view, so the old water,
/// particles and light included, fades out as the new fades in, rather than its colours easing
/// under particles that switch in a frame. It changes with each tank tapped on the companion
/// page, and nowhere else: every later page keeps the water the choice brought in.
///
/// Both carry the far-plane depth blob the live tank draws behind its creature (the
/// background leaves it out wherever a scene draws light rays). A journey is drawn at
/// `progress: 0`, a just-started tank's keyframe; its particles are the standard, as
/// at every point of a journey.
struct OnboardingBackdrop: View {

    /// The companion's journey (`OnboardingProfile.companionJourneyID`), `nil` before one
    /// is chosen.
    let journeyID: String?
    let reduceMotion: Bool

    var body: some View {
        Group {
            if let journey = Self.journey(id: journeyID) {
                TankBackgroundView(
                    journey: journey,
                    progress: 0,
                    reduceMotion: reduceMotion,
                    showsDepthLayer: true
                )
                .id(journey.id)
            } else {
                StillWaterBackground(reduceMotion: reduceMotion, showsDepthLayer: true)
            }
        }
        .animation(.smooth(duration: OnboardingScreenContent.moveDuration), value: journeyID)
    }

    /// Whether the water is bright enough in Light mode to need dark text over it. Still
    /// Water is not - it is saturated in both appearances - and a journey asks the shared
    /// rule by its id.
    static func isBrightInLightMode(journeyID: String?) -> Bool {
        journey(id: journeyID).map { SceneOverlay.isBrightInLightMode(journeyID: $0.id) }
            ?? StillWaterScene.isBrightInLightMode
    }

    /// The journey to draw, or `nil` for Still Water: before a companion is chosen, and for
    /// an id the bundled catalog cannot resolve. Pure bundled data, so it is read directly
    /// rather than through a dependency.
    private static func journey(id: String?) -> Journey? {
        id.flatMap { BundledJourneyRepository().journey(id: $0) }
    }
}

// MARK: - The column

/// The shell's column: the top band, the page, and the pinned bar, stacked.
///
/// **The page ends where the bar begins, rather than running under it.** The bar's
/// controls are clear glass over live water, so a page scrolling beneath them would show
/// through them as doubled text - the new-tank flow's rule, and the reason this is a
/// `VStack` rather than a safe-area inset.
///
/// **Both bars are drawn above the page**, so a page whose art spills past its frame - page
/// one's phone rises into the top band, and its ground runs on down under the pinned bar -
/// draws beneath them and never takes their taps.
///
/// Its own view so tests can measure a page inside the same column the tour draws it in.
struct OnboardingShellColumn<Page: View, Bar: View>: View {

    let topBar: OnboardingTopBar.Model
    let onBack: () -> Void
    let page: Page
    let bar: Bar

    init(
        topBar: OnboardingTopBar.Model,
        onBack: @escaping () -> Void,
        @ViewBuilder page: () -> Page,
        @ViewBuilder bar: () -> Bar
    ) {
        self.topBar = topBar
        self.onBack = onBack
        self.page = page()
        self.bar = bar()
    }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTopBar(model: topBar, onBack: onBack)
                .zIndex(1)
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            OnboardingBottomBar { bar }
                .zIndex(1)
        }
    }
}

// MARK: - Top band

/// The band along the top of the tour: the back arrow and the progress bar, the reference
/// app's chrome, and on the question pages the companion's disc at its end.
///
/// **The band is there on every page, drawn or not.** The first page, the loader, the plan and
/// the commit page draw neither (`OnboardingFlow.showsTopChrome`), but keeping
/// the band's height on them means no page moves when the chrome appears or goes, and page one's
/// phone simply rises into the empty band, water like the rest.
///
/// **The disc's room is kept the same way, on every page that draws the chrome**, whether the
/// disc is in it or not, so the progress bar is one length through the whole tour. Kept only
/// where the disc is, the bar would shorten on the way into a question page and lengthen on the
/// way out, and its fill, a share of that length, would step back as the reader moved forward:
/// by about 30 pt from the Health page onto the walk-time page on a 375 pt phone. The second
/// reference app's bar does just that. The room answers the back arrow at the other end, so on a
/// page without the disc the bar sits near the band's middle.
struct OnboardingTopBar: View {

    struct Model: Hashable, Sendable {
        /// Whether this page draws the back arrow and the progress bar.
        var showsChrome: Bool
        /// The page's place on the reader's path, counting from 1.
        var position: Int
        /// The path's length.
        var count: Int
        /// False while Apple's Health sheet or the week's read is under way.
        var isBackEnabled: Bool
        /// The companion's disc at the band's end, on a question page once a companion is kept
        /// (`OnboardingFeature.State.badgeCompanion`). `nil` on every other page, which leaves
        /// the disc's room empty.
        var badge: Badge? = nil

        /// How far the progress bar fills: the page's place over the path's length, so the
        /// last page fills it.
        var fraction: Double {
            Double(position) / Double(max(1, count))
        }
    }

    /// What the band's disc draws: the companion the tour kept, how many answers the reader has
    /// changed (`OnboardingFeature.State.companionNudge`), which it hops to, and whether Reduce
    /// Motion keeps it still.
    struct Badge: Hashable, Sendable {
        var species: Species
        var nudge: Int
        var reduceMotion: Bool
    }

    enum Metrics {
        /// The band's height: the back arrow's 44 pt target and a little water around it.
        static let height: CGFloat = 52
        static let buttonSize: CGFloat = 44
        static let horizontalMargin: CGFloat = 20
        static let progressHeight: CGFloat = 4
    }

    let model: Model
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            if model.showsChrome {
                backButton
                progressBar
                badgeRoom
            }
        }
        .padding(.horizontal, Metrics.horizontalMargin)
        .frame(maxWidth: .infinity, minHeight: Metrics.height, maxHeight: Metrics.height, alignment: .leading)
    }

    /// The companion's disc on a question page, centred on the back arrow's line, in room the band
    /// keeps on every page with the chrome. The disc fades in and out with the pages; its hop is
    /// its own (`OnboardingCompanionBadge`), drawn over the room rather than resizing it.
    private var badgeRoom: some View {
        ZStack {
            if let badge = model.badge {
                OnboardingCompanionBadge(badge: badge)
                    .transition(.opacity)
            }
        }
        .frame(width: OnboardingCompanionBadge.diameter, height: OnboardingCompanionBadge.diameter)
    }

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.body.weight(.semibold))
                .sceneOverlayForegroundStyle()
                .frame(width: Metrics.buttonSize, height: Metrics.buttonSize)
                .glassSurface(in: Circle(), interactive: true, clear: true)
                // The glass fill takes no taps of its own.
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.isBackEnabled)
        .opacity(model.isBackEnabled ? 1 : 0.4)
        .accessibilityLabel(Text("Onboarding.Shell.Back", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Onboarding.back)
    }

    private var progressBar: some View {
        OnboardingProgressBar(fraction: model.fraction)
            .accessibilityElement()
            .accessibilityLabel(Text("Onboarding.Shell.Progress \(model.position) \(model.count)", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Onboarding.progress)
    }
}

/// A thin track filled to the reader's place on their path, in the water's own ink: white
/// over dark water, dark over water that is bright in Light mode. The building page draws a
/// heavier one for its loader.
struct OnboardingProgressBar: View {

    let fraction: Double
    /// The track's thickness: the top band's hairline, unless a page asks for more.
    var height: CGFloat = OnboardingTopBar.Metrics.progressHeight

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .opacity(0.25)
                Capsule()
                    .frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: height)
        .sceneOverlayForegroundStyle()
    }
}

// MARK: - Pinned bar

/// The bar pinned under the page, holding its controls: the one forward control, and on
/// the pages that need them a line above it and a quiet way past below it.
struct OnboardingBottomBar<Content: View>: View {

    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 12) {
            content
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

/// A page's forward control: the accent-tinted glass capsule every forward control in the
/// app wears. A clear capsule takes its colour from what is behind it, and behind this one
/// is the water, so untinted the one control a page exists to collect a tap on had no
/// colour of its own. None of the tour's controls carries the attention pulse.
///
/// **Disabled at 40%**, the style's own dimming, until the page can move on. **Busy keeps
/// its label**, hidden under the spinner, so VoiceOver and XCUITest still find a named
/// button while it waits.
///
/// Its title stays centered, with the selected companion inside the right edge. Page one's
/// Get started has no companion, so it keeps its words alone.
struct OnboardingForwardButton<Label: View>: View {

    let accessibilityID: String
    let species: Species?
    let reduceMotion: Bool
    let isEnabled: Bool
    let isBusy: Bool
    let action: () -> Void
    let label: Label

    init(
        accessibilityID: String,
        species: Species? = nil,
        reduceMotion: Bool = false,
        isEnabled: Bool = true,
        isBusy: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.accessibilityID = accessibilityID
        self.species = species
        self.reduceMotion = reduceMotion
        self.isEnabled = isEnabled
        self.isBusy = isBusy
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            ChosenCreatureLabel(species: species, title: label, reduceMotion: reduceMotion)
                .opacity(isBusy ? 0 : 1)
                .overlay {
                    if isBusy { ProgressView() }
                }
        }
        .glassButtonStyle(tint: .accentColor)
        .disabled(!isEnabled || isBusy)
        .accessibilityValue(species?.displayNameText ?? Text(verbatim: ""))
        .accessibilityIdentifier(accessibilityID)
    }
}

extension OnboardingForwardButton where Label == Text {

    init(
        titleKey: LocalizedStringKey,
        accessibilityID: String,
        species: Species? = nil,
        reduceMotion: Bool = false,
        isEnabled: Bool = true,
        isBusy: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            accessibilityID: accessibilityID,
            species: species,
            reduceMotion: reduceMotion,
            isEnabled: isEnabled,
            isBusy: isBusy,
            action: action
        ) {
            Text(titleKey, bundle: .module)
        }
    }
}

/// A quiet control in the pinned bar: the way past beside Open Health, and page one's link
/// for somebody who already pays. Small type, never hidden, and a full-height target despite
/// it, so it is as easy to hit as to read.
struct OnboardingQuietButton: View {

    let label: Text
    let accessibilityID: String
    let action: () -> Void

    init(titleKey: LocalizedStringKey, accessibilityID: String, action: @escaping () -> Void) {
        self.init(label: Text(titleKey, bundle: .module), accessibilityID: accessibilityID, action: action)
    }

    /// For a label built from more than one string, such as page one's link, whose action
    /// word is set apart from the question in front of it.
    init(label: Text, accessibilityID: String, action: @escaping () -> Void) {
        self.label = label
        self.accessibilityID = accessibilityID
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            label
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sceneOverlayForegroundStyle(secondary: true)
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Page one's controls: Get started, and Skip ahead for a recognized subscriber.
///
/// **On the page's ground rather than the water.** Page one's ground runs on under the pinned
/// bar (`OnboardingConceptGround`), white in Light mode, so the controls take the ink every
/// control takes over a bright scene: dark in Light mode, white in Dark. Declared here, around
/// the controls alone, since the water behind the rest of the tour keeps its own.
///
/// **Values rather than the store**, so the concept tests can measure page one inside the
/// shell's column with the bar it really draws.
struct OnboardingConceptControls: View {

    /// Whether to show Skip ahead under Get started.
    var canSkipAhead = false
    var onGetStarted: () -> Void = {}
    var onSkipAhead: () -> Void = {}

    var body: some View {
        Group {
            controls
        }
        .sceneOverlayBackdrop(brightInLightMode: true)
    }

    @ViewBuilder
    private var controls: some View {
        // "Get started" rather than "Next": the reference app's first button, and the first
        // step of a tour rather than of a slideshow. It keeps the id it had as Next, since
        // shipped ids stay frozen.
        OnboardingForwardButton(
            titleKey: "Onboarding.Concept.GetStarted",
            accessibilityID: AccessibilityID.Onboarding.conceptNext,
            action: onGetStarted
        )

        if canSkipAhead {
            OnboardingQuietButton(
                label: Text("Onboarding.Concept.SkipAhead \(Self.action("Onboarding.Concept.SkipAhead.Action"))", bundle: .module),
                accessibilityID: AccessibilityID.Onboarding.conceptSkipAhead,
                action: onSkipAhead
            )
        }
    }

    /// A link's action word, set apart from the question in front of it by weight, which is
    /// what says the line can be tapped. The over-water text has no accent colour to say it:
    /// the accent sinks into the water.
    private static func action(_ key: LocalizedStringKey) -> Text {
        Text(key, bundle: .module).fontWeight(.semibold)
    }
}

// MARK: - Each page's controls

/// The controls in the pinned bar for the page on screen.
///
/// **The tour's first pages keep the buttons and the ids they had**, moved out of the pages
/// into the bar. The question pages' Continue is the shell's own
/// (`AccessibilityID.Onboarding.continueButton`), and so are the companion and naming
/// pages', the meet page's Let's go, the how-it-helps and different pages' Continue and the
/// commit page's Let's go.
///
/// **Page one's Get started, every Continue and the meet page's Let's go play a haptic as they
/// are pressed** (`forwardPattern` over `forwardImpact`). It is played by the bar rather than by
/// any of the buttons, since each button goes in the same update as the press that moves the tour
/// on, and a haptic tied to a view on its way out may never play; the bar stays.
struct OnboardingStepControls: View {

    let store: StoreOf<OnboardingFeature>
    /// Stills the chosen creature's arrival on every forward button, and turns the
    /// commit page's swap from its hold button to Let's go into a plain cross-fade.
    let reduceMotion: Bool
    /// The commit page's hold, which its hold button moves (`OnboardingScreenContent`).
    @Binding var commitWater: OnboardingCommitWater
    /// The trick the commit page's companion is playing, which its hold button sets off.
    @Binding var commitCue: CreatureShowcaseView.Cue?

    /// What Get started, every Continue and the meet page's Let's go play, together: iOS's success
    /// pattern with a heavy impact under it, the pair a tank plays as it completes
    /// (`HapticsService.celebrate()`). By product call: a heavy impact alone read as too slight
    /// for the press that moves the tour on.
    static let forwardPattern: SensoryFeedback = .success
    static let forwardImpact: SensoryFeedback = .impact(weight: .heavy)

    /// Counts the presses that play it: each one plays the next.
    @State private var forwardTaps = 0

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the shell that builds the bar.
    init(
        store: StoreOf<OnboardingFeature>,
        reduceMotion: Bool,
        commitWater: Binding<OnboardingCommitWater>,
        commitCue: Binding<CreatureShowcaseView.Cue?>
    ) {
        self.store = store
        self.reduceMotion = reduceMotion
        self._commitWater = commitWater
        self._commitCue = commitCue
    }

    var body: some View {
        controls
            .sensoryFeedback(Self.forwardPattern, trigger: forwardTaps)
            .sensoryFeedback(Self.forwardImpact, trigger: forwardTaps)
    }

    @ViewBuilder
    private var controls: some View {
        switch store.step {
        case .concept:
            OnboardingConceptControls(
                canSkipAhead: store.canSkipAhead,
                onGetStarted: {
                    forwardTaps += 1
                    store.send(.nextTapped)
                },
                onSkipAhead: { store.send(.skipAheadTapped) }
            )
        case .companion:
            companionControls
        case .naming:
            // Disabled while the name is blank - an empty field, or one of spaces. The
            // words stay "Continue": the name is on the page above it. It plays the forward
            // haptic as the companion page's does, and only on a press that keeps the name, since
            // it takes none while the name is blank.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.committedCompanionName != nil
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .meet:
            // "Let's go", into an optional introduction after a drag, or straight into the
            // questions otherwise: the page asks for nothing, so there is nothing
            // to wait for. It plays the forward haptic, as every Continue does. The shell's own id, which every page built for the question tour
            // takes, whatever its button says.
            OnboardingForwardButton(
                titleKey: "Onboarding.Meet.LetsGo",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                forwardTaps += 1
                store.send(.nextTapped)
            }
        case .companionShare:
            Button {
                store.send(.shareCompanionTapped)
            } label: {
                Label {
                    if let introduction = store.companionIntroduction {
                        Text("Onboarding.CompanionShare.Action \(introduction.name)", bundle: .module)
                    } else {
                        Text("Onboarding.CompanionShare.Action.NoName", bundle: .module)
                    }
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .glassButtonStyle()
            .sceneOverlayForegroundStyle()
            .disabled(store.companionIntroduction == nil)
            .accessibilityIdentifier(AccessibilityID.Onboarding.companionShare)

            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                forwardTaps += 1
                store.send(.nextTapped)
            }
        case .goal:
            // Disabled until a goal is ticked: nothing is ticked for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.goals.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .activity:
            // Disabled until an answer is chosen: nothing is chosen for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.activity.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .obstacles:
            // Disabled until an obstacle is ticked: nothing is ticked for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.obstacles.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .howItHelps, .different:
            // "Continue", never dimmed: each page hands answers back and asks for nothing, so
            // it moves on as the pages that show something do, with `nextTapped`. The shell's
            // own id, as the meet page's Let's go takes.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                forwardTaps += 1
                store.send(.nextTapped)
            }
        case .otherApps:
            // Disabled until an answer is chosen: nothing is chosen for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.otherApps.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .otherAppsReason:
            // Disabled until a reason is chosen: nothing is chosen for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.otherAppsReason.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .source:
            // Disabled until a source is chosen: nothing is chosen for the reader.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.source.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .placement:
            // Disabled until a place is ticked: nothing is ticked for the reader. Only the
            // rows on offer count.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.offeredPlacements.isAnswered
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .healthKit:
            healthKitControls
        case .walkTime:
            // Disabled until a time of day is chosen: nothing is chosen for the reader. Busy while
            // the weather page after it reads what it needs before it arrives: whether location
            // is allowed.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isEnabled: store.walkTime != nil,
                isBusy: store.isBusy
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .weather:
            weatherControls
        case .reminders:
            remindersControls
        case .building:
            // None: the loader moves on to the plan by itself, and a control here could only
            // take the reader away from the read its last row waits for.
            EmptyView()
        case .plan:
            planControls
        case .commit:
            // The hold button until the hold is complete, and Let's go in its place once it is,
            // which finishes the tour. The hold reports its press and its release, sets off a
            // trick at every fifth of its ring, and reports itself complete as the ring fills,
            // where the companion plays the finale.
            OnboardingCommitControls(
                isFull: store.commitHold.isFull,
                name: store.keptCompanionName,
                water: $commitWater,
                reduceMotion: reduceMotion,
                species: store.companion,
                onPressBegan: { store.send(.commitHoldBegan) },
                onPressEnded: { store.send(.commitHoldEnded) },
                onTrick: { playCommitTrick(OnboardingCommitWater.tricks[$0]) },
                onFilled: {
                    playCommitTrick(OnboardingCommitWater.finale)
                    store.send(.commitFilled)
                },
                onLetsGo: { store.send(.nextTapped) }
            )
        }
    }

    /// Hands the commit page's companion `reaction` to play, under a fresh id so a trick played
    /// again after a hold let go plays again.
    private func playCommitTrick(_ reaction: Reaction) {
        commitCue = CreatureShowcaseView.Cue(id: (commitCue?.id ?? 0) + 1, reaction: reaction)
    }

    /// The weather page's controls: Continue, which presents the system location prompt or, with
    /// location already allowed, moves on - or, once iOS has declined location, before the page or
    /// in its prompt, Open Settings with Not now beside it, since iOS will not show its prompt a
    /// second time.
    @ViewBuilder
    private var weatherControls: some View {
        if store.locationAuthorization?.isDeclined == true {
            // A post-request state, so a Not now here is not the pre-request skip Guideline
            // 5.1.1(iv) forbids.
            Text("Onboarding.Weather.Disabled", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // Tinted, as the Health page's Open Health is: the forecast cannot reach the reader
            // without it, and Not now stays beside it, so this is emphasis rather than a lock. A
            // return with location on leads on by itself.
            OnboardingForwardButton(
                titleKey: "Onboarding.Weather.OpenSettings",
                accessibilityID: AccessibilityID.Onboarding.weatherOpenSettings,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                store.send(.openLocationSettingsTapped)
            }

            OnboardingQuietButton(
                titleKey: "Onboarding.Common.NotNow",
                accessibilityID: AccessibilityID.Onboarding.weatherNotNow
            ) {
                store.send(.skipTapped)
            }
        } else {
            // One neutral Continue that always leads to the system prompt, with nothing beside
            // it - the Health page's rule, and App Store Guideline 5.1.1(iv)'s. Do NOT add a Not
            // now here. Busy while the prompt is up or a read is out.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isBusy: store.isBusy
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        }
    }

    /// The reminders page's controls: Continue, which presents Apple's notification prompt or,
    /// with notifications already allowed, sets the reminder at once - or, when they were declined
    /// before the page, Open Settings with Not now beside it, since iOS will not show its prompt
    /// a second time.
    ///
    /// **What they offer is what iOS said as the reader arrived** (`notificationAuthorization`),
    /// which nothing on the page changes, so they never swap in the moment before the page
    /// slides away.
    @ViewBuilder
    private var remindersControls: some View {
        if store.notificationAuthorization == .denied {
            // The reminders sheet's own words for the same state. A post-request state, so a Not
            // now here is not the pre-request skip Guideline 5.1.1(iv) forbids.
            Text("Onboarding.Reminders.Disabled", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // Tinted, as the Health page's Open Health is, and for its reason: the choices are
            // not equal - the reminder the reader has just set cannot reach them without it - and
            // Not now stays beside it, so this is emphasis rather than a lock. Both lead on: the
            // reader's return from Settings moves the tour, with the reminder set if they turned
            // notifications on.
            OnboardingForwardButton(
                titleKey: "Onboarding.Reminders.OpenSettings",
                accessibilityID: AccessibilityID.Onboarding.remindersOpenSettings,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                store.send(.openNotificationSettingsTapped)
            }

            OnboardingQuietButton(
                titleKey: "Onboarding.Common.NotNow",
                accessibilityID: AccessibilityID.Onboarding.remindersNotNow
            ) {
                store.send(.skipTapped)
            }
        } else {
            // One neutral Continue that always leads to Apple's prompt, with nothing beside it -
            // the Health page's rule, and App Store Guideline 5.1.1(iv)'s. Busy while the prompt
            // is up, whose answer leads on to the loader by itself.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.continueButton,
                species: store.companion,
                reduceMotion: reduceMotion,
                isBusy: store.isBusy
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        }
    }

    /// Disabled until a tank is chosen, then carrying its creature inside the right edge,
    /// like every subsequent forward button. The title stays centered as the sprite arrives.
    private var companionControls: some View {
        OnboardingForwardButton(
            titleKey: "Onboarding.Common.Continue",
            accessibilityID: AccessibilityID.Onboarding.continueButton,
            species: store.companion,
            reduceMotion: reduceMotion,
            isEnabled: store.companion != nil,
            action: {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        )
    }

    @ViewBuilder
    private var healthKitControls: some View {
        if store.healthKitConnected {
            // Already granted (e.g. a Settings replay): confirm the connection and offer a
            // plain forward button instead of a request.
            //
            // "Continue": more follows - the walk-time page, or in the replay the plan page,
            // with the plan the reader's week sets on it.
            OnboardingGrantedControls(
                statusKey: "Onboarding.HealthKit.Connected",
                continueKey: "Onboarding.Common.Continue",
                continueID: AccessibilityID.Onboarding.healthKitContinue,
                species: store.companion,
                reduceMotion: reduceMotion,
                // The request too: a foreground re-probe can report the grant while Apple's
                // sheet is still answering, and this button must not start a second read on
                // top of the one that answer starts.
                isBusy: store.isBusy,
                action: {
                    forwardTaps += 1
                    store.send(.continueTapped)
                }
            )
        } else if store.healthKitAccessBlocked {
            // Access was decided earlier and steps aren't readable, so the system sheet
            // won't reappear - a request would silently no-op. Explain and route to the
            // Health app; the foreground refresh updates this page on return. (This recovery
            // state is post-request, so a "Not now" here is fine - it isn't a pre-request
            // message, which is what Guideline 5.1.1(iv) governs.)
            Text("Onboarding.HealthKit.Disabled", bundle: .module)
                .font(.subheadline)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // Tinted, like the plan page's own Open Health. It was kept clear on the
            // argument that of two equally valid choices the accent is pressure, with tint
            // to follow only on evidence the route was being missed. The evidence came: 22
            // of the first 60 real users finished the tour without readable steps, and 5 of
            // them ever fixed it. The choices are not equal for this app - nothing grows
            // without steps - and "Not now" stays beside it, so this is emphasis rather than
            // a lock.
            OnboardingForwardButton(
                titleKey: "Onboarding.HealthKit.OpenHealth",
                accessibilityID: AccessibilityID.Onboarding.healthKitOpenHealth,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                store.send(.openHealthSettingsTapped)
            }

            OnboardingQuietButton(
                titleKey: "Onboarding.Common.NotNow",
                accessibilityID: AccessibilityID.Onboarding.healthKitSkip
            ) {
                store.send(.skipTapped)
            }
        } else {
            // A single neutral "Continue" that ALWAYS leads to Apple's Health permission
            // sheet - no "Connect"/"Allow" verb on the button and no skip/exit affordance on
            // this pre-request message, so the reader always reaches the system request (App
            // Store Review Guideline 5.1.1(iv)). Declining still happens - in Apple's own
            // sheet ("Don't Allow") - and the tour moves on from every outcome, so Health
            // stays optional without an in-app skip. Do NOT add a "Not now" here: it was the
            // exact thing App Review rejected. The sheet resolving leads on, through the
            // walk-time page (and after a time the reminders page) and the loader to the plan
            // page, which carries the post-request "Not now".
            //
            // "Every outcome" includes a throw, and that half is load-bearing rather than
            // incidental: this is the one page with no skip, so a failure that left the
            // reader here would leave them with no way forward at all. It used to, and App
            // Review was the one that found it. A throw moves on at the error alert's
            // dismissal rather than immediately, so the alert is read against this page; the
            // tap is still what moves them on, just via OK instead of the sheet. If that path
            // is ever narrowed, this button needs a fallback affordance in the same change.
            //
            // In the Settings replay, where the plan page follows Health, the spinner holds
            // through the read of the reader's week after the sheet has answered, so the
            // button cannot be tapped again while the plan page is on its way.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.healthKitConnect,
                species: store.companion,
                reduceMotion: reduceMotion,
                isBusy: store.isBusy
            ) {
                forwardTaps += 1
                store.send(.connectHealthTapped)
            }
        }
    }

    @ViewBuilder
    private var planControls: some View {
        switch store.planContent {
        case .week, .noWeek:
            // "Continue", the reference's results page's own step on: to the commit page for a
            // new reader, or closing a replay, whose last page this is. It was "Done" on the pace
            // page, and keeps that button's id, as shipped ids do.
            OnboardingForwardButton(
                titleKey: "Onboarding.Common.Continue",
                accessibilityID: AccessibilityID.Onboarding.planContinue,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                forwardTaps += 1
                store.send(.continueTapped)
            }
        case .noSteps:
            // The page's whole job when no steps came back, so it takes the accent like
            // every forward control in the tour. Health cannot be asked again - its sheet
            // shows once - so the Health app is the only route, and the foreground re-read
            // (`refreshPermissionStatus`) is what brings the week's plan in when the reader
            // comes back with Steps on.
            OnboardingForwardButton(
                titleKey: "Onboarding.HealthKit.OpenHealth",
                accessibilityID: AccessibilityID.Onboarding.planOpenHealth,
                species: store.companion,
                reduceMotion: reduceMotion
            ) {
                store.send(.openHealthSettingsTapped)
            }

            // The way past. Quieter than Open Health, never hidden: it is what keeps this
            // page an ask rather than a lock (see `OnboardingPlanScreen`). It leads where the
            // page's Continue does.
            OnboardingQuietButton(
                titleKey: "Onboarding.Common.NotNow",
                accessibilityID: AccessibilityID.Onboarding.planNotNow
            ) {
                store.send(.skipTapped)
            }
        }
    }
}

/// The Health page's controls when access is **already granted**: a green confirmation
/// line and a single forward button, in place of the request, so a replayed tour doesn't
/// prompt for access the reader has already given.
private struct OnboardingGrantedControls: View {

    let statusKey: LocalizedStringKey
    let continueKey: LocalizedStringKey
    let continueID: String
    var species: Species? = nil
    var reduceMotion: Bool = false
    /// While Apple's sheet is still answering, or in the Settings replay while the reader's week
    /// is read on the way to the plan page.
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Label {
                Text(statusKey, bundle: .module)
                    .sceneOverlayForegroundStyle()
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            .font(.headline)

            OnboardingForwardButton(
                titleKey: continueKey,
                accessibilityID: continueID,
                species: species,
                reduceMotion: reduceMotion,
                isBusy: isBusy,
                action: action
            )
        }
    }
}

// MARK: - Moving between pages

/// The move from one page to the next: a horizontal push, and a cross-fade under Reduce
/// Motion.
///
/// **A full-width push, both pages moving together**, so the one arriving never overlaps
/// the one leaving. Both are transparent over the same water, and any overlap would lay one
/// page's text over the other's.
///
/// **It reads the move's direction off the store, when a page leaves as well as when one
/// arrives.** SwiftUI takes a leaving page off with the transition it was last drawn with,
/// and a page is last drawn before the move that removes it - so a page that came in going
/// forward would leave going forward too, even when the back arrow removed it, sliding out
/// on the side the page coming back slides in from. The store is a reference, so the
/// transition a page was last drawn with still reads the move under way.
struct OnboardingPushTransition: Transition {

    let store: StoreOf<OnboardingFeature>
    /// How far a page travels: the width of the tour and the side safe areas beside it, so it
    /// leaves the screen entirely.
    let width: CGFloat
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(x: reduceMotion ? 0 : offset(for: phase))
            .opacity(reduceMotion && !phase.isIdentity ? 0 : 1)
    }

    private func offset(for phase: TransitionPhase) -> CGFloat {
        // Forward, the next page waits on the right and the one leaving goes left; back,
        // the other way round.
        let ahead = store.moveDirection == .forward ? width : -width
        switch phase {
        case .willAppear: return ahead
        case .identity: return 0
        case .didDisappear: return -ahead
        }
    }
}
