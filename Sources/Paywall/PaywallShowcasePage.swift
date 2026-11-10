import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import GlanceShowcase
import Models
import Onboarding
import Progression
import SharedUI
import SwiftUI
import WidgetKit
import Widgets
import WidgetGuideUI

/// The guided flow's "Try Pixfin for free" page, between the walk page and the
/// prices: Brainrot's and Cal AI's "try it" page, a looping picture of the app with the
/// reader's own companion in it, over "No payment due now" and "Try for $0.00", which leads on
/// to the prices and buys nothing.
///
/// **One loop, a day in the life of the reader's first tank** (`PaywallShowcaseBeat`): a phone
/// rises in on the companion's tank on its first day; a walk closes today's ring and the creature
/// takes its first stage-up; the camera pushes into the ring, Cal AI's zoom, and back out; the
/// phone turns to a resting Home Screen with the medium widget and the camera pushes into that;
/// the camera pulls back out as the Home Screen's widget grows to the large one, then the
/// extra-large one, each under a sunny sky (on an iPad or a Duo, whose Home Screens hold one
/// size, the phone fades and each stands alone in its place); the phone slides away for the wrist, the same tank on the watch; it
/// comes back with the walk reminder landing at the reader's own walk time; and the creature
/// grows up. The order puts the watch first for a reader who said on the tour that the companion
/// should live there and not on the Home Screen.
///
/// **Every picture is one the app already draws**, from one snapshot of one tank: the tank tab
/// as page one and the prices page's phone draw it (`CompanionTankPhoneScreen`), the widget as
/// the widget how-to draws it on its Home Screen (`HomeScreenWidgetPicture`), the watch as the
/// placement page draws it (`WatchGlanceMockup`), and the reminder as the tour's reminders page
/// draws it (`OnboardingReminderPreview`). The stage-ups are the tank's own flourish, which the
/// creature plays whenever its stage changes.
///
/// **Under Reduce Motion nothing slides or zooms**: the beats cross-fade in place, held longer.
/// VoiceOver reads the loop as one sentence. The loop runs only while the scene is active.
struct PaywallShowcasePage: View {

    let store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    let statusBarBottom: CGFloat
    let homeIndicatorOverlap: CGFloat
    /// The beat the loop starts on, and the one it holds on when it does not run: the snapshot
    /// suites pass each beat in turn.
    var initialBeat: PaywallShowcaseBeat = .arrive
    /// Whether the loop moves on by itself. Off in the snapshot suites.
    var animates: Bool = true
    /// The device drawn, pinned by the snapshot suites; `nil` draws the reader's own.
    var pinnedDevice: MockupDevice? = nil

    @SharedReader(.onboardingProfile) private var profile: OnboardingProfile
    @Dependency(\.date.now) private var now
    @Environment(\.scenePhase) private var scenePhase
    /// The body style's size at the reader's text size, which `PaywallPageScale` grows the page
    /// less for.
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @State private var beat: PaywallShowcaseBeat?
    /// The posture an iPhone Duo's hinge reports, which the drawn device follows as it folds.
    @State private var duoPosture: DuoPosture?

    /// The device drawn: the reader's own, an iPhone Duo folded or open as they hold it.
    private var device: MockupDevice {
        pinnedDevice ?? MockupDevice.current(duoPosture: duoPosture)
    }

    private var currentBeat: PaywallShowcaseBeat { beat ?? initialBeat }

    private var companionName: String? {
        store.chosenName ?? store.chosenSpecies?.defaultCompanionName
    }

    private var dailyGoal: Int { store.stepPace?.dailyGoal ?? store.starterGoal }

    private var sequence: [PaywallShowcaseBeat] {
        PaywallShowcaseBeat.sequence(
            placements: store.tourPlacements ?? profile.placements ?? [],
            hasExtraLargeWidget: PaywallShowcaseStage.extraLargeWidget(on: device) != nil
        )
    }

    var body: some View {
        // On an iPad the title and the bar are drawn larger, at the scale the plan page before
        // this one is drawn at (`PaywallWalkPage.scaleReferenceRoom`), so the button keeps
        // the width and the size it had there. The stage takes what is left.
        GeometryReader { screen in
            let scale = PaywallPageScale.scale(
                width: screen.size.width,
                room: screen.size.height - max(0, statusBarBottom),
                referenceRoom: PaywallWalkPage.scaleReferenceRoom,
                textGrowth: bodySize / 17
            )
            content(scale: scale)
                .environment(\.paywallPageScale, scale)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.showcase)
        .onHingePostureChange { duoPosture = $0 }
        .task(id: TaskKey(active: scenePhase == .active, animates: animates)) {
            guard animates, scenePhase == .active else { return }
            await runLoop()
        }
    }

