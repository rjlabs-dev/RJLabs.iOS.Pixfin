import ComposableArchitecture
import CreatureSimulation
import Diver
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - The visit

extension TankFeature {

    /// The diving buddy's visit to the tank: it peeks in over the steps panel (over the stats
    /// card on a completed tank), says one line beside it, and leaves. A visitor: the creature
    /// stays the star, and nothing on the tank waits for the buddy.
    struct DiverVisit: Equatable {

        /// What the buddy came for.
        enum Moment: String, Equatable, Sendable {
            /// The first look of the day at a running tank.
            case hello
            /// Today's walking goal met, with the creature's loop-the-loop.
            case goalMet = "goal_met"
            /// A stage-up starting in front of somebody; one visit stays through a run of them.
            case stageUp = "stage_up"
            /// The completed tank, from its completion bloom on. The one visit that stays.
            case completed

            /// The picker's moment for this visit's first line.
            var lineMoment: DiverMoment {
                switch self {
                case .hello: .hello
                case .goalMet: .goalMet
                case .stageUp: .stageUp
                case .completed: .completed
                }
            }

            var pose: DiverPose {
                switch self {
                case .hello, .stageUp: .wave
                // An arm up and across, ready for the high five the loop ends on.
                case .goalMet: .highFive
                case .completed: .raised
                }
            }

            var expression: DiverExpression {
                switch self {
                case .hello, .goalMet: .happy
                case .stageUp: .amazed
                case .completed: .cheering
                }
            }

            /// Whether the visit stays rather than leaving once its line is read.
            var stays: Bool { self == .completed }
        }

        /// Where the visit is.
        enum Phase: Equatable, Sendable {
            /// Rising into place from behind the panel; the line waits for it.
            case arriving
            /// In place, its line coming in and being read.
            case talking
            /// Ducking back down behind the panel.
            case leaving
        }

        /// Numbers the visit within the process, so a timer left from an earlier visit changes
        /// nothing.
        let id: Int
        /// The tank the visit came to. A visit never outlives it.
        let tankID: UUID
        var moment: Moment
        var line: DiverLine
        var phase: Phase
        /// Whether the wait before it leaves is running: started once its line is in, and for a
        /// stage-up once the stage-ups are over; restarted by a tap's new line.
        var isDepartureScheduled: Bool

        var pose: DiverPose { moment.pose }
        var expression: DiverExpression { moment.expression }
    }

    /// How long the diver takes to rise into place; its line waits this long before its first
    /// word.
    static let diverArrival: Duration = .milliseconds(700)
    /// How long it takes to duck back down behind the panel.
    static let diverDeparture: Duration = .milliseconds(450)
    /// How long a read line stays up before the diver leaves, on top of the shared reveal's own
    /// reading time.
    static let diverHold = 2.0
}

// MARK: - When a visit may begin

extension TankFeature.State {

    /// The daily cheer's conditions, without the walk or its readable steps: a tank somebody
    /// can see, with nothing over it, once HealthSync has answered either way, and not while the
    /// first tank's greeting is still waiting to begin.
    ///
    /// Readable steps are not needed. Without them the buddy still says hello, and its hello is
    /// the one that points at the connect note (`DiverLine.stepsAccessNeeded`); the goal's
    /// visit needs them anyway, through the cheer, and a stage-up or a completion only comes
    /// from steps that were read.
    var canStartDiverVisit: Bool {
        hasStepsAccessAnswer
            && canAnimateScene
            && isTankUncovered
            && (firstTankGreeting == nil || firstTankGreeting?.phase == .prompt)
    }

    /// A stage-up is playing on a running tank, or the bar has just stopped at its line to
    /// raise one: the moment the buddy peeks in, a beat ahead of the transformation.
    var isStageUpInSight: Bool {
        guard phase == .active else { return false }
        if simulation.activeStageTransition != nil { return true }
        if case .holding(_?)? = stepsBarTravel?.phase { return true }
        return false
    }

    /// Whether today's met goal is still to be cheered, which the day's hello waits for so the
    /// goal's visit can take its place.
    func isDailyWalkCheerDue(today: DayKey) -> Bool {
        guard let walk = dailyWalk else { return false }
        return walk.isMet && walk.day == today && dailyWalkCheeredDay != walk.day.compactValue
    }
}

// MARK: - The reducer's part

extension TankFeature {

    /// Starts, keeps and ends the diving buddy's visits, asked after every action the cheer's
    /// way, so no path to a moment needs a hook of its own.
    ///
    /// In order: a visit nobody can see any more goes (a tank out of sight, a different tank, a
    /// completed tank's visit once a new tank has started); a completed tank gets its visit;
    /// a stage-up in sight gets one, or keeps the one already there from leaving; a stage-up's
    /// visit starts its wait to leave once the stage-ups are over; and otherwise the day's
    /// hello, on the first look of the day with nothing else going on.
    func reconcileDiverVisit(state: inout State) -> Effect<Action> {
        if let visit = state.diverVisit,
           visit.tankID != state.currentTank?.id
            || !state.canAnimateScene
            || (visit.moment == .completed && state.phase != .completed) {
            return endDiverVisit(state: &state)
        }

        switch state.phase {
        case .empty:
            return .none
        case .completed:
            // Arrives with the completion bloom, and on every later look at the completed tank,
            // whose bloom replays.
            guard state.diverVisit?.moment != .completed, state.canStartDiverVisit else { return .none }
            return beginDiverVisit(.completed, state: &state)
        case .active:
            break
        }

        if state.isStageUpInSight {
            if var visit = state.diverVisit, visit.moment == .stageUp {
                // The next stage-up of a run: the visit already here stays for it.
                guard visit.isDepartureScheduled || visit.phase == .leaving else { return .none }
                visit.isDepartureScheduled = false
                if visit.phase == .leaving { visit.phase = .talking }
                state.diverVisit = visit
                return .cancel(id: CancelID.diverDeparture)
            }
            guard state.canStartDiverVisit else { return .none }
            return beginDiverVisit(.stageUp, state: &state)
        }

        if let visit = state.diverVisit {
            // A stage-up's visit leaves once the last stage-up owed is over, whether or not the
            // bar still has scenery to travel through.
            guard
                visit.moment == .stageUp,
                visit.phase == .talking,
                !visit.isDepartureScheduled,
                state.stepsBarTravel == nil || state.pendingStageAdvances.isEmpty
            else { return .none }
            return scheduleDiverDeparture(state: &state)
        }

        return sayDiverHelloIfDue(state: &state)
    }

    /// The day's hello: the first look of the day at a running tank, once the first tank's
    /// greeting is over and with nothing else going on - no travel, no reaction, no stage-up,
    /// and no met goal waiting to be cheered, whose visit takes the hello's place.
    private func sayDiverHelloIfDue(state: inout State) -> Effect<Action> {
        guard
            state.canStartDiverVisit,
            state.firstTankGreeting == nil,
            state.stepsBarTravel == nil,
            !state.drawnTankLags,
            state.pendingStageAdvances.isEmpty,
            state.simulation.activeReaction == nil,
            state.simulation.activeStageTransition == nil
        else { return .none }
        // Read last, once everything cheaper has said yes.
        let today = DayKey(now)
        guard
            state.diverHelloDay != today.compactValue,
            !state.isDailyWalkCheerDue(today: today)
        else { return .none }
        state.$diverHelloDay.withLock { $0 = today.compactValue }
        return beginDiverVisit(.hello, state: &state)
    }

    /// The hello's line: the story's next part, or - while the connect note is under the bar,
    /// steps not reaching the tank - the line that points at it. That one is said in the
    /// story's place and leaves the story where it was, so nothing of it is skipped once steps
    /// arrive. Read off the note rather than off the access itself, so the buddy never mentions
    /// a note the screen is not showing.
    private func diverHelloLine(state: inout State) -> DiverLine {
        guard state.showsStepsConnectPrompt, let name = state.currentTank?.companionName else {
            return pickDiverLine(.hello, state: &state)
        }
        return .stepsAccessNeeded(name: name)
    }