    private func content(scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            title
                .padding(.horizontal, 24 * scale)
                .padding(.top, max(0, statusBarBottom) + 8 * scale)

            GeometryReader { stage in
                PaywallShowcaseStage(
                    beat: currentBeat,
                    species: store.drawnCompanion,
                    journeyID: store.drawnCompanionJourneyID,
                    name: companionName ?? "",
                    goal: dailyGoal,
                    reduceMotion: reduceMotion,
                    now: now,
                    device: device,
                    size: stage.size
                )
                // A fold or an unfold redraws the device rather than morphing one into the other.
                .id(device)
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stageLabel)
            .accessibilityIdentifier(AccessibilityID.Paywall.showcaseStage)

            bottomBar(scale: scale)
        }
    }

    /// What lets the loop restart when the scene comes back, without restarting it on every
    /// other change.
    private struct TaskKey: Hashable {
        let active: Bool
        let animates: Bool
    }

    // MARK: The loop

    /// Steps through the sequence for as long as the page is up and the scene active. Each beat
    /// is held for its own time, longer under Reduce Motion, where nothing moves to watch.
    private func runLoop() async {
        let beats = sequence
        var index = beats.firstIndex(of: currentBeat) ?? 0
        while !Task.isCancelled {
            let hold = beats[index].hold * (reduceMotion ? 1.4 : 1)
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled else { return }
            index = (index + 1) % beats.count
            let next = beats[index]
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.5)) { beat = next }
            } else if next == .arrive {
                // The loop starts again from below, with nothing to animate from.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { beat = .offstage }
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.smooth(duration: 0.8)) { beat = next }
            } else {
                withAnimation(.smooth(duration: next.moveDuration)) { beat = next }
            }
        }
    }

    // MARK: The title

    /// "Try Pixfin for free", the last two words in the accent, as Brainrot writes its own. The
    /// page's title, so it takes VoiceOver's focus when the page arrives.
    private var title: some View {
        Text("Paywall.Showcase.Title \(Text("Paywall.Showcase.Title.ForFree", bundle: .module).foregroundStyle(Color.accentColor))", bundle: .module)
            .paywallFont(.title2, weight: .bold)
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focusedStep, equals: .showcase)
    }

    // MARK: The bar

    /// "🐠 No payment due now" over "Try for $0.00", Brainrot's pair. Without a free week left
    /// on this Apple ID the line says the subscription can be cancelled and the button is the
    /// flow's Continue: neither may promise a trial StoreKit has said there is none of.
    private func bottomBar(scale: CGFloat) -> some View {
        VStack(spacing: 14 * scale) {
            HStack(spacing: 6 * scale) {
                // The app's own creature, as on the prices page, where Brainrot puts its brain.
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Group {
                    if store.showcaseOffersTrial {
                        Text("Paywall.Showcase.NoPaymentDue", bundle: .module)
                    } else {
                        Text("Paywall.Plans.CancelAnytime", bundle: .module)
                    }
                }
                .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)

            Button {
                store.send(.nextTapped)
            } label: {
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: buttonTitle,
                    reduceMotion: reduceMotion,
                    scale: scale
                )
                .paywallButtonLabel()
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.showcaseContinue)
        }
        .frame(maxWidth: 504 * scale)
        .padding(.horizontal, 18 * scale)
        .padding(.top, 10 * scale)
        .padding(.bottom, max(12 * scale, homeIndicatorOverlap + 4))
    }

    private var buttonTitle: Text {
        store.showcaseOffersTrial
            ? Text("Paywall.Showcase.TryFor \(store.trialStartPrice)", bundle: .module)
            : Text("Paywall.Guided.Continue", bundle: .module)
    }

    /// The loop in a sentence, for VoiceOver, which cannot watch it.
    private var stageLabel: Text {
        if let companionName {
            Text("Paywall.Showcase.Accessibility \(companionName)", bundle: .module)
        } else {
            Text("Paywall.Showcase.Accessibility.NoName", bundle: .module)
        }
    }
}

// MARK: - The beats