    /// Begins a visit for `moment`, picking its line. A visit already on screen and not on its
    /// way out takes the moment on in place - a new line, pose and face, without rising again -
    /// so there is never more than one buddy.
    func beginDiverVisit(_ moment: DiverVisit.Moment, state: inout State) -> Effect<Action> {
        #if DEBUG
        // Marketing capture freezes a curated tank, and the buddy is not in its frames. Checked
        // here, where a visit would begin, rather than on every action.
        if UITestLaunchArgument.screenshotPose.isEnabled { return .none }
        #endif
        guard let tankID = state.currentTank?.id else { return .none }
        let line = moment == .hello
            ? diverHelloLine(state: &state)
            : pickDiverLine(moment.lineMoment, state: &state)

        if var visit = state.diverVisit, visit.tankID == tankID, visit.phase != .leaving {
            visit.moment = moment
            visit.line = line
            visit.isDepartureScheduled = false
            state.diverVisit = visit
            let shown: Effect<Action> = .send(.diverVisitShown(visitID: visit.id))
            // In place and talking already: a hello or a goal's visit reads its new line and
            // leaves after it. A stage-up's waits for its stage-ups; a completed tank's stays.
            guard visit.phase == .talking, moment == .hello || moment == .goalMet else {
                return .merge(shown, .cancel(id: CancelID.diverDeparture))
            }
            return .merge(shown, scheduleDiverDeparture(state: &state))
        }

        state.diverVisitCount += 1
        let id = state.diverVisitCount
        state.diverVisit = DiverVisit(
            id: id,
            tankID: tankID,
            moment: moment,
            line: line,
            phase: .arriving,
            isDepartureScheduled: false
        )
        return .merge(
            .send(.diverVisitShown(visitID: id)),
            .cancel(id: CancelID.diverDeparture),
            .run { [clock] send in
                try await clock.sleep(for: Self.diverArrival)
                await send(.diverArrived(visitID: id))
            }
            .cancellable(id: CancelID.diverArrival, cancelInFlight: true)
        )
    }

    /// Starts the wait before the visit leaves: the shared word reveal's time to bring the line
    /// in and read it, and a short hold. Replaces a wait already running, which is how a tap's
    /// new line gets its own time.
    func scheduleDiverDeparture(state: inout State) -> Effect<Action> {
        guard var visit = state.diverVisit, !visit.moment.stays else { return .none }
        visit.isDepartureScheduled = true
        state.diverVisit = visit
        let words = RevealedWords(visit.line.text(locale: locale)).count
        let reading = WordRevealRenderer.readingTime(
            words: words,
            reveals: !state.reduceMotion,
            reduceMotion: state.reduceMotion
        )
        let wait = Duration.seconds(reading + Self.diverHold)
        let id = visit.id
        return .run { [clock] send in
            try await clock.sleep(for: wait)
            await send(.diverDepartureDue(visitID: id))
        }
        .cancellable(id: CancelID.diverDeparture, cancelInFlight: true)
    }

    /// Ends the visit on the spot, with its timers.
    private func endDiverVisit(state: inout State) -> Effect<Action> {
        state.diverVisit = nil
        return .merge(.cancel(id: CancelID.diverArrival), .cancel(id: CancelID.diverDeparture))
    }

    /// The visit's own actions.
    func reduceDiverVisit(state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .diverVisitShown:
            // Reported, not acted on - see the analytics map.
            return .none

        case let .diverArrived(visitID):
            guard var visit = state.diverVisit, visit.id == visitID, visit.phase == .arriving else {
                return .none
            }
            visit.phase = .talking
            state.diverVisit = visit
            // A stage-up's visit starts its wait when its stage-ups are over, which the check
            // after this action decides; a completed tank's stays.
            guard visit.moment == .hello || visit.moment == .goalMet else { return .none }
            return scheduleDiverDeparture(state: &state)

        case let .diverDepartureDue(visitID):
            guard
                var visit = state.diverVisit,
                visit.id == visitID,
                visit.phase == .talking,
                !visit.moment.stays
            else { return .none }
            visit.phase = .leaving
            visit.isDepartureScheduled = false
            state.diverVisit = visit
            return .run { [clock] send in
                try await clock.sleep(for: Self.diverDeparture)
                await send(.diverLeft(visitID: visitID))
            }
            .cancellable(id: CancelID.diverDeparture, cancelInFlight: true)

        case let .diverLeft(visitID):
            guard let visit = state.diverVisit, visit.id == visitID, visit.phase == .leaving else {
                return .none
            }
            state.diverVisit = nil
            return .none

        case .diverTapped:
            // Not once it is ducking away: its line has been read, and it is already going.
            guard let visit = state.diverVisit, visit.phase != .leaving else { return .none }
            let line = pickDiverLine(.tapped, state: &state)
            state.diverVisit?.line = line
            // The wait before it leaves starts over for the new line, where one was running.
            guard visit.isDepartureScheduled else { return .none }
            return scheduleDiverDeparture(state: &state)

        default:
            return .none
        }
    }

    /// The buddy's next line for `moment`, picked against its history, which is written back
    /// so the next pick follows on from this one.
    private func pickDiverLine(_ moment: DiverMoment, state: inout State) -> DiverLine {
        let now = self.now
        let seed = withRandomNumberGenerator { $0.next() }
        let pick = DiverLinePicker.pick(
            moment,
            context: diverLineContext(state: state, now: now),
            history: state.diverLineHistory,
            today: DayKey(now),
            seed: seed
        )
        state.$diverLineHistory.withLock { $0 = pick.history }
        return pick.line
    }

    /// What the buddy knows about the moment it speaks in.
    ///
    /// The stage's display name is resolved here, in the dependency's locale, because the
    /// picker's context takes it as text and fills it into the line it picks. It is the stage
    /// the creature is drawn at, or the one a stage-up is about to reveal.
    private func diverLineContext(state: State, now: Date) -> DiverLineContext {
        guard let tank = state.currentTank else { return DiverLineContext(name: "") }
        let calendar = Calendar.current
        let today = DayKey(now, calendar: calendar)
        let stageIndex: Int
        if case let .holding(revealing?)? = state.stepsBarTravel?.phase {
            stageIndex = tank.displayedStageIndex(forGrowthSegment: revealing)
        } else {
            stageIndex = state.displayedStageIndex
        }
        let stage = tank.companionSpecies.growthStage(at: stageIndex)
        let stageName = String(localized: LocalizedStringResource(
            String.LocalizationValue(stage.nameKey),
            locale: locale,
            bundle: .atURL(Bundle.sharedUI.bundleURL)
        ))
        let walk = state.dailyWalk.flatMap { $0.day == today ? $0 : nil }
        let days = state.completedRecord?.daysToComplete
            ?? TankDayCounter.dayNumber(startedAt: tank.startedAt, now: tank.completedAt ?? now)
        return DiverLineContext(
            name: tank.companionName,
            stageName: stageName,
            weather: Self.diverWeather(state.loadedForecast, at: now),
            timeOfDay: DiverLineContext.TimeOfDay(hour: calendar.component(.hour, from: now)),
            // Close enough to tease: today's walk is on course to reach the next stage today.
            stageUpIsClose: state.dailyWalkProjection.map {
                $0.milestone == .nextStage && $0.daysFromToday == 0
            } ?? false,
            stepsToday: walk?.steps,
            daysTogether: days
        )
    }

    /// The weather the buddy has lines for, from the sky the tank draws. No wind: the forecast
    /// carries none.
    static func diverWeather(_ forecast: TankForecast?, at now: Date) -> DiverLineContext.Weather? {
        guard let forecast else { return nil }
        switch forecast.condition {
        case .rain, .thunderstorm:
            return .rain
        case .snow:
            return .snow
        case .cloudy, .fog:
            return .cloudy
        case .clear, .partlyCloudy:
            if forecast.daylight(at: forecast.previewDate ?? now) == .night { return .night }
            let celsius = forecast.temperature.converted(to: .celsius).value
            if celsius >= 28 { return .hot }
            if celsius <= 3 { return .cold }
            return .sun
        }
    }
}

// MARK: - The view

/// Where the diving buddy's visit is drawn: hung off the top edge of the view it peeks over (the
/// steps panel, or the stats card on a completed tank), trailing, its bottom on that edge. An
/// overlay, so the panel under it never moves.
///
/// A zero-height strip along the edge carries the visit as an overlay aligned to its bottom, so
/// the visit stands on the edge whatever its height, with no measuring.
struct TankDiverVisitAnchor: View {

    let store: StoreOf<TankFeature>
    /// Room kept clear at the trailing end, for a control standing on the panel beside the diver
    /// (the morph button).
    let trailingInset: CGFloat

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .frame(width: geometry.size.width, height: 0)
                .overlay(alignment: .bottomTrailing) {
                    if let visit = store.diverVisit {
                        TankDiverVisitView(
                            visit: visit,
                            availableWidth: max(0, geometry.size.width - trailingInset),
                            reduceMotion: store.reduceMotion
                        ) {
                            store.send(.diverTapped)
                        }
                        // A new visit is a new diver, rising from the panel again.
                        .id(visit.id)
                        .padding(.trailing, trailingInset)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
        }
    }
}