/// One moment of the showcase's loop: what the stage shows, where its camera is, and how far the
/// reader's tank has got. `offstage` is the frame before `arrive`, the phone below the stage, so
/// the loop can start again from below without the camera sweeping back across it.
enum PaywallShowcaseBeat: Hashable, CaseIterable, Sendable {
    case offstage
    /// The phone rises in on the tank's first day, nothing walked.
    case arrive
    /// A walk: today's ring closes and the creature takes its first stage-up.
    case walk
    /// Cal AI's zoom into the ring and the goal it met.
    case zoomGoal
    /// Back out, days later, the creature a stage from grown.
    case daysLater
    /// The phone turns to the Home Screen with the medium widget on it.
    case widget
    /// The zoom into the widget.
    case zoomWidget
    /// The large widget on the Home Screen in the medium one's place.
    case widgetLarge
    /// The extra-large widget in the large one's place: iOS 27's portrait tile on an iPhone,
    /// the wide one on an iPad.
    case widgetExtraLarge
    /// The phone away to the left, the watch in its place.
    case watch
    /// The phone back on the tank, the walk reminder landing over it.
    case reminder
    /// The creature grows up: the bar full, its last stage.
    case grownUp

    /// The loop, in order. The watch leads the widget for a reader who put the companion on
    /// their wrist and not on their Home Screen, so the place they chose is the first they see.
    /// The widgets run medium, large, extra-large; the last is left out on a device whose
    /// system has no extra-large tile (an iPhone before iOS 27).
    static func sequence(
        placements: Set<OnboardingProfile.Placement>,
        hasExtraLargeWidget: Bool = true
    ) -> [PaywallShowcaseBeat] {
        let watchFirst = placements.contains(.watch) && !placements.contains(.homeScreen)
        let widgets: [PaywallShowcaseBeat] = [.widget, .zoomWidget, .widgetLarge]
            + (hasExtraLargeWidget ? [.widgetExtraLarge] : [])
        let glances: [PaywallShowcaseBeat] = watchFirst
            ? [.watch] + widgets
            : widgets + [.watch]
        return [.arrive, .walk, .zoomGoal, .daysLater] + glances + [.reminder, .grownUp]
    }

    /// How long the beat stays on screen before the next.
    var hold: Double {
        switch self {
        case .offstage:   0
        case .arrive:     1.4
        case .walk:       2.6
        case .zoomGoal:   2.2
        case .daysLater:  1.8
        case .widget:     1.2
        case .zoomWidget: 2.2
        case .widgetLarge: 2.4
        case .widgetExtraLarge: 2.6
        case .watch:      2.6
        case .reminder:   2.8
        case .grownUp:    3.0
        }
    }

    /// How long the camera takes to get here.
    var moveDuration: Double {
        switch self {
        case .zoomGoal, .zoomWidget: 0.9
        case .watch, .reminder, .widgetLarge, .widgetExtraLarge: 0.75
        default:                     0.6
        }
    }

    /// Which screen the phone shows.
    var showsHomeScreen: Bool {
        self == .widget || self == .zoomWidget || self == .widgetLarge || self == .widgetExtraLarge
    }

    /// Where the tank has got, as a share of the first tank's budget, and today's walk as a
    /// share of its goal, and which day of the tank it is.
    func progress(goal: Int, species: Species) -> CompanionTankProgress {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let segments = max(1, species.stageCount - 1)
        let perStage = budget / segments
        // A few steps past each line, so the stage it shows is certainly the one crossed.
        func past(_ stages: Int) -> Int { min(budget, perStage * stages + 120) }
        switch self {
        case .offstage, .arrive:
            return .init(tankSteps: 0, walkSteps: 0, walkGoal: goal, dayNumber: 1)
        case .walk, .zoomGoal:
            return .init(tankSteps: past(1), walkSteps: goal, walkGoal: goal, dayNumber: 1)
        case .daysLater, .widget, .zoomWidget, .widgetLarge, .widgetExtraLarge, .watch:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal * 3 / 4, walkGoal: goal, dayNumber: 4)
        case .reminder:
            return .init(tankSteps: past(max(1, segments - 1)), walkSteps: goal / 5, walkGoal: goal, dayNumber: 5)
        case .grownUp:
            return .init(tankSteps: budget, walkSteps: goal, walkGoal: goal, dayNumber: 5)
        }
    }
}

// MARK: - The stage

/// The showcase's picture for one beat: the phone, the watch and the reminder, placed by the
/// beat's camera in a stage of `size`. Every move between two beats is SwiftUI animating these
/// placements, so the stage holds no clock of its own.
struct PaywallShowcaseStage: View {

    let beat: PaywallShowcaseBeat
    let species: Species?
    let journeyID: Journey.ID?
    let name: String
    let goal: Int
    let reduceMotion: Bool
    let now: Date
    /// The reader's device, whose drawing, tank layout and Home Screen the stage shows.
    let device: MockupDevice
    let size: CGSize