/// The diving buddy on a visit: the diver peeking over the edge below it, the edge cropping its
/// body a little above the shoulders so the helmet is big, and its line on its leading side,
/// centred on the helmet while it fits beside it and growing upward when it is longer, never
/// down over the edge.
///
/// Built from `DiverWithLine`'s two parts, `DiverLineView` and `DiverView`, rather than from
/// `DiverWithLine` itself, which centres its line on the helmet whatever its length: a long line
/// would then reach down past the crop and over the panel.
///
/// **Motion:** rises from behind the edge with a small bounce, its line starting once it has
/// arrived, and ducks back down to leave. Under Reduce Motion it fades in and out in place.
/// Drawn in place and still where the creature scenes are switched off (the snapshot suites),
/// its line whole.
///
/// **VoiceOver:** one button, "Pixfin, your diving buddy", whose value is the line; activating it asks
/// for another line. The line is announced when the visit starts and when a tap changes it.
struct TankDiverVisitView: View {

    let visit: TankFeature.DiverVisit
    /// The width the visit may take, line and diver together.
    let availableWidth: CGFloat
    let reduceMotion: Bool
    let onTap: () -> Void

    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled
    @Environment(\.locale) private var locale
    /// Whether the diver has risen into place.
    @State private var isUp = false
    /// The lamps' glow, flashed when the goal's high five lands.
    @State private var lampBrightness = 1.0

    /// The widest the line and diver get together: on an iPad the line would otherwise run
    /// across the whole panel.
    static let maximumWidth: CGFloat = 520

    /// The diver's canvas width for the room the visit has: about two fifths of it, so the
    /// helmet reads clearly on the smallest iPhone and the line still has the larger share.
    static func diverWidth(forAvailableWidth width: CGFloat) -> CGFloat {
        min(200, max(116, width * 0.4))
    }

    var body: some View {
        let width = min(availableWidth, Self.maximumWidth)
        let diverWidth = Self.diverWidth(forAvailableWidth: width)
        let shown = DiverPeek.shownHeight(canvasWidth: diverWidth)
        let helmet = DiverPeek.helmetHeightAboveEdge(canvasWidth: diverWidth)
        let animates = scenesEnabled
        let up = !animates || (isUp && visit.phase != .leaving)
        let fades = reduceMotion || !animates
        HStack(alignment: .bottom, spacing: 8) {
            DiverLineView(
                visit.line,
                reveals: animates,
                revealDelay: animates ? TankFeature.diverArrival : .zero
            )
            // Centred on the helmet while it fits in twice the helmet's height above the edge;
            // longer, it grows upward from the edge.
            .frame(minHeight: helmet * 2, alignment: .center)
            .opacity(up ? 1 : 0)
            // The water behind the line stays the creature's: only the diver takes a touch.
            .allowsHitTesting(false)

            Button(action: onTap) {
                DiverView(
                    appearance: .default,
                    pose: visit.pose,
                    expression: visit.expression,
                    lampBrightness: lampBrightness
                )
                .frame(width: diverWidth)
                // Rises from below the edge, which the clip below hides it behind.
                .offset(y: fades || up ? 0 : shown)
                .opacity(fades ? (up ? 1 : 0) : 1)
                .frame(width: diverWidth, height: shown, alignment: .top)
                .clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: width, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Tank.Diver.Label", bundle: .module))
        .accessibilityValue(Text(verbatim: lineString))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
        .accessibilityIdentifier(AccessibilityID.Tank.diverVisit)
        .onAppear {
            AccessibilityNotification.Announcement(lineString).post()
            guard animates else { return }
            withAnimation(arrival) { isUp = true }
        }
        .onChange(of: visit.phase) { _, phase in
            guard animates else { return }
            switch phase {
            case .leaving:
                withAnimation(reduceMotion ? .easeIn(duration: 0.3) : .easeIn(duration: 0.45)) { isUp = false }
            case .arriving, .talking:
                // A stage-up keeping a leaving visit on screen brings it back up.
                if !isUp { withAnimation(arrival) { isUp = true } }
            }
        }
        .onChange(of: visit.line) { _, _ in
            AccessibilityNotification.Announcement(lineString).post()
        }
        // The goal's high five lands as the creature's loop-the-loop ends: the lamps flash.
        .task(id: visit.moment) {
            guard animates, visit.moment == .goalMet else { return }
            try? await Task.sleep(for: Reaction.loop.duration)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.12)) { lampBrightness = 2 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeIn(duration: 0.4)) { lampBrightness = 1 }
        }
    }

    /// The rise: a spring with a small bounce, or a fade under Reduce Motion.
    private var arrival: Animation {
        reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.7, bounce: 0.3)
    }

    /// The line as VoiceOver reads it, resolved in the screen's locale.
    private var lineString: String {
        String(visit.line.text(locale: locale).characters)
    }
}