    /// What each zoom fills the stage with, in points of `device.screen`: the steps panel with
    /// today's ring, and the widget.
    private var goalFocus: CGRect { CompanionTankPhoneScreen.walkPanelFrame(on: device) }
    private var widgetFocus: CGRect {
        HomeScreenWidgetPicture.widgetFrame(on: device, size: homeScreenWidgetSize)
    }

    /// Whether the larger widgets are placed on the Home Screen: on an iPhone, whose Home
    /// Screen the app draws at every size. An iPad's and a Duo's hold one size, so there the
    /// larger ones stand alone on the stage instead.
    private var placesLargerWidgets: Bool { device == .iPhone }

    /// The size the Home Screen holds the widget at on this beat.
    private var homeScreenWidgetSize: HomeScreenWidgetPicture.Size {
        guard placesLargerWidgets else { return .medium }
        switch beat {
        case .widgetLarge:      return .large
        case .widgetExtraLarge: return .extraLarge
        default:                return .medium
        }
    }

    var body: some View {
        if let species {
            let progress = beat.progress(goal: goal, species: species)
            let snapshot = CompanionTankPhoneScreen.snapshot(
                species: species,
                journeyID: journeyID,
                name: name,
                progress: progress,
                now: now
            )
            // Every widget the loop shows is drawn under a sunny sky, whatever the reader's.
            let widget = TankWidgetEntry.illustrativeSunny(date: now, snapshot: snapshot)
            let width = phoneWidth
            let shot = camera(phoneWidth: width)
            ZStack {
                phone(species: species, progress: progress, widget: widget)
                    .frame(width: width, height: width / aspect)
                    .scaleEffect(shot.phoneScale)
                    .offset(shot.phoneOffset)
                    .opacity(shot.phoneOpacity)

                if placesLargerWidgets {
                    // On the Home Screen instead.
                } else if beat == .widgetLarge {
                    widgetTile(widget, family: .systemLarge, canvas: TankWidgetShowcase.largeCanvas)
                        .transition(tileTransition)
                } else if beat == .widgetExtraLarge, let extraLarge = Self.extraLargeWidget(on: device) {
                    widgetTile(widget, family: extraLarge.family, canvas: extraLarge.canvas)
                        .transition(tileTransition)
                }

                WatchGlanceMockup(snapshot: snapshot, width: watchWidth)
                    .offset(x: shot.watchOffsetX)
                    .opacity(shot.watchOpacity)

                OnboardingReminderPreview(species: species, name: name.isEmpty ? nil : name, goal: goal)
                    .frame(maxWidth: min(size.width - 32, 420))
                    .offset(y: shot.reminderOffsetY)
                    .opacity(shot.reminderOpacity)
                    .environment(\.dynamicTypeSize, .large)
            }
            .frame(width: size.width, height: size.height)
        }
    }

    // MARK: The pictures

    @ViewBuilder
    private func phone(species: Species, progress: CompanionTankProgress, widget: TankWidgetEntry) -> some View {
        DeviceMockup(device) {
            ZStack {
                CompanionTankPhoneScreen(
                    species: species,
                    journeyID: journeyID,
                    name: name,
                    reduceMotion: reduceMotion,
                    now: now,
                    progress: progress,
                    device: device
                )
                .opacity(beat.showsHomeScreen ? 0 : 1)

                if beat.showsHomeScreen {
                    // A new size is a new Home Screen, which cross-fades in as the camera moves.
                    HomeScreenWidgetPicture(device: device, widget: widget, size: homeScreenWidgetSize)
                        .id(homeScreenWidgetSize)
                        .transition(.opacity)
                }
            }
            .frame(width: device.screen.width, height: device.screen.height)
        }
    }

    /// The extra-large tile `device` has, with its canvas: iOS 27's portrait tile on an
    /// iPhone (a Duo included), the wide one on an iPad, and none on an iPhone before iOS 27.
    static func extraLargeWidget(on device: MockupDevice) -> (family: WidgetFamily, canvas: CGSize)? {
        if device == .iPad {
            return (.systemExtraLarge, TankWidgetShowcase.extraLargeCanvas)
        }
        if #available(iOS 27.0, *) {
            return (.systemExtraLargePortrait, TankWidgetShowcase.extraLargePortraitCanvas)
        }
        return nil
    }

    /// A widget alone on the stage: the shipped widget at its family's canvas, cut to a
    /// widget's corners, as large as the stage holds it.
    private func widgetTile(_ entry: TankWidgetEntry, family: WidgetFamily, canvas: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let fit = min(
            (size.width - 32) / canvas.width,
            (size.height - 24) / canvas.height,
            1.5
        )
        return TankWidgetShowcase(entry: entry, family: family)
            // The widget's own look whatever the screen's, as on the Home Screen: its type is
            // white over its journey's dark palette.
            .environment(\.colorScheme, .dark)
            // Held to the default text size, as the canvas does not grow with the words.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(width: canvas.width, height: canvas.height)
            .clipShape(shape)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            .scaleEffect(fit)
            .frame(width: size.width, height: size.height)
    }

    /// The widgets come and go in place; outside Reduce Motion each rises a little as it comes.
    private var tileTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9))
    }

    // MARK: The camera

    /// The drawing's width over its height: a phone's tall one, an iPad's, a folded Duo's, or an
    /// open Duo's nearly square one.
    private var aspect: CGFloat { device.size.width / device.size.height }

    /// The device, as large as the stage holds it whole, with a little room round it, and never
    /// past its full size, where it would be drawn soft. A phone takes most of the stage's width;
    /// the wider drawings are held by its height.
    private var phoneWidth: CGFloat {
        min(size.width * 0.74, (size.height - 24) * aspect, device.size.width)
    }

    private var watchWidth: CGFloat {
        min(size.width * 0.62, (size.height - 24) * WatchGlanceMockup.aspectRatio, 300)
    }

    private struct Camera {
        var phoneScale: CGFloat = 1
        var phoneOffset: CGSize = .zero
        var phoneOpacity: Double = 1
        var watchOffsetX: CGFloat = 0
        var watchOpacity: Double = 0
        var reminderOffsetY: CGFloat = 0
        var reminderOpacity: Double = 0
    }

    /// Where everything stands on this beat. Under Reduce Motion the phone never moves or
    /// scales; the watch and the reminder fade in where they stand.
    private func camera(phoneWidth: CGFloat) -> Camera {
        var camera = Camera()
        let phoneHeight = phoneWidth / aspect
        let offstageX = size.width / 2 + phoneWidth
        camera.watchOffsetX = reduceMotion ? 0 : offstageX
        camera.reminderOffsetY = reduceMotion ? -size.height * 0.28 : -size.height / 2 - 120

        switch beat {
        case .offstage:
            camera.phoneOffset = CGSize(width: 0, height: size.height / 2 + phoneHeight / 2 + 40)
        case .arrive, .walk, .daysLater, .widget, .grownUp:
            break
        case .zoomGoal:
            zoom(&camera, on: goalFocus, phoneWidth: phoneWidth, toWidth: size.width * 1.05)
        case .zoomWidget:
            zoom(&camera, on: widgetFocus, phoneWidth: phoneWidth, toWidth: size.width * 0.96)
        case .widgetLarge, .widgetExtraLarge:
            if placesLargerWidgets {
                // The camera pulls back out: a large or extra-large widget is big enough to read
                // on the whole phone, and the phone around it shows it is on the Home Screen.
                break
            }
            // The phone fades where the zoom left it, so the larger widget takes the medium
            // one's place rather than the phone's.
            zoom(&camera, on: widgetFocus, phoneWidth: phoneWidth, toWidth: size.width * 0.96)
            camera.phoneOpacity = 0
        case .watch:
            // Out of sight before it moves, so a phone faded behind the widgets never shows
            // sliding away.
            camera.phoneOpacity = 0
            if !reduceMotion {
                camera.phoneOffset = CGSize(width: -offstageX, height: 0)
            }
            camera.watchOffsetX = 0
            camera.watchOpacity = 1
        case .reminder:
            camera.reminderOffsetY = -size.height * 0.28
            camera.reminderOpacity = 1
        }
        if reduceMotion {
            camera.phoneScale = 1
            camera.phoneOffset = .zero
        }
        return camera
    }

    /// Cal AI's push-in: scales the device so `focus` - a rectangle on its screen - spans
    /// `toWidth` of the stage, as far as the stage's height allows, and moves it so the
    /// rectangle's middle lands in the stage's middle.
    private func zoom(_ camera: inout Camera, on focus: CGRect, phoneWidth: CGFloat, toWidth: CGFloat) {
        let unit = phoneWidth / device.size.width
        let origin = device.screenOrigin
        let byWidth = toWidth / (focus.width * unit)
        let byHeight = (size.height * 0.9) / (focus.height * unit)
        let scale = max(1, min(byWidth, byHeight))
        // The focus's middle measured from the drawing's centre, in stage points before the zoom.
        let fromCentre = CGSize(
            width: (origin.x + focus.midX - device.size.width / 2) * unit,
            height: (origin.y + focus.midY - device.size.height / 2) * unit
        )
        camera.phoneScale = scale
        camera.phoneOffset = CGSize(width: -fromCentre.width * scale, height: -fromCentre.height * scale)
    }
}
