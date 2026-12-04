import AudioServices
import ComposableArchitecture
import CreatureSimulation
import Diver
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - The visit

extension TankFeature {

    /// The diving buddy's visit to the tank: the diver, always there peeking over the steps panel
    /// (over the Share and "Start a new tank" row on a completed tank), turns to its moment's pose and face and says
    /// one line beside it, and the line goes again. The creature stays the star, and nothing on
    /// the tank waits for the buddy.
    struct DiverVisit: Equatable {

        /// What the buddy came for.
        enum Moment: String, Equatable, Sendable {
            /// The first look at a running tank after a launch or a return from the background
            /// after a real absence (`diverHelloAbsence`): the progress update, then a line.
            case hello
            /// Today's walking goal met, with the creature's loop-the-loop.
            case goalMet = "goal_met"
            /// A stage-up starting in front of somebody; one visit stays through a run of them.
            case stageUp = "stage_up"
            /// The completed tank, from its completion bloom on. It stays.
            case completed
            /// The offer of the widget how-to the onboarding tour's placement page asked for, after
            /// the hello on the tank the tour handed over to: "Show me how" and "Not now" under the
            /// line. It stays until it is answered.
            case widgetSuggestion = "widget_suggestion"
            /// The onboarding tour's next step after the tap tip: on the next time the buddy speaks
            /// (a tap, the tank coming into view, a hello's line read) it offers to read its lines
            /// aloud, "Turn on voice" and "Not now" under the line. It stays until it is answered;
            /// either answer says where Settings keeps the switch (aloud, once the voice is on),
            /// and the creature-tap demo follows it in place.
            case voiceOffer = "voice_offer"
            /// After the onboarding tour, for a reader with the sound off: the buddy asks whether
            /// the reader wants to hear the water, "Turn on sound" and "Not now" under the line, in
            /// place of its next line (the tour's step after the tap tip until 2026-11-23, when the
            /// voice offer took that place). It stays until it is answered; either answer says
            /// where Settings keeps the switch, and the visit then leaves like a hello.
            case soundOffer = "sound_offer"
            /// One of the buddy's demos (`TapDemo`), each said from the perch and then acted out
            /// (`TapDemoStep`). The onboarding tour's step after the voice offer, in place once its
            /// answer has been read, is the camera: a tap on the tank's camera button, a pretend
            /// memory card it jumps into and has its picture taken in, home again, and from its
            /// perch that the memories are in the Gallery. Then, a day or more after the last demo,
            /// in place of a later talk, each touch on the companion the reader has not made
            /// themselves, in turn: the single tap (it swims to the companion and taps it, and a
            /// pretend sheet rises, catches it under the arms, lifts it a little and is pushed back
            /// down), the double tap, and the long press. Each shown once.
            case creatureTapDemo = "creature_tap_demo"
            /// After the onboarding tour, for a reader with the weather sky off: the buddy offers to
            /// switch it on, "Turn on weather" and "Not now" under the line, in place of its next
            /// line. It stays until it is answered; turning it on asks for location if the app
            /// never has, and the answer says where Settings keeps the switch (or, location not
            /// allowed, that Settings can allow it). Made once.
            case weatherOffer = "weather_offer"
            /// After the onboarding tour, for a reader with no walk reminder on: one line saying
            /// Settings can set them, in place of the buddy's next line. Said once.
            case remindersTip = "reminders_tip"
            /// On the fourth tap in a row on a first tank past 15,000 steps: the buddy asks for an
            /// App Store rating, "Rate Pixfin" under the line (no "Not now"). It stays until the
            /// button is tapped, then thanks the reader and leaves like a hello. Asked once per
            /// install (`diverReviewOfferMade`);
            /// a first tank that never asks here asks on its completed screen, in the completed
            /// moment.
            case reviewOffer = "review_offer"
            /// A tap on the resting diver, between visits: another line, which goes like a hello's.
            case tapped
            /// The tank coming into view with the app already open - a tab switch back, a sheet
            /// or cover gone - with nothing else to say: one line, which goes like a hello's.
            case revealed

            var pose: DiverPose {
                switch self {
                case .hello, .stageUp, .widgetSuggestion, .voiceOffer, .soundOffer, .creatureTapDemo, .weatherOffer,
                     .remindersTip, .reviewOffer, .tapped, .revealed: .wave
                // An arm up and across, ready for the high five the loop ends on.
                case .goalMet: .highFive
                case .completed: .raised
                }
            }

            var expression: DiverExpression {
                switch self {
                case .hello, .goalMet, .widgetSuggestion, .voiceOffer, .soundOffer, .creatureTapDemo, .weatherOffer,
                     .remindersTip, .reviewOffer, .tapped, .revealed: .happy
                case .stageUp: .amazed
                case .completed: .cheering
                }
            }
        }

        /// Where the visit is. The diver stays on screen through all three and after.
        enum Phase: Equatable, Sendable {
            /// Turning to its moment, with a small hop; the line waits for it.
            case arriving
            /// Its line coming in and being read.
            case talking
            /// Its line fading out; the diver goes back to rest.
            case leaving
            /// The creature-tap demo playing (`TankDiverTapDemo`): the diver off its perch, its
            /// line up only between the demo's touches (`TapDemoStep`), until
            /// `diverTapDemoFinished` brings it home and ends the visit.
            case demonstrating

            /// Whether its line is up: arriving or talking.
            var showsLine: Bool { self == .arriving || self == .talking }
        }

        /// What a creature-tap demo shows, one a visit: the camera, the onboarding tour's step,
        /// or, on later days, one touch on the companion.
        enum TapDemo: Hashable, Sendable {
            case camera
            case touch(CreatureTouch)

            /// The steps it plays, in order, once its line has been said from the perch.
            var steps: [TapDemoStep] {
                switch self {
                case .camera: [.memory]
                case .touch(.details): [.tap]
                case .touch(.doubleTap): [.swimOut, .doubleTap, .swimHome]
                case .touch(.longPress): [.swimOut, .longPress, .swimHome]
                }
            }
        }

        /// Where the creature-tap demo is. The tank moves it on from step to step, each playing
        /// for its choreography's length.
        enum TapDemoStep: Hashable, Sendable {
            /// Off the perch to the companion, the single tap, the pretend sheet, and straight
            /// home to the perch.
            case tap
            /// The double tap, and the companion's reaction.
            case doubleTap
            /// The long press and the companion's bubbles, ending beside it again.
            case longPress
            /// Off the perch up to the tank's camera button and a tap on it; a pretend memory card
            /// comes up, the diver jumps into its picture, a flash takes it, the diver jumps out,
            /// the card fades, and home to the perch.
            case memory
            /// Home to the perch straight from the companion's side.
            case swimHome
            /// Off the perch straight to the companion's side, for the double tap or the long
            /// press.
            case swimOut
        }

        /// Numbers the visit within the process, so a timer left from an earlier visit changes
        /// nothing.
        let id: Int
        /// The tank the visit came to. A visit never outlives it.
        let tankID: UUID
        var moment: Moment
        var line: DiverLine
        /// The line said in place once `line` has been read, before the visit goes: the hello
        /// opens on the day and the stage, then says its hello.
        var nextLine: DiverLine? = nil
        /// Whether the hello's line may still be followed in place by what keeping up today's
        /// walk buys the companion, once it has been read. Only a hello after the tap tip has
        /// been said, which follows the first hello instead; whether the line is said is decided
        /// when it would be.
        var mayProjectWalk: Bool = false
        var phase: Phase
        /// What the creature-tap demo shows, on its moment's visit.
        var tapDemo: TapDemo = .camera
        /// Whether the demo has started showing, its line said: once it has, the line it says
        /// from its perch afterwards (the camera's Gallery line) ends the visit.
        var tapDemoStarted: Bool = false
        /// Where the creature-tap demo is while the visit is demonstrating.
        var tapDemoStep: TapDemoStep = .memory
        /// The water the demo's pretend memory card is drawn on, as a shared memory card's is:
        /// the tank's journey at the creature's stage. Resolved as the camera step starts.
        var memoryCardScene: JourneyScene? = nil
        /// Whether the wait before it leaves is running: started once its line is in, and for a
        /// stage-up once the stage-ups are over; restarted by a tap's new line.
        var isDepartureScheduled: Bool
        /// The line Pixfin's voice is saying, from when it starts until it has said it to the end
        /// (`diverVoiceChanged`); `nil` while it says nothing.
        var speakingLine: DiverLine? = nil
        /// What is held until the voice has finished the line: the line's time is up, but it
        /// stays until it has been said (`holdForDiverVoice`).
        var waitsForVoice: VoiceWait? = nil

        /// What a line held for Pixfin's voice goes on to once it has been said.
        enum VoiceWait: Equatable, Sendable {
            /// The visit's departure: the next line in place, or leaving.
            case departure
        }

        var pose: DiverPose { moment.pose }
        var expression: DiverExpression { moment.expression }

        /// Whether its line is up: arriving or talking, never while the demo plays.
        var showsLine: Bool { phase.showsLine }

        /// Whether the visit is asking about the widget how-to, its two buttons under the line:
        /// the widget suggestion's moment, until it is answered. "Not now" changes the line, and
        /// the visit then leaves like a hello.
        var asksAboutWidgetGuide: Bool {
            guard moment == .widgetSuggestion, case .widgetSuggestion = line else { return false }
            return true
        }

        /// Whether the visit is offering to read the buddy's lines aloud, its two buttons under the
        /// line: the voice offer's moment, until it is answered. Either answer changes the line
        /// to where Settings keeps the switch, and the creature-tap demo then follows in place.
        var asksAboutVoice: Bool {
            guard moment == .voiceOffer, case .voiceOffer = line else { return false }
            return true
        }

        /// Whether the visit is asking whether the reader wants sound, its two buttons under the
        /// line: the sound offer's moment, until it is answered. Either answer changes the line
        /// to where Settings keeps the switch, and the visit then leaves like a hello.
        var asksAboutSound: Bool {
            guard moment == .soundOffer, case .soundOffer = line else { return false }
            return true
        }

        /// Whether the visit is offering to switch the weather sky on, its two buttons under the
        /// line: the weather offer's moment, until it is answered and while location is not
        /// being asked for.
        var asksAboutWeather: Bool {
            guard moment == .weatherOffer, case .weatherOffer = line, !awaitsLocation else { return false }
            return true
        }

        /// Whether the visit is offering to share a second tank's completion, "Share" and "Not now"
        /// under the line: the completed moment saying the offer, until it is answered.
        var asksAboutSharing: Bool {
            guard moment == .completed, case .shareOffer = line else { return false }
            return true
        }

        /// Whether the visit is asking for an App Store rating, "Rate Pixfin" under the line: on
        /// taps (the review-offer moment) or on a first tank's completed screen (the completed
        /// moment). There is no "Not now": it stays until the button is tapped, and one cut off
        /// by leaving the tank is asked again.
        var asksForReview: Bool { line == .reviewOffer }

        /// "Turn on weather" was tapped and the location answer is not in yet (the system's
        /// prompt may be up): the buttons are gone, and the visit waits for the answer.
        var awaitsLocation = false

        /// A line drawn whole at once, its buttons with it, rather than coming in a word at a
        /// time: a first tank's rating request come back on a later look
        /// (`resumesDiverCompletionReviewOffer`), which the reader has already seen come in.
        /// Only that line: the thanks and the pointer after it come in as ever.
        var wholeLine: DiverLine?

        /// Whether the line up now is drawn whole (`wholeLine`).
        var drawsLineWhole: Bool { wholeLine != nil && wholeLine == line }

        /// Whether the visit draws buttons under its line, which hides the steps panel for them.
        /// Every visit that asks something with buttons belongs here.
        var hasButtons: Bool {
            asksAboutWidgetGuide || asksAboutVoice || asksAboutSound || asksAboutWeather || asksAboutSharing
                || asksForReview
        }

        /// Whether the visit stays rather than leaving once its line is read: the completed
        /// tank's, a question waiting for its answer, and the weather offer waiting on location.
        var stays: Bool { moment == .completed || hasButtons || awaitsLocation }
    }

    /// A touch on the companion the buddy demonstrates, in the order it does, a day apart at
    /// least: each one the reader makes themselves first is skipped.
    enum CreatureTouch: Int, CaseIterable, Hashable, Sendable {
        /// A single tap, which opens the creature's details.
        case details
        /// A double tap, which plays a reaction.
        case doubleTap
        /// A long press, which holds a bubble stream.
        case longPress

        /// Its bit in the persisted set of touches the reader knows.
        var bit: Int { 1 << rawValue }
    }

    /// How long the diver takes to turn to its moment; its line waits this long before its first
    /// word.
    static let diverArrival: Duration = .milliseconds(700)
    /// How long its line takes to fade out once read.
    static let diverDeparture: Duration = .milliseconds(450)
    /// How long the app has to have been in the background for the return to owe a new hello.
    static let diverHelloAbsence: TimeInterval = 10 * 60
    /// How long a read line stays up before it goes, on top of the shared reveal's own reading
    /// time.
    static let diverHold = 2.0
    /// How long a line held for Pixfin's voice stays up once the voice has finished it, so it
    /// is not snatched away on the last syllable.
    static let diverVoiceTail: Duration = .milliseconds(400)
    /// The longest a line is held for the voice past its own time: a voice that never reports
    /// finishing never keeps the buddy up.
    static let diverVoiceWaitLimit: Duration = .seconds(10)
    /// How long after the tour's hand-off curtain has gone the diving buddy's first word comes:
    /// the reader takes in their tank first. Its visit starts `diverArrival` before that.
    static let diverFirstWordAfterHandOff: Duration = .seconds(2)
    /// How long the buddy keeps quiet once the hand-off curtain has gone before a visit may start.
    static var diverHandOffQuiet: Duration { diverFirstWordAfterHandOff - diverArrival }
    /// How long a step of the creature-tap demo plays (`TankDiverTapDemo.Choreography`).
    static func diverTapDemoDuration(of step: DiverVisit.TapDemoStep) -> Duration {
        .seconds(TankDiverTapDemo.Choreography.duration(of: step))
    }

    /// The touches the creature answers in a step of the creature-tap demo, and when each comes
    /// from the step's start (`TankDiverTapDemo.Choreography`'s cues).
    static func diverTapDemoTouches(in step: DiverVisit.TapDemoStep) -> [(at: Duration, touch: DiverTapDemoTouch)] {
        typealias Choreography = TankDiverTapDemo.Choreography
        switch step {
        case .doubleTap:
            return [(.seconds(Choreography.doubleTapCue), .doubleTap)]
        case .longPress:
            return [
                (.seconds(Choreography.longPressCue.lowerBound), .longPress),
                (.seconds(Choreography.longPressCue.upperBound), .longPressEnded),
            ]
        case .memory:
            return [(.seconds(Choreography.flashCue), .photoTaken)]
        case .tap, .swimHome, .swimOut:
            return []
        }
    }

    /// One of the creature-tap demo's touches on the creature.
    public enum DiverTapDemoTouch: Equatable, Sendable {
        /// The double tap's second poke landing: the creature reacts.
        case doubleTap
        /// The long press taking hold: the creature's bubbles stream.
        case longPress
        /// The long press letting go: the bubbles stop.
        case longPressEnded
        /// The pretend memory card's flash: the camera's shutter sounds.
        case photoTaken
    }
}

// MARK: - When a visit may begin

extension TankFeature.State {

    /// Whether the diver is drawn: always on a tank, running or completed, resting between
    /// visits. Not in marketing capture, which freezes a curated tank without it, unless the
    /// capture is the one with its line up (`screenshotDiverHello`).
    var showsDiver: Bool {
        guard currentTank != nil, phase != .empty else { return false }
        #if DEBUG
        if UITestLaunchArgument.screenshotPose.isEnabled { return UITestLaunchArgument.screenshotDiverHello.isEnabled }
        #endif
        return true
    }

    /// Whether the buddy talks a completed tank through to "Start a new tank": a first or second
    /// tank (`TankFeature.diverTalkedThroughTankOrdinals`) it has not yet talked through in this
    /// process. After the numbers, a second tank is offered a share first; a first tank goes
    /// straight to the next tank.
    var isDiverCompletionTalkDue: Bool {
        guard
            phase == .completed,
            let tank = currentTank,
            TankFeature.diverTalkedThroughTankOrdinals.contains(tank.tankOrdinal)
        else { return false }
        return diverCompletionTalkFinishedTankID != tank.id
    }

    /// Whether the talk-through offers to share the moment after the tank's numbers: a second
    /// tank's, whose completed screen draws no Share circle of its own.
    var isDiverShareOfferDue: Bool {
        isDiverCompletionTalkDue
            && currentTank?.tankOrdinal == TankFeature.diverShareOfferTankOrdinal
            && !diverShareOfferMade
    }

    /// Whether a tap asks for an App Store rating: from the fourth tap in a row on one look at the
    /// tank (`diverConsecutiveTaps`, across the buddy's talks), on a running first tank whose
    /// drawn bar is past 15,000 steps, never asked before on this install.
    var isDiverTapReviewOfferDue: Bool {
        guard
            !diverReviewOfferMade,
            phase == .active,
            currentTank?.tankOrdinal == 1,
            displayedStepDelta > Double(TankFeature.diverReviewOfferMinimumSteps)
        else { return false }
        return diverConsecutiveTaps >= TankFeature.diverReviewOfferTap
    }

    /// Whether a first tank's completed visit asks for a rating after its numbers: the tank's
    /// taps never asked, so its celebration does. Then it points at the next tank.
    var isDiverCompletionReviewOfferDue: Bool {
        isDiverCompletionTalkDue && currentTank?.tankOrdinal == 1 && !diverReviewOfferMade
    }

    /// Whether a first tank's completed visit opens straight on the rating request: it was said
    /// on an earlier look and cut off before "Rate Pixfin" was tapped (another screen, the app
    /// quit). The buddy congratulates once; coming back, it asks again right away.
    var resumesDiverCompletionReviewOffer: Bool {
        isDiverCompletionReviewOfferDue && diverCompletionReviewOfferSaid
    }

    /// Whether "Start a new tank" waits under a talked-through tank's completed visit: until the
    /// buddy has said everything it has to say there - the congratulation, the numbers, and on a
    /// second tank the share offer and its answer - and its line pointing at the button
    /// (`startNewTankNudge`) has come in whole (`diverStartNewTankNudgeShown`). Only while that
    /// visit is up: with no buddy to say it (nobody looking, no visit allowed) the button is
    /// there, so a tank can never be left with no way on.
    var holdsStartNewTankForDiver: Bool {
        guard isDiverCompletionTalkDue, let visit = diverVisit else { return false }
        return visit.moment == .completed && visit.phase != .leaving
    }

    /// Whether the steps panel steps aside for the buddy's buttons: from a visit with buttons
    /// until its line starts to go, so the line and its buttons have the panel's room as well.
    /// The panel fades and keeps its place, and the diver stays where it stands, on its edge.
    var diverHidesStepsPanel: Bool {
        guard let diverVisit else { return false }
        return diverVisit.hasButtons && diverVisit.phase != .leaving
    }

    /// Whether the memory button on the water fades out for the buddy's buttons: whenever the
    /// steps panel does, so the screen has one rule for what steps aside. It keeps its place
    /// and takes no touch while faded, and comes back when the visit's line starts to go.
    var memoryButtonYields: Bool { diverHidesStepsPanel }

    /// Whether the running tank shows the memory button at all: never on a completed tank,
    /// whose memories are frozen. While it shows it may still be faded (`memoryButtonYields`).
    var showsMemoryButton: Bool { phase == .active }

    /// Where the creature's bottom edge rests, in global points: the middle of its water band and
    /// half its drawn height. Nil until the scene has sized it and the band is measured (and in
    /// the snapshot suites, which draw no scene).
    var creatureRestingBottomY: CGFloat? {
        guard
            let center = simulation.bandCenterY, center > 0,
            simulation.creatureDisplayHeight > 0
        else { return nil }
        return center + simulation.creatureDisplayHeight / 2
    }

    /// The daily cheer's conditions, without the walk or its readable steps: a tank somebody
    /// can see, with nothing over it, once HealthSync has answered either way, and not in the
    /// quiet after the tour's hand-off.
    ///
    /// Readable steps are not needed. Without them the buddy still says hello, and its hello is
    /// the one that points at the connect note (`DiverLine.stepsAccessNeeded`); the goal's
    /// visit needs them anyway, through the cheer, and a stage-up or a completion only comes
    /// from steps that were read.
    var canStartDiverVisit: Bool {
        hasStepsAccessAnswer
            && canAnimateScene
            && isTankUncovered
            && !diverQuietAfterHandOff
    }

    /// Whether the buddy is saying a stage-up line in front of somebody: its visit arriving or
    /// talking. A completion reached meanwhile waits for the line (`completionAwaitsDiverLine`).
    var isDiverStageUpLineUp: Bool {
        guard canAnimateScene, let visit = diverVisit else { return false }
        return visit.moment == .stageUp && visit.phase.showsLine && visit.tankID == currentTank?.id
    }

    /// A stage-up is playing on a running tank, or the bar has just stopped at its line to
    /// raise one: the moment the buddy peeks in, a beat ahead of the transformation.
    var isStageUpInSight: Bool {
        guard phase == .active else { return false }
        if simulation.activeStageTransition != nil { return true }
        if case .holding(_?)? = stepsBarTravel?.phase { return true }
        return false
    }

    /// Where the steps bar is drawn, for the buddy's lines about it: read off the drawn bar, not
    /// the live count, so a line never gets ahead of what the reader sees. Only on a running
    /// tank; a completed one has its own lines.
    var diverBarProgress: DiverLineContext.BarProgress? {
        guard phase == .active, let tank = currentTank else { return nil }
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        guard budget > 0 else { return nil }
        return DiverLineContext.BarProgress(fraction: displayedStepDelta / Double(budget))
    }

    /// Whether the tank has nothing else going on for the buddy to speak over: no travel, no
    /// reaction and no stage-up, on the visit's conditions.
    var isDiverQuietMoment: Bool {
        canStartDiverVisit
            && stepsBarTravel == nil
            && !drawnTankLags
            && pendingStageAdvances.isEmpty
            && simulation.activeReaction == nil
            && simulation.activeStageTransition == nil
    }

    /// Whether the buddy may offer the widget how-to the tour's placement page asked for
    /// (`widgetGuideOwed`): a running tank on the visit's conditions, with nothing else going
    /// on, as for the hello, not on the look the tap tip or the voice offer was said on, and
    /// never ahead of the voice offer, the tour's step before it.
    var isDiverWidgetSuggestionDue: Bool {
        widgetGuideOwed != nil
            && !diverWidgetOfferWaitsForNextLook
            && !isDiverVoiceOfferOwed
            && !isDiverCreatureTapDemoOwed
            && phase == .active
            && isDiverQuietMoment
    }

    /// Whether the buddy still owes the onboarding tour's voice offer: the tap tip has been said
    /// (or made moot by a tap), the offer has not been answered, and the voice is still off. A
    /// reader who switched it on in Settings has nothing to be offered. A reader who answered the
    /// sound offer in this place before 2026-11-23 is offered the voice on their next talk.
    var isDiverVoiceOfferOwed: Bool {
        diverTapTipSaid && !diverVoiceOfferAnswered && !diverVoiceEnabled
    }

    /// Whether the buddy still owes its sound offer: the tour over, the offer not answered, and
    /// sound still off. A reader who switched sound on in Settings has nothing to be offered.
    var isDiverSoundOfferOwed: Bool {
        isDiverTourOver && !diverSoundOfferAnswered && !soundEnabled
    }

    /// Whether the buddy still owes the onboarding tour's demo, the camera: the tour has got past
    /// its voice offer (answered, or never owed because the voice was on) and the demo has not been
    /// shown. It needs the creature measured, as every demo does, so a scene that never reports
    /// one (the snapshot suites) never owes it.
    var isDiverCreatureTapDemoOwed: Bool {
        diverTapTipSaid
            && !isDiverVoiceOfferOwed
            && !diverCreatureTapDemoShown
            && creatureRestingBottomY != nil
    }

    /// The day the tank is on, for the buddy's one demo a day: day resolution only, so read off
    /// the chrome's clock, which is fresh whenever somebody is looking. `nil` before it is.
    var diverToday: DayKey? {
        chromeNow.map { DayKey($0, calendar: .current) }
    }

    /// Whether the reader knows `touch` on the companion: the buddy showed it, or they made it.
    func knowsCreatureTouch(_ touch: TankFeature.CreatureTouch) -> Bool {
        diverCreatureTouchesKnown & touch.bit != 0
    }

    /// Notes that the reader knows `touch`, which the buddy then never demonstrates. A touch made
    /// while the creature is the demo's alone did nothing, and counts for nothing.
    mutating func noteCreatureTouchKnown(_ touch: TankFeature.CreatureTouch) {
        guard !simulation.areTouchesLocked, !knowsCreatureTouch(touch) else { return }
        $diverCreatureTouchesKnown.withLock { $0 |= touch.bit }
    }

    /// The touch on the companion the buddy owes a demo of, if any: the first, in order (the
    /// single tap, the double tap, the long press), the reader neither was shown nor made, once
    /// the tour is behind them and a day or more after the buddy's last demo. A reader who saw
    /// the whole creature-tap demo before the touches got days of their own (no demo day kept)
    /// knows them all. It needs the creature measured, to swim to it.
    var diverCreatureTouchDemoOwed: TankFeature.CreatureTouch? {
        guard
            isDiverTourOver,
            diverTapDemoDay != 0,
            let today = diverToday, today.compactValue > diverTapDemoDay,
            creatureRestingBottomY != nil
        else { return nil }
        return TankFeature.CreatureTouch.allCases.first { !knowsCreatureTouch($0) }
    }

    /// The demo the buddy's next creature-tap demo visit shows: the tour's camera while it is
    /// owed, else the touch owed. Read as the visit begins, which marks it shown.
    var diverTapDemoDue: TankFeature.DiverVisit.TapDemo {
        if !diverCreatureTapDemoShown { return .camera }
        return diverCreatureTouchDemoOwed.map { .touch($0) } ?? .camera
    }

    /// Whether the onboarding tour is behind the reader, so the buddy's tips may follow it: the
    /// demo shown and no widget offer still owed.
    var isDiverTourOver: Bool {
        diverTapTipSaid && !isDiverVoiceOfferOwed && diverCreatureTapDemoShown && widgetGuideOwed == nil
    }

    /// Whether the buddy still owes its tip that Settings can switch the weather sky on: the
    /// tour over, the reader's switch off, and something to switch on. Not on a journey that
    /// brings its own weather, nor where location is restricted on the device, which the
    /// reader may not be able to change. (Refusing location turns the switch off too.)
    var isDiverWeatherOfferOwed: Bool {
        isDiverTourOver
            && !diverWeatherTipSaid
            && !weatherEnabled
            && currentTank?.blocksWeather != true
            && locationAuthorization != .restricted
    }

    /// Whether the buddy still owes its tip that Settings can set walk reminders: the tour over
    /// and no reminder on.
    var isDiverRemindersTipOwed: Bool {
        isDiverTourOver
            && !diverRemindersTipSaid
            && !reminderSchedule.contains(where: \.isEnabled)
    }

    /// The onboarding tour's next step after the tap tip, if the buddy's next words should be it:
    /// the voice offer, then the creature-tap demo, each while owed, on a running tank with
    /// nothing else going on, and not in the visit the tap tip was said in. Never a visit of its
    /// own: it takes the place of the next thing the buddy would say - a tap's line, a reveal's
    /// line, or what follows a hello's line - and the demo follows the voice offer's answer in
    /// place. Once the tour is over, the weather offer, the sound offer and then the reminders
    /// tip take the place of a later talk each, while owed, after a touch demo owed, one a day.
    var diverTourStepDue: TankFeature.DiverVisit.Moment? {
        guard !diverVoiceOfferWaitsForNextTalk, phase == .active, isDiverQuietMoment else { return nil }
        if isDiverVoiceOfferOwed { return .voiceOffer }
        if isDiverCreatureTapDemoOwed { return .creatureTapDemo }
        // After the tour, a touch on the companion the reader has not made, a day after the last
        // demo; then its offers and tip, one a talk.
        if diverCreatureTouchDemoOwed != nil { return .creatureTapDemo }
        if isDiverWeatherOfferOwed { return .weatherOffer }
        if isDiverSoundOfferOwed { return .soundOffer }
        if isDiverRemindersTipOwed { return .remindersTip }
        return nil
    }

    /// Whether today's met goal is still to be cheered, which an owed hello waits for so the
    /// goal's visit can take its place.
    func isDailyWalkCheerDue(today: DayKey) -> Bool {
        #if DEBUG
        // Marketing capture never cheers (the loop would land in the frame), so its curated
        // today, over its goal, would stay "still to be cheered" for good and hold back the
        // hello 02_Grow's line is. Whether it did depended on whether the walk was read
        // before the hello's first quiet moment, so the capture lost its line at random.
        if UITestLaunchArgument.screenshotPose.isEnabled { return false }
        #endif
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
    /// visit starts its wait to leave once the stage-ups are over; and otherwise an owed hello,
    /// on the first look after a launch or a return from the background with nothing else going
    /// on, the offer of the widget how-to while one is owed, or a line for a tank that has just
    /// come into view. The offer usually follows the hello in place, when the hello's line has
    /// been read (`diverDepartureDue`); it rises on its own on a later look, the hello said,
    /// until it is answered. After the tap tip it waits for that later look, and for the sound
    /// offer, which takes the place of the buddy's next line after the tip.
    func reconcileDiverVisit(state: inout State) -> Effect<Action> {
        // Nobody looking: the next look has come for a widget offer the tap tip held back.
        if !state.canAnimateScene { state.diverWidgetOfferWaitsForNextLook = false }
        noteDiverTankInView(state: &state)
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

        let hello = sayDiverHelloIfDue(state: &state)
        guard state.diverVisit == nil else { return hello }
        if state.isDiverWidgetSuggestionDue {
            return beginDiverVisit(.widgetSuggestion, state: &state)
        }
        return sayDiverRevealLineIfDue(state: &state)
    }

    /// Notes the tank coming into view or going out of it. Coming into view with the app
    /// already open owes a line; a return from the background owes the hello instead, and a
    /// visit still up has had its say on this look already.
    private func noteDiverTankInView(state: inout State) {
        let inView = state.canAnimateScene && state.isTankUncovered
        guard inView != state.diverTankWasInView else { return }
        state.diverTankWasInView = inView
        guard inView else {
            state.diverRevealOwed = false
            // Taps in a row are taps on one look at the tank.
            state.diverConsecutiveTaps = 0
            return
        }
        let visitUp = state.diverVisit.map { $0.phase != .leaving } ?? false
        if !state.diverHelloOwed, !visitUp {
            state.diverRevealOwed = true
        }
    }

    /// The owed hello: the first look at a running tank after a launch or a return from the
    /// background, with nothing else going on - no travel, no reaction, no stage-up, and no met
    /// goal waiting to be cheered, whose visit takes the hello's place.
    private func sayDiverHelloIfDue(state: inout State) -> Effect<Action> {
        guard state.diverHelloOwed, state.isDiverQuietMoment else { return .none }
        // Read last, once everything cheaper has said yes.
        guard !state.isDailyWalkCheerDue(today: DayKey(now)) else { return .none }
        state.diverHelloOwed = false
        return beginDiverVisit(.hello, state: &state)
    }

    /// The line owed to a tank that has just come into view, once nothing else is going on: the
    /// tour's next step, or an offer or tip after it, while one is due, else a line.
    private func sayDiverRevealLineIfDue(state: inout State) -> Effect<Action> {
        guard state.diverRevealOwed, state.isDiverQuietMoment else { return .none }
        return beginDiverVisit(state.diverTourStepDue ?? .revealed, state: &state)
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

    /// The hello's opening line: the tank's day and the stage the creature is drawn at, with
    /// the mark to remember it by. `nil` where there is no running tank to count, and where the
    /// last hello already announced this tank's day and stage, so an unchanged tank is not
    /// told again on every open.
    private func diverDayAndStageLine(
        state: State
    ) -> (line: DiverLine, progress: DiverLineHistory.AnnouncedProgress)? {
        guard state.phase == .active, let tank = state.currentTank else { return nil }
        let context = diverLineContext(state: state, now: now)
        guard let day = context.daysTogether, let stage = context.stageName, !stage.isEmpty else {
            return nil
        }
        let progress = DiverLineHistory.AnnouncedProgress(
            tankID: tank.id,
            day: day,
            stageIndex: diverStageIndex(state: state, tank: tank)
        )
        guard state.diverLineHistory.announcedProgress != progress else { return nil }
        return (.dayAndStage(day: day, name: context.name, stage: stage), progress)
    }

    /// The stage the buddy talks about: the one the bar is revealing while it holds at a stage
    /// line, else the one the creature is drawn at.
    private func diverStageIndex(state: State, tank: Tank) -> Int {
        if case let .holding(revealing?)? = state.stepsBarTravel?.phase {
            return tank.displayedStageIndex(forGrowthSegment: revealing)
        }
        return state.displayedStageIndex
    }

    /// Begins a visit for `moment`, picking its line. A visit already on screen and not on its
    /// way out takes the moment on in place - a new line, pose and face, without rising again -
    /// so there is never more than one buddy.
    func beginDiverVisit(_ moment: DiverVisit.Moment, state: inout State) -> Effect<Action> {
        #if DEBUG
        // Marketing capture freezes a curated tank, and the buddy is not in its frames. Checked
        // here, where a visit would begin, rather than on every action. The one capture with its
        // line up gets one visit, whatever moment begins it, saying the walk projection.
        if UITestLaunchArgument.screenshotPose.isEnabled {
            guard UITestLaunchArgument.screenshotDiverHello.isEnabled, state.diverVisit == nil else { return .none }
            return beginScreenshotDiverVisit(state: &state)
        }
        #endif
        guard let tank = state.currentTank else { return .none }
        let tankID = tank.id
        let tapDemo = state.diverTapDemoDue
        var line: DiverLine = switch moment {
        case .hello: diverHelloLine(state: &state)
        case .goalMet: pickDiverLine(.goalMet, state: &state)
        case .stageUp: pickDiverLine(.stageUp, state: &state)
        case .completed:
            state.resumesDiverCompletionReviewOffer ? .reviewOffer : pickDiverLine(.completed, state: &state)
        case .widgetSuggestion: .widgetSuggestion(name: tank.companionName)
        case .voiceOffer: .voiceOffer
        case .soundOffer: .soundOffer
        case .creatureTapDemo: diverTapDemoLine(tapDemo, tank: tank)
        case .weatherOffer: .weatherOffer
        case .remindersTip: .remindersTip
        case .reviewOffer: .reviewOffer
        case .tapped: pickDiverLine(.tapped, state: &state)
        case .revealed: pickDiverLine(.called, state: &state)
        }
        // A demo is never repeated: shown for good as it begins, whatever cuts it off. After
        // the camera an owed widget offer waits for the next look rather than following on.
        if moment == .creatureTapDemo {
            markDiverTapDemoShown(tapDemo, state: &state)
            if tapDemo == .camera { state.diverWidgetOfferWaitsForNextLook = true }
        }
        // Whatever the buddy says now is its say on this look.
        state.diverRevealOwed = false
        // A tip is said once, whatever comes after it.
        if moment == .weatherOffer { state.$diverWeatherTipSaid.withLock { $0 = true } }
        if moment == .remindersTip { state.$diverRemindersTipSaid.withLock { $0 = true } }
        // An offer is made once too: marked as it begins, so one cut off before it was answered
        // (the app left, the tank out of view, another moment taking its place) is never made
        // again. The visit keeps asking while it is up; its buttons read the visit, not these.
        if moment == .voiceOffer { state.$diverVoiceOfferAnswered.withLock { $0 = true } }
        if moment == .soundOffer { state.$diverSoundOfferAnswered.withLock { $0 = true } }
        if moment == .widgetSuggestion, let guide = state.widgetGuideOwed {
            state.widgetGuideOwed = nil
            state.diverWidgetGuideOffered = guide
        }
        // The rating request is the one offer not marked as it begins: it counts as made only
        // once "Rate Pixfin" is tapped, so one cut off by leaving the tank is asked again.
        // The hello opens on the progress - what day it is and the stage the creature is at, the
        // one place the tank says either - and says its hello line once that has been read. Only
        // when one of them has changed since the last hello said them, so it is news.
        var nextLine: DiverLine?
        if moment == .hello, let announcement = diverDayAndStageLine(state: state) {
            nextLine = line
            line = announcement.line
            state.$diverLineHistory.withLock { $0.announcedProgress = announcement.progress }
        }
        // The completed tank's congratulation is followed in place by the days it took and the
        // steps walked, which the completed screen no longer shows anywhere else.
        if moment == .completed, line != .reviewOffer, let record = state.shareableRecord {
            nextLine = .completionStats(days: record.daysToComplete, steps: record.totalSteps)
        }
        // A rating request come back is drawn whole the moment the screen opens.
        let wholeLine: DiverLine? = moment == .completed && line == .reviewOffer ? line : nil

        if var visit = state.diverVisit, visit.tankID == tankID, visit.phase != .leaving {
            // A moment taking over the demo (a stage-up, a met goal) brings the diver home, and
            // lets go of the creature if it was holding it.
            var letGo: Effect<Action> = .none
            if visit.phase == .demonstrating {
                visit.phase = .talking
                if state.simulation.isHoldingForBubbles {
                    letGo = .send(.simulation(.demonstratedLongPressEnded))
                }
            }
            visit.moment = moment
            visit.line = line
            visit.nextLine = nextLine
            visit.tapDemo = tapDemo
            visit.tapDemoStarted = false
            visit.wholeLine = wholeLine
            visit.mayProjectWalk = moment == .hello && state.diverTapTipSaid
            visit.isDepartureScheduled = false
            state.diverVisit = visit
            let shown: Effect<Action> = .send(.diverVisitShown(visitID: visit.id))
            // In place and talking already: a hello, a goal's, a tap's or a reveal's visit reads
            // its new line and goes after it. A stage-up's waits for its stage-ups; a completed
            // tank's and the two offers stay.
            // The demo's line is read the same way before the diver shows it.
            let leavesAfterLine = moment == .hello || moment == .goalMet || moment == .tapped || moment == .revealed
                || moment == .creatureTapDemo || moment == .remindersTip
            guard visit.phase == .talking, leavesAfterLine || nextLine != nil else {
                return .merge(shown, letGo, .cancel(id: CancelID.diverDeparture))
            }
            return .merge(shown, letGo, scheduleDiverDeparture(state: &state))
        }

        state.diverVisitCount += 1
        let id = state.diverVisitCount
        state.diverVisit = DiverVisit(
            id: id,
            tankID: tankID,
            moment: moment,
            line: line,
            nextLine: nextLine,
            mayProjectWalk: moment == .hello && state.diverTapTipSaid,
            phase: .arriving,
            tapDemo: tapDemo,
            isDepartureScheduled: false
        )
        state.diverVisit?.wholeLine = wholeLine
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

    #if DEBUG
    /// 02_Grow's visit (`screenshotDiverHello`): the walk projection the hello ends on - "Keep it
    /// up and Goldie reaches the next stage tomorrow." - said at once and held, so the capture
    /// finds the line up and the creature raised for it. It never leaves
    /// (`scheduleDiverDeparture` holds it).
    private func beginScreenshotDiverVisit(state: inout State) -> Effect<Action> {
        guard let tank = state.currentTank else { return .none }
        state.diverHelloOwed = false
        state.diverRevealOwed = false
        state.diverVisitCount += 1
        let id = state.diverVisitCount
        state.diverVisit = DiverVisit(
            id: id,
            tankID: tank.id,
            moment: .hello,
            line: .walkProjection(name: tank.companionName, growsUp: false, day: .tomorrow),
            nextLine: nil,
            mayProjectWalk: false,
            phase: .arriving,
            isDepartureScheduled: false
        )
        return .merge(
            .send(.diverVisitShown(visitID: id)),
            .run { [clock] send in
                try await clock.sleep(for: Self.diverArrival)
                await send(.diverArrived(visitID: id))
            }
            .cancellable(id: CancelID.diverArrival, cancelInFlight: true)
        )
    }
    #endif

    /// Says the line waiting behind the visit's own, and queues the one after it: on a first or
    /// second tank's completed screen the tank's numbers are followed by the share offer (second)
    /// or the pointer at "Start a new tank" (first).
    private func sayDiverNextLine(state: inout State) -> Effect<Action> {
        guard let next = state.diverVisit?.nextLine, let visitID = state.diverVisit?.id else { return .none }
        state.diverVisit?.line = next
        state.diverVisit?.nextLine = nil
        // The numbers said: a second tank is offered a share, a first one asked for a rating if
        // its taps never asked, and then each is pointed at the next tank.
        if case .completionStats = next, state.isDiverCompletionTalkDue {
            let after: DiverLine = if state.isDiverShareOfferDue {
                .shareOffer
            } else if state.isDiverCompletionReviewOfferDue {
                .reviewOffer
            } else {
                .startNewTankNudge
            }
            state.diverVisit?.nextLine = after
        }
        // Said once: a request cut off comes back on the next look on its own, with no second
        // congratulation.
        if next == .reviewOffer { state.$diverCompletionReviewOfferSaid.withLock { $0 = true } }
        // Offered once: a talk-through cut off at the offer replays without it.
        if next == .shareOffer { state.$diverShareOfferMade.withLock { $0 = true } }
        // The talk-through's last line: once it has come in whole, the talk is over and "Start a
        // new tank" fades in. The wait is the line's own word reveal, after the beat a new line
        // waits for the diver (as an offer's buttons wait); none under Reduce Motion, where the
        // line is drawn whole.
        guard next == .startNewTankNudge else { return .none }
        let wait: Duration = state.reduceMotion
            ? .zero
            : Self.diverArrival + .milliseconds(32) + .seconds(RevealedWords(next.text(locale: locale)).revealDuration)
        return .run { [clock] send in
            try await clock.sleep(for: wait)
            await send(.diverStartNewTankNudgeShown(visitID: visitID))
        }
        .cancellable(id: CancelID.diverStartNewTankNudge, cancelInFlight: true)
    }

    /// Starts the wait before the visit leaves: the shared word reveal's time to bring the line
    /// in and read it, and a short hold. Replaces a wait already running, which is how a tap's
    /// new line gets its own time.
    /// A visit that stays (the completed tank's, an offer's) waits only to say the line behind
    /// its first, and then stays.
    func scheduleDiverDeparture(state: inout State) -> Effect<Action> {
        #if DEBUG
        // 02_Grow's capture holds its line up for as long as the capture takes.
        if UITestLaunchArgument.screenshotDiverHello.isEnabled { return .none }
        #endif
        guard var visit = state.diverVisit else { return .none }
        guard !visit.stays || visit.nextLine != nil else {
            guard visit.isDepartureScheduled else { return .none }
            state.diverVisit?.isDepartureScheduled = false
            return .cancel(id: CancelID.diverDeparture)
        }
        visit.isDepartureScheduled = true
        // A new wait: nothing is held for the voice on the last line any more.
        visit.waitsForVoice = nil
        state.diverVisit = visit
        let wait = diverLineWait(visit.line, state: state)
        let id = visit.id
        return .merge(
            .cancel(id: CancelID.diverVoiceWait),
            .run { [clock] send in
                try await clock.sleep(for: wait)
                await send(.diverDepartureDue(visitID: id))
            }
            .cancellable(id: CancelID.diverDeparture, cancelInFlight: true)
        )
    }

    /// How long `line` stays up: the shared word reveal's time to bring it in and read it, and a
    /// short hold.
    func diverLineWait(_ line: DiverLine, state: State) -> Duration {
        let words = RevealedWords(line.text(locale: locale)).count
        let reading = WordRevealRenderer.readingTime(
            words: words,
            reveals: !state.reduceMotion,
            reduceMotion: state.reduceMotion
        )
        return .seconds(reading + Self.diverHold)
    }

    /// Holds what comes after the visit's line (`wait`) while Pixfin's voice is still saying
    /// that line, so the line is never cut off mid-word; `nil` when nothing needs to wait (the
    /// voice is off, silent, or has finished). The voice's finishing (`diverVoiceChanged`), or
    /// `diverVoiceWaitLimit` at the latest, lets it go on (`diverVoiceWaitEnded`).
    func holdForDiverVoice(_ wait: DiverVisit.VoiceWait, state: inout State) -> Effect<Action>? {
        guard var visit = state.diverVisit, visit.speakingLine != nil, visit.speakingLine == visit.line else {
            return nil
        }
        visit.waitsForVoice = wait
        state.diverVisit = visit
        let id = visit.id
        return .run { [clock] send in
            try await clock.sleep(for: Self.diverVoiceWaitLimit)
            await send(.diverVoiceWaitEnded(visitID: id))
        }
        .cancellable(id: CancelID.diverVoiceWait, cancelInFlight: true)
    }

    /// What the buddy says from its perch before it shows `demo`.
    func diverTapDemoLine(_ demo: DiverVisit.TapDemo, tank: Tank) -> DiverLine {
        switch demo {
        case .camera: .memoryDemo
        case .touch(.details): .creatureTapDemo(name: tank.companionName)
        case .touch(.doubleTap): .doubleTapDemo(name: tank.companionName)
        case .touch(.longPress): .longPressDemo(name: tank.companionName)
        }
    }

    /// Starts showing the visit's demo once its line has been read (or tapped past): its first
    /// step, off the perch.
    func startDiverTapDemo(state: inout State) -> Effect<Action> {
        guard let demo = state.diverVisit?.tapDemo, let first = demo.steps.first else { return .none }
        state.diverVisit?.tapDemoStarted = true
        return playDiverTapDemoStep(first, state: &state)
    }

    /// Plays `step` of the creature-tap demo, cueing the creature as each of its touches lands,
    /// then moves the demo on (or, after its last step, ends it).
    func playDiverTapDemoStep(_ step: DiverVisit.TapDemoStep, state: inout State) -> Effect<Action> {
        guard var visit = state.diverVisit, let tank = state.currentTank else { return .none }
        visit.phase = .demonstrating
        visit.tapDemoStep = step
        visit.isDepartureScheduled = false
        visit.waitsForVoice = nil
        if step == .memory {
            let species = tank.companionSpecies
            visit.memoryCardScene = journeyRepository.scene(
                journeyID: tank.journeyID,
                theme: species.theme,
                progress: MemoryShareData.journeyProgress(species: species, stageIndex: state.creatureStage?.index ?? 0)
            )
        }
        state.diverVisit = visit
        let id = visit.id
        let touches = Self.diverTapDemoTouches(in: step)
        let length = Self.diverTapDemoDuration(of: step)
        let next: Action = step == visit.tapDemo.steps.last
            ? .diverTapDemoFinished(visitID: id)
            : .diverTapDemoStepEnded(visitID: id)
        let played: Effect<Action> = .run { [clock] send in
            var elapsed = Duration.zero
            for (at, touch) in touches {
                try await clock.sleep(for: at - elapsed)
                elapsed = at
                await send(.diverTapDemoTouched(visitID: id, touch))
            }
            try await clock.sleep(for: length - elapsed)
            await send(next)
        }
        .cancellable(id: CancelID.diverDeparture, cancelInFlight: true)
        return .merge(.cancel(id: CancelID.diverVoiceWait), played)
    }

    /// Marks `demo` shown for good, on today, as it begins: the camera as the tour's step done, a
    /// touch as known. The next touch demo waits for a later day.
    private func markDiverTapDemoShown(_ demo: DiverVisit.TapDemo, state: inout State) {
        switch demo {
        case .camera: state.$diverCreatureTapDemoShown.withLock { $0 = true }
        case let .touch(touch): state.$diverCreatureTouchesKnown.withLock { $0 |= touch.bit }
        }
        let today = DayKey(now, calendar: .current).compactValue
        state.$diverTapDemoDay.withLock { $0 = today }
    }

    /// Fades the visit's line out, ending the visit once it is gone; the diver stays, at rest.
    private func leaveDiverVisit(state: inout State) -> Effect<Action> {
        guard var visit = state.diverVisit else { return .none }
        visit.phase = .leaving
        visit.isDepartureScheduled = false
        visit.waitsForVoice = nil
        state.diverVisit = visit
        let id = visit.id
        return .merge(
            .cancel(id: CancelID.diverArrival),
            .cancel(id: CancelID.diverVoiceWait),
            .run { [clock] send in
                try await clock.sleep(for: Self.diverDeparture)
                await send(.diverLeft(visitID: id))
            }
            .cancellable(id: CancelID.diverDeparture, cancelInFlight: true)
        )
    }

    /// Ends the visit on the spot, with its timers.
    private func endDiverVisit(state: inout State) -> Effect<Action> {
        state.diverVisit = nil
        // Whatever the buddy says next is a new talk: the voice offer may take its place.
        state.diverVoiceOfferWaitsForNextTalk = false
        return .merge(
            .cancel(id: CancelID.diverArrival),
            .cancel(id: CancelID.diverDeparture),
            .cancel(id: CancelID.diverVoiceWait)
        )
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
            // after this action decides; a completed tank's stays, and so do the two offers
            // until they are answered (an answer while one was still rising leaves from here).
            guard visit.moment != .stageUp, !visit.stays || visit.nextLine != nil else { return .none }
            return scheduleDiverDeparture(state: &state)

        case let .diverDepartureDue(visitID):
            guard
                let visit = state.diverVisit,
                visit.id == visitID,
                visit.phase == .talking,
                !visit.stays || visit.nextLine != nil
            else { return .none }
            // Its time is up, but the voice is still saying it: it goes once the voice is done.
            if let held = holdForDiverVoice(.departure, state: &state) { return held }
            // The demo's line read, the diver shows what it said, off its perch and home again.
            // Once home from the camera it says where the memories are kept, and that line read,
            // the visit is over: nothing follows a demo in place.
            if visit.moment == .creatureTapDemo {
                guard visit.tapDemoStarted else { return startDiverTapDemo(state: &state) }
                return leaveDiverVisit(state: &state)
            }
            // The last stage-up's line read, the completion held for it goes ahead, and the
            // buddy, still up, turns to congratulating the reader in place.
            if visit.moment == .stageUp, state.completionAwaitsDiverLine {
                state.completionAwaitsDiverLine = false
                return archiveCompletedTank(state: &state)
            }
            // The announcement read, the hello follows in place, with its own time to be read.
            if visit.nextLine != nil {
                let said = sayDiverNextLine(state: &state)
                return .merge(said, scheduleDiverDeparture(state: &state))
            }
            // The rating request's thanks read: a talk of its own, nothing follows it in place.
            if visit.moment == .reviewOffer {
                return leaveDiverVisit(state: &state)
            }
            // The first hello or goal's line read, the buddy says once that a tap on it says
            // more, then leaves: an owed widget offer waits for the next look rather than
            // following the tip straight away.
            if visit.moment == .hello || visit.moment == .goalMet, !state.diverTapTipSaid {
                state.$diverTapTipSaid.withLock { $0 = true }
                state.diverWidgetOfferWaitsForNextLook = true
                state.diverVoiceOfferWaitsForNextTalk = true
                state.diverVisit?.line = .tapTip
                return scheduleDiverDeparture(state: &state)
            }
            // The hello's line read, what keeping up today's walk buys the companion follows it in
            // place.
            if let projection = takeDiverWalkProjectionLine(state: &state) {
                state.diverVisit?.line = projection
                return scheduleDiverDeparture(state: &state)
            }
            // A line read on the tour's next talk after the tip - a hello's, a goal's - and the
            // tour's next step follows it in place; the demo follows the voice offer's answer.
            // An offer or tip after the tour is the whole of its talk: the next waits for the next.
            if let step = state.diverTourStepDue, step != visit.moment,
               visit.moment != .weatherOffer, visit.moment != .soundOffer, visit.moment != .remindersTip {
                return beginDiverVisit(step, state: &state)
            }
            // The hello said, an owed widget how-to is offered in its place rather than the buddy
            // ducking away and rising again for it. Not after its own "Not now", nor after the
            // tap tip or the voice offer, which held it back.
            if visit.moment != .widgetSuggestion, state.isDiverWidgetSuggestionDue {
                return beginDiverVisit(.widgetSuggestion, state: &state)
            }
            return leaveDiverVisit(state: &state)

        case let .diverLeft(visitID):
            guard let visit = state.diverVisit, visit.id == visitID, visit.phase == .leaving else {
                return .none
            }
            state.diverVisit = nil
            // Whatever the buddy says next is a new talk: the voice offer may take its place.
            state.diverVoiceOfferWaitsForNextTalk = false
            return .none

        case let .diverTapDemoTouched(visitID, touch):
            guard let visit = state.diverVisit, visit.id == visitID, visit.phase == .demonstrating else {
                return .none
            }
            switch touch {
            case .doubleTap: return .send(.simulation(.demonstratedDoubleTap))
            case .longPress: return .send(.simulation(.demonstratedLongPress))
            case .longPressEnded: return .send(.simulation(.demonstratedLongPressEnded))
            case .photoTaken:
                // A sound of the scene's, like the creature's: heard only where they are.
                guard state.isSceneVisible, state.isForeground, !state.isUnderFullScreenCover else { return .none }
                return .run { [soundEffectService] _ in
                    await soundEffectService.play(SoundEffectID.cameraShutter)
                }
            }

        case let .diverTapDemoStepEnded(visitID):
            guard let visit = state.diverVisit, visit.id == visitID, visit.phase == .demonstrating else {
                return .none
            }
            let steps = visit.tapDemo.steps
            guard let index = steps.firstIndex(of: visit.tapDemoStep), index + 1 < steps.count else {
                return .none
            }
            return playDiverTapDemoStep(steps[index + 1], state: &state)

        case let .diverVoiceChanged(visitID, line, speaking):
            guard var visit = state.diverVisit, visit.id == visitID else { return .none }
            if speaking {
                visit.speakingLine = line
                state.diverVisit = visit
                return .none
            }
            guard visit.speakingLine == line else { return .none }
            visit.speakingLine = nil
            state.diverVisit = visit
            // A line held for the voice goes on, after a breath.
            guard visit.waitsForVoice != nil, visit.line == line else { return .none }
            return .run { [clock] send in
                try await clock.sleep(for: Self.diverVoiceTail)
                await send(.diverVoiceWaitEnded(visitID: visitID))
            }
            .cancellable(id: CancelID.diverVoiceWait, cancelInFlight: true)

        case let .diverVoiceWaitEnded(visitID):
            guard var visit = state.diverVisit, visit.id == visitID, let wait = visit.waitsForVoice else {
                return .none
            }
            // Said, or waited for long enough: what was held goes on, and holds no more.
            visit.waitsForVoice = nil
            visit.speakingLine = nil
            state.diverVisit = visit
            switch wait {
            case .departure: return .send(.diverDepartureDue(visitID: visitID))
            }

        case let .diverTapDemoFinished(visitID):
            guard let visit = state.diverVisit, visit.id == visitID, visit.phase == .demonstrating else {
                return .none
            }
            // Home on its perch.
            state.diverVoiceOfferWaitsForNextTalk = false
            // Home from the camera, it says from its perch where the memories are kept, a line
            // read like any other before the visit leaves. Home from the companion's side the
            // visit is over.
            if visit.tapDemo == .camera {
                state.diverVisit?.phase = .talking
                state.diverVisit?.line = .memoryGalleryTip
                return scheduleDiverDeparture(state: &state)
            }
            state.diverVisit = nil
            return .none

        case .diverTapped:
            // The resting diver, or one whose line is fading: a visit of its own, with another
            // line. Not while the scene is still, which would end it on the spot.
            guard let visit = state.diverVisit, visit.phase != .leaving else {
                guard state.showsDiver, state.canAnimateScene else { return .none }
                state.diverConsecutiveTaps += 1
                // The fourth tap in a row on a first tank well on its way: the buddy asks for a
                // rating, as its own talk.
                if state.isDiverTapReviewOfferDue {
                    markDiverTapTipMoot(state: &state)
                    return beginDiverVisit(.reviewOffer, state: &state)
                }
                // The tour's next talk after the tap tip: the tap is answered with its next step.
                if let step = state.diverTourStepDue { return beginDiverVisit(step, state: &state) }
                markDiverTapTipMoot(state: &state)
                return beginDiverVisit(.tapped, state: &state)
            }
            // Not while it asks something: the question stays until a button answers it. Nor
            // while it is off its perch for the demo.
            guard !visit.hasButtons, !visit.awaitsLocation, visit.phase != .demonstrating else { return .none }
            state.diverConsecutiveTaps += 1
            // The fourth tap in a row on a first tank well on its way: the buddy asks for a rating,
            // in place.
            if state.isDiverTapReviewOfferDue {
                markDiverTapTipMoot(state: &state)
                return beginDiverVisit(.reviewOffer, state: &state)
            }
            // A tap on the day's announcement moves on to the hello waiting behind it.
            if visit.nextLine != nil {
                markDiverTapTipMoot(state: &state)
                let said = sayDiverNextLine(state: &state)
                guard visit.isDepartureScheduled else { return said }
                return .merge(said, scheduleDiverDeparture(state: &state))
            }
            // A tap on the demo's line skips ahead to the showing, rather than saying it again.
            if visit.moment == .creatureTapDemo, !visit.tapDemoStarted {
                return startDiverTapDemo(state: &state)
            }
            // The tour's next talk after the tap tip, in place: its next step.
            if let step = state.diverTourStepDue { return beginDiverVisit(step, state: &state) }
            markDiverTapTipMoot(state: &state)
            // A tap on the hello's line skips ahead to the walk projection behind it.
            let line = takeDiverWalkProjectionLine(state: &state) ?? pickDiverLine(.tapped, state: &state)
            state.diverVisit?.line = line
            // The wait before it leaves starts over for the new line, where one was running.
            guard visit.isDepartureScheduled else { return .none }
            return scheduleDiverDeparture(state: &state)

        case .diverWidgetGuideTapped:
            guard
                let visit = state.diverVisit,
                visit.phase != .leaving,
                visit.asksAboutWidgetGuide,
                let guide = state.diverWidgetGuideOffered
            else { return .none }
            state.diverWidgetGuideOffered = nil
            state.widgetGuide = guide
            // Its question answered, its line goes behind the sheet.
            return leaveDiverVisit(state: &state)

        case let .handOffCurtainChanged(up):
            guard up != state.handOffCurtainUp else { return .none }
            state.handOffCurtainUp = up
            // Up again before the quiet ended: the quiet starts over once it goes.
            guard !up else {
                state.diverQuietAfterHandOff = false
                return .cancel(id: CancelID.diverHandOffQuiet)
            }
            state.diverQuietAfterHandOff = true
            return .run { [clock] send in
                try await clock.sleep(for: Self.diverHandOffQuiet)
                await send(.diverHandOffQuietEnded)
            }
            .cancellable(id: CancelID.diverHandOffQuiet, cancelInFlight: true)

        case .diverHandOffQuietEnded:
            state.diverQuietAfterHandOff = false
            return .none

        case .diverWidgetGuideDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutWidgetGuide else {
                return .none
            }
            // Turned down for good: Settings' Widgets section keeps the same how-to, which the
            // buddy's answer points at before its line goes.
            state.diverWidgetGuideOffered = nil
            state.diverVisit?.line = .widgetSuggestionDeclined
            if visit.phase == .arriving { return .none }
            return scheduleDiverDeparture(state: &state)

        case .diverWeatherTurnedOn:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutWeather else {
                return .none
            }
            // The buttons go while location is settled: the system's prompt where the app has
            // never asked, the answer it already has otherwise.
            state.diverVisit?.awaitsLocation = true
            return .run { [locationService] send in
                let status = await locationService.authorizationStatus()
                guard status == .notDetermined else {
                    await send(.diverWeatherLocationAnswered(status, prompted: false))
                    return
                }
                // `nil`: the prompt could not be shown (Location Services off for the device).
                let answer = try? await locationService.requestWhenInUseAuthorization()
                await send(.diverWeatherLocationAnswered(answer, prompted: true))
            }

        case let .diverWeatherLocationAnswered(answer, prompted):
            let allowed = answer == .allowed
            if let answer { state.locationAuthorization = answer }
            // Weather is the same switch Settings' Appearance section flips, and it fetches now
            // rather than at the next return. Refused at the prompt just now, the switch stays
            // off: the reader has just said no.
            var fetch: Effect<Action> = .none
            if allowed {
                state.$weatherEnabled.withLock { $0 = true }
                fetch = .send(.refreshWeather)
            } else if !prompted, answer == .denied {
                // Refused some time before, iOS shows no prompt again: Pixfin's page in the
                // iOS Settings app is the only way to allow it, as Settings' Location row does.
                // The switch goes on first, so the return from there - which re-reads the
                // permissions - draws the sky if location was allowed, and turns the switch back
                // off if it was not.
                state.$weatherEnabled.withLock { $0 = true }
                fetch = .run { [openURL] _ in
                    guard let url = URL(string: Self.systemSettingsURLString) else { return }
                    _ = await openURL(url)
                }
            }
            // The answer may come after the visit has gone (the prompt took the app out of the
            // active scene): the switch is set all the same, and nothing is said.
            guard let visit = state.diverVisit, visit.awaitsLocation, visit.phase != .leaving else {
                return fetch
            }
            state.diverVisit?.awaitsLocation = false
            state.diverVisit?.line = allowed ? .weatherTurnedOn : .weatherNeedsLocation
            if visit.phase == .arriving { return fetch }
            return .merge(fetch, scheduleDiverDeparture(state: &state))

        case .diverWeatherDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutWeather else {
                return .none
            }
            state.diverVisit?.line = .weatherDeclined
            if visit.phase == .arriving { return .none }
            return scheduleDiverDeparture(state: &state)

        case let .diverStartNewTankNudgeShown(visitID):
            // The talk-through is over: "Start a new tank" fades in, and a later look at this
            // tank is congratulated without the offer again.
            guard
                let visit = state.diverVisit,
                visit.id == visitID,
                visit.line == .startNewTankNudge
            else { return .none }
            state.diverCompletionTalkFinishedTankID = state.currentTank?.id
            return .none

        case .diverReviewAccepted:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksForReview else {
                return .none
            }
            state.diverVisit?.line = .reviewThanks
            // Asked for good: only a tapped "Rate Pixfin" counts as made.
            state.$diverReviewOfferMade.withLock { $0 = true }
            // Apple decides whether its dialog shows (at most three times a year, never once the
            // reader has turned rating requests off), and says nothing either way.
            let review: Effect<Action> = .run { [reviewPromptService] _ in
                await reviewPromptService.requestReview()
            }
            // On a first tank's completed screen the talk goes on to the next tank; on taps the
            // visit leaves once the thanks is read.
            if visit.moment == .completed { state.diverVisit?.nextLine = .startNewTankNudge }
            if visit.phase == .arriving { return review }
            return .merge(review, scheduleDiverDeparture(state: &state))

        case .diverShareTapped, .diverShareDeclined:
            guard
                let visit = state.diverVisit,
                visit.phase != .leaving,
                visit.asksAboutSharing,
                let name = state.currentTank?.companionName
            else { return .none }
            // Either way the buddy stays, as the completed tank's visit does, and says where the
            // creature can be shared from later: its Gallery entry.
            // Then, its answer read, it points at the next tank, and "Start a new tank" comes in.
            state.diverVisit?.nextLine = .startNewTankNudge
            guard case .diverShareTapped = action else {
                state.diverVisit?.line = .shareDeclined(name: name)
                return scheduleDiverDeparture(state: &state)
            }
            state.diverVisit?.line = .shareTaken(name: name)
            return .merge(.send(.shareCompletionTapped), scheduleDiverDeparture(state: &state))

        case .diverVoiceTurnedOn, .diverVoiceDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutVoice else {
                return .none
            }
            let turnedOn: Bool
            if case .diverVoiceTurnedOn = action { turnedOn = true } else { turnedOn = false }
            // Answered for good, either way. The voice is the same switch Settings' Sound section
            // keeps, so the answer itself is the first line said aloud.
            state.$diverVoiceOfferAnswered.withLock { $0 = true }
            if turnedOn { state.$diverVoiceEnabled.withLock { $0 = true } }
            // The buddy's answer says where the switch is, then the demo follows it in place; an
            // owed widget offer waits for the next look rather than following one question with
            // another.
            state.diverWidgetOfferWaitsForNextLook = true
            state.diverVisit?.line = turnedOn ? .voiceTurnedOn : .voiceDeclined
            if visit.phase == .arriving { return .none }
            return scheduleDiverDeparture(state: &state)

        case .diverSoundTurnedOn, .diverSoundDeclined:
            guard let visit = state.diverVisit, visit.phase != .leaving, visit.asksAboutSound else {
                return .none
            }
            let turnedOn: Bool
            if case .diverSoundTurnedOn = action { turnedOn = true } else { turnedOn = false }
            // Answered for good, either way. Sound is the same switch Settings' Sound section
            // flips; the tank's view hears the change and starts the water's loop.
            state.$diverSoundOfferAnswered.withLock { $0 = true }
            if turnedOn { state.$soundEnabled.withLock { $0 = true } }
            // The buddy's answer says where the switch is, and an owed widget offer waits for the
            // next look rather than following one question with another.
            state.diverWidgetOfferWaitsForNextLook = true
            state.diverVisit?.line = turnedOn ? .soundTurnedOn : .soundDeclined
            if visit.phase == .arriving { return .none }
            return scheduleDiverDeparture(state: &state)

        default:
            return .none
        }
    }

    /// Pixfin's own page in the iOS Settings app, where location is allowed once the reader has
    /// refused it.
    static var systemSettingsURLString: String {
        #if canImport(UIKit)
        UIApplication.openSettingsURLString
        #else
        "app-settings:"
        #endif
    }

    /// A reader who has tapped the diver knows a tap says more, so the tip is never said. The
    /// tour carries on as after the tip: the voice offer waits for the next talk.
    private func markDiverTapTipMoot(state: inout State) {
        guard !state.diverTapTipSaid else { return }
        state.$diverTapTipSaid.withLock { $0 = true }
        state.diverVoiceOfferWaitsForNextTalk = true
    }

    /// What keeping up today's walk buys the companion - "Keep it up and Pip reaches the next
    /// stage by Thursday." - following a hello's line in place, or `nil` where none is due;
    /// asked once per hello, which it then never asks again. Said on a running tank whose steps
    /// reach it, from today's walk, only where the projection is honest (the next stage at most
    /// six days out at this goal, `DailyWalkProjection`), and with nothing else to follow the
    /// hello (a tour step, the widget offer), so a hello is never more than its opening, its
    /// line and one more.
    private func takeDiverWalkProjectionLine(state: inout State) -> DiverLine? {
        guard let visit = state.diverVisit, visit.mayProjectWalk else { return nil }
        state.diverVisit?.mayProjectWalk = false
        let now = self.now
        guard
            state.phase == .active,
            !state.showsStepsConnectPrompt,
            state.dailyWalk?.day == DayKey(now),
            state.diverTourStepDue == nil,
            !state.isDiverWidgetSuggestionDue,
            let tank = state.currentTank,
            let projection = state.dailyWalkProjection
        else { return nil }
        let day: WalkProjectionDay = switch projection.daysFromToday {
        case ...0: .today
        case 1: .tomorrow
        default: .by(Calendar.current.date(byAdding: .day, value: projection.daysFromToday, to: now) ?? now)
        }
        return .walkProjection(name: tank.companionName, growsUp: projection.milestone == .growsUp, day: day)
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
        let stage = tank.companionSpecies.growthStage(at: diverStageIndex(state: state, tank: tank))
        let stageName = String(localized: LocalizedStringResource(
            String.LocalizationValue(stage.nameKey),
            locale: locale,
            bundle: .atURL(Bundle.sharedUI.bundleURL)
        ))
        let walk = state.dailyWalk.flatMap { $0.day == today ? $0 : nil }
        let days = state.completedRecord?.daysToComplete
            ?? TankDayCounter.dayNumber(startedAt: tank.startedAt, now: tank.completedAt ?? now)
        let species = tank.companionSpecies
        let speciesName = String(localized: LocalizedStringResource(
            String.LocalizationValue(species.displayNameKey),
            locale: locale,
            bundle: .atURL(Bundle.sharedUI.bundleURL)
        ))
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
            daysTogether: days,
            habitat: species.theme,
            // A missing catalog entry resolves to its key, which is never said.
            speciesName: speciesName == species.displayNameKey ? nil : speciesName,
            speciesID: species.id,
            barProgress: state.diverBarProgress
        )
    }

    /// Where a fresh breeze starts on the Beaufort scale: wind a walker leans into.
    static let diverWindyKilometresPerHour = 29.0

    /// The weather the buddy has lines for, from the sky the tank draws. Wind comes after rain
    /// and snow, which are what the sky shows, and before the rest: a fresh breeze (Beaufort 5)
    /// or more is what a walker feels first.
    static func diverWeather(_ forecast: TankForecast?, at now: Date) -> DiverLineContext.Weather? {
        guard let forecast else { return nil }
        switch forecast.condition {
        case .rain, .thunderstorm:
            return .rain
        case .snow:
            return .snow
        case .cloudy, .fog, .clear, .partlyCloudy:
            break
        }
        if let wind = forecast.windSpeed,
           wind.converted(to: .kilometersPerHour).value >= diverWindyKilometresPerHour {
            return .wind
        }
        switch forecast.condition {
        case .rain, .thunderstorm, .snow:
            return nil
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

/// Where the diving buddy is drawn: hung off the top edge of the view it peeks over (the steps
/// panel, or the Share and "Start a new tank" row on a completed tank), trailing, its bottom on that edge. An overlay,
/// so the panel under it never moves.
///
/// A zero-height strip along the edge carries the diver as an overlay aligned to its bottom, so
/// it stands on the edge whatever its line's height, with no measuring.
/// Where the diving buddy's line stands on a wide tank: beside the creature, in the water to
/// its leading side, rather than under it beside the diver. A tank wider than the water above
/// its steps panel is tall (an iPad or an iPhone Duo opened out, in landscape) leaves that water
/// short, and a line under the creature ran up over it; the room beside it was empty. Where
/// there is room enough there (`minWidth`), the line and an offer's buttons stand from the
/// panel's leading edge to a gap short of the creature's resting leading edge, their middle
/// level with the creature's, which stays where it rests rather than rising for the line, and
/// the panel stays in view under the buttons.
struct TankDiverSideLine: Equatable {
    /// The line's width.
    var width: CGFloat
    /// How far above the edge the diver stands on the line's middle is: the creature's resting
    /// centre.
    var centreAbove: CGFloat

    /// The narrowest room beside the creature the line stands in; narrower, it stays under it.
    static let minWidth: CGFloat = 240
    /// The widest the line is drawn there, so it stays a line's measure from the creature.
    static let maxWidth: CGFloat = 420
    /// Kept clear between the line's trailing edge and the creature's resting leading edge: two
    /// of the line's usual gaps, so the creature's sway never brushes it.
    static let creatureGap: CGFloat = 32

    /// The line's place for a steps panel at `panel` and a creature resting centred at
    /// `creatureCentre`, `creatureWidth` wide, all in global points; nil where it stays beside
    /// the diver: a tank taller than wide, an unmeasured creature, or too little room.
    static func make(panel: CGRect, creatureCentre: CGPoint?, creatureWidth: CGFloat) -> Self? {
        guard
            panel.width > 0,
            panel.width > panel.minY,
            let creatureCentre,
            creatureCentre.x > 0, creatureCentre.y > 0, creatureCentre.y < panel.minY,
            creatureWidth > 0
        else { return nil }
        let room = creatureCentre.x - creatureWidth / 2 - creatureGap - panel.minX
        guard room >= minWidth else { return nil }
        return Self(width: min(room, maxWidth), centreAbove: panel.minY - creatureCentre.y)
    }
}

struct TankDiverVisitAnchor: View {

    let store: StoreOf<TankFeature>
    /// Where the line stands beside the creature on a wide tank, or nil to keep it beside the
    /// diver (`TankDiverSideLine`).
    var sideLine: TankDiverSideLine? = nil

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .frame(width: geometry.size.width, height: 0)
                .overlay(alignment: .bottomTrailing) {
                    if store.showsDiver {
                        TankDiverVisitView(
                            visit: store.diverVisit,
                            availableWidth: geometry.size.width,
                            // The screen above the edge the diver stands on: its water, which
                            // the grown diver is held to a share of.
                            waterHeight: geometry.frame(in: .global).minY,
                            lineRoom: store.creatureRestingBottomY.map {
                                geometry.frame(in: .global).minY - $0
                            },
                            // The anchor fills the panel it overlays: its height is the room
                            // the faded panel gives the line and its buttons.
                            roomBelowEdge: store.diverHidesStepsPanel && sideLine == nil ? geometry.size.height : 0,
                            sideLine: sideLine,
                            reduceMotion: store.reduceMotion,
                            onTap: { store.send(.diverTapped) },
                            onShowWidgetGuide: { store.send(.diverWidgetGuideTapped) },
                            onDeclineWidgetGuide: { store.send(.diverWidgetGuideDeclined) },
                            onTurnOnVoice: { store.send(.diverVoiceTurnedOn) },
                            onDeclineVoice: { store.send(.diverVoiceDeclined) },
                            onTurnOnSound: { store.send(.diverSoundTurnedOn) },
                            onDeclineSound: { store.send(.diverSoundDeclined) },
                            onTurnOnWeather: { store.send(.diverWeatherTurnedOn) },
                            onDeclineWeather: { store.send(.diverWeatherDeclined) },
                            onShare: { store.send(.diverShareTapped) },
                            onDeclineShare: { store.send(.diverShareDeclined) },
                            onRate: { store.send(.diverReviewAccepted) },
                            onVoice: { store.send(.diverVoiceChanged(visitID: $0, $1, speaking: $2)) }
                        )
                        // Into the chrome's side margin: the canvas's empty trailing side
                        // reaches past the panel's edge, so the diver stands nearer the screen's.
                        .padding(.trailing, -TankDiverVisitView.edgeOverhang)
                        // The line's key words take a colour that stands out on this water.
                        .sceneOverlayWater(journeyID: store.currentTank?.journeyID ?? "")
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
        }
    }
}

/// The diving buddy on the tank: the diver always peeking over the edge below it, the edge
/// cropping its body a little above the shoulders so the helmet is big, at rest between visits;
/// on a visit it turns to the moment's pose and face, and its line stands on its leading side,
/// centred in the water between the creature's resting bottom edge and the edge it stands on,
/// and growing upward from that edge when it is longer than the room, never down over it.
/// Without a measured creature (the snapshot suites) the line centres on the helmet.
///
/// Built from `DiverWithLine`'s two parts, `DiverLineView` and `DiverView`, rather than from
/// `DiverWithLine` itself, which centres its line on the helmet whatever its length: a long line
/// would then reach down past the crop and over the panel.
///
/// **Motion:** a visit starts with a small hop, its line starting once the diver has turned to
/// it, and the line fades out when it goes. Under Reduce Motion there is no hop. Drawn still
/// where the creature scenes are switched off (the snapshot suites), its line whole.
///
/// **The widget offer** draws two buttons under its line, "Show me how" (accent-tinted, as every
/// forward control is) and "Not now", which take the line's column and come in with it. **The
/// voice offer** draws "Turn on voice" and "Not now" the same way, and **the sound offer** "Turn
/// on sound" and "Not now".
///
/// **VoiceOver:** one button, "Pixfin, your diving buddy", whose value is the line while there is
/// one; activating it asks for another line. The line is announced when a visit starts and when a
/// tap changes it. An offer's two buttons are elements of their own after it.
struct TankDiverVisitView: View {

    /// The visit under way, or nil while the diver rests.
    let visit: TankFeature.DiverVisit?
    /// The width the buddy may take, line and diver together.
    let availableWidth: CGFloat
    /// How far the edge the diver stands on is from the screen's top: the water above it.
    var waterHeight: CGFloat = .infinity
    /// The height between the creature's resting bottom edge and the edge the diver stands on,
    /// which the line centres itself in; nil while the creature is not measured.
    var lineRoom: CGFloat? = nil
    /// How far below the edge the line may reach: the steps panel's height while it is faded
    /// for the buddy's buttons, else 0. The diver stays on the edge.
    var roomBelowEdge: CGFloat = 0
    /// Where the line stands beside the creature on a wide tank; nil keeps it beside the diver.
    var sideLine: TankDiverSideLine? = nil
    let reduceMotion: Bool
    let onTap: () -> Void
    /// The widget offer's "Show me how".
    var onShowWidgetGuide: () -> Void = {}
    /// The widget offer's "Not now".
    var onDeclineWidgetGuide: () -> Void = {}
    /// The voice offer's "Turn on voice".
    var onTurnOnVoice: () -> Void = {}
    /// The voice offer's "Not now".
    var onDeclineVoice: () -> Void = {}
    /// The sound offer's "Turn on sound".
    var onTurnOnSound: () -> Void = {}
    /// The sound offer's "Not now".
    var onDeclineSound: () -> Void = {}
    /// "Turn on weather" under the weather offer.
    var onTurnOnWeather: () -> Void = {}
    /// "Not now" under the weather offer.
    var onDeclineWeather: () -> Void = {}
    /// "Share" under a second tank's share offer.
    var onShare: () -> Void = {}
    /// "Not now" under the share offer.
    var onDeclineShare: () -> Void = {}
    /// "Rate Pixfin" under the rating request.
    var onRate: () -> Void = {}
    /// Pixfin's voice starting a line of the visit (`true`), or finishing it (`false`).
    var onVoice: (_ visitID: Int, DiverLine, _ speaking: Bool) -> Void = { _, _, _ in }

    @Environment(\.pixfinCreatureScenesEnabled) private var scenesEnabled
    @Environment(\.locale) private var locale
    /// Counts the visits begun while this view is up, which each start with a hop.
    @State private var hops = 0
    /// The lamps' glow, flashed when the goal's high five lands.
    @State private var lampBrightness = 1.0
    /// Whether an offer's buttons are in: only once its line has fully come in, so the line is
    /// read before anything asks for an answer. Their room is kept from the start, so the line
    /// does not move when they arrive.
    @State private var buttonsShownFor: ButtonsReveal?
    /// Counts the tap tip's ghost-finger taps played while this view is up: one per tip.
    @State private var tapHints = 0

    private var buttonsReveal: ButtonsReveal { ButtonsReveal(visitID: visit?.id, line: visit?.line) }
    /// Keyed on the visit and its line, so a new offer never starts with the last one's buttons.
    private var buttonsShown: Bool { buttonsShownFor == buttonsReveal }

    /// The widest the line and diver get together: on an iPad the line would otherwise run
    /// across the whole panel.
    static let maximumWidth: CGFloat = 520

    /// The diver's canvas width for the room the buddy has: on a phone 58% of it, at most 320 pt,
    /// well up from the onboarding diver page's (46%, at most 260 pt), so the buddy standing on
    /// the tank reads bigger than the one the tour introduced; on an iPad, grown by the diver's
    /// wide-page rule (`DiverSizing`) at the tank's own, larger share and cap.
    ///
    /// **Held to the water's height too.** Grown from the width alone, a wide, short screen (an
    /// iPhone Duo opened out in landscape) would have stood a diver over half the water's height
    /// over the panel, so the part showing above the edge is held to `maxWaterShare` of the
    /// water above it. Never below the phone size.
    static func diverWidth(forAvailableWidth width: CGFloat, waterHeight: CGFloat = .infinity) -> CGFloat {
        let phone = phoneDiverWidth(forAvailableWidth: width)
        let grown = DiverSizing.canvasWidth(
            phoneWidth: phone,
            pageWidth: width,
            share: DiverSizing.tankPageShare,
            maxWidth: DiverSizing.tankMaxWidth
        )
        let tallest = waterHeight * maxWaterShare / DiverPeek.shownHeight(canvasWidth: 1)
        return max(phone, min(grown, tallest))
    }

    /// The most of the water above the edge the diver's shown part may stand in, once grown.
    static let maxWaterShare: CGFloat = 0.25

    /// The diver's canvas on a phone.
    static func phoneDiverWidth(forAvailableWidth width: CGFloat) -> CGFloat {
        min(320, min(width, maximumWidth) * 0.58)
    }

    /// The widest the line and diver get together for the room the buddy has: `maximumWidth`,
    /// widened by however much the diver grows on an iPad, so its line keeps its width.
    static func blockWidth(forAvailableWidth width: CGFloat, waterHeight: CGFloat = .infinity) -> CGFloat {
        let growth = diverWidth(forAvailableWidth: width, waterHeight: waterHeight)
            - phoneDiverWidth(forAvailableWidth: width)
        return min(width, maximumWidth + growth)
    }

    /// How far the diver's canvas reaches past the edge's trailing end: through the chrome's
    /// 20 pt side margin and a little past the screen's edge. Only the canvas's empty trailing
    /// side (kept for the arms, about a fifth of it) goes there, so the body stands close to the
    /// screen's edge and never touches it.
    static let edgeOverhang: CGFloat = 36

    /// The least room between the line (or the offer's buttons) and the creature above it or the
    /// edge below it.
    static let lineGap: CGFloat = 16

    var body: some View {
        let width = Self.blockWidth(forAvailableWidth: availableWidth, waterHeight: waterHeight)
        let diverWidth = Self.diverWidth(forAvailableWidth: availableWidth, waterHeight: waterHeight)
        let shown = DiverPeek.shownHeight(canvasWidth: diverWidth)
        let helmet = DiverPeek.helmetHeightAboveEdge(canvasWidth: diverWidth)
        let animates = scenesEnabled
        let talking = visit?.showsLine ?? false
        // Off its perch for the creature-tap demo, which draws it instead.
        let demonstrating = visit?.phase == .demonstrating
        HStack(alignment: .bottom, spacing: 8) {
            if let visit, sideLine == nil {
                lineColumn(visit, animates: animates)
                // Clear of the creature above and the panel below, so a line long enough to fill
                // the room never sits on either.
                .padding(.vertical, Self.lineGap)
                // Centred between the creature and the edge while it fits there (on the helmet,
                // with no creature measured); longer, it grows upward from the edge.
                .frame(
                    minHeight: (lineRoom.map { max(0, $0) } ?? helmet * 2) + roomBelowEdge,
                    alignment: .center
                )
                // The column hangs below the diver's edge by the faded panel's height, so it
                // centres over both rooms together.
                .padding(.bottom, -roomBelowEdge)
                .animation(.easeInOut(duration: 0.25), value: roomBelowEdge)
                .modifier(LineColumnPresence(visit: visit, talking: talking, animates: animates))
            }
            Button(action: onTap) {
                DiverView(
                    appearance: .default,
                    pose: visit?.pose ?? .rest,
                    expression: visit?.expression ?? .happy,
                    lampBrightness: lampBrightness
                )
                .frame(width: diverWidth)
                .keyframeAnimator(initialValue: 0.0, trigger: hops) { content, lift in
                    content.offset(y: -lift)
                } keyframes: { _ in
                    SpringKeyframe(10, duration: 0.2)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                }
                .frame(width: diverWidth, height: shown, alignment: .top)
                .clipped()
                // The tap tip's ghost finger: one tap on the helmet, the diver squashing under it.
                .keyframeAnimator(
                    initialValue: TankDiverTapHint.Values(),
                    trigger: tapHints
                ) { [reduceMotion] content, hint in
                    content
                        .scaleEffect(
                            x: 1 + TankDiverTapHint.squashWidth * (reduceMotion ? 0 : hint.squash),
                            y: 1 - TankDiverTapHint.squashHeight * (reduceMotion ? 0 : hint.squash),
                            anchor: .bottom
                        )
                        .overlay {
                            TankDiverTapHint(values: hint, canvasWidth: diverWidth, reduceMotion: reduceMotion)
                        }
                } keyframes: { _ in
                    TankDiverTapHint.keyframes()
                }
                .contentShape(Rectangle())
                // Where the creature-tap demo takes the diver from and brings it back to.
                .anchorPreference(key: DiverTapDemoAnchorsKey.self, value: .bounds) { DiverTapDemoAnchors(perch: $0) }
                .opacity(demonstrating || Self.hidesDiverForCapture ? 0 : 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Tank.Diver.Label", bundle: .module))
            .accessibilityValue(Text(verbatim: lineString))
            .accessibilityIdentifier(AccessibilityID.Tank.diverVisit)
            // Read before the offer's buttons, which stand to its leading side.
            .accessibilitySortPriority(1)
        }
        // Beside the creature on a wide tank, the row keeps only the diver, and the line stands
        // from the panel's leading edge, its middle level with the creature's.
        .frame(maxWidth: sideLine == nil ? width : .infinity, alignment: .trailing)
        .overlay(alignment: .bottomLeading) {
            if let visit, let sideLine {
                lineColumn(visit, animates: animates)
                    .frame(width: sideLine.width, alignment: .leading)
                    .frame(height: max(0, 2 * sideLine.centreAbove), alignment: .center)
                    .modifier(LineColumnPresence(visit: visit, talking: talking, animates: animates))
            }
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            guard visit != nil else { return }
            AccessibilityNotification.Announcement(lineString).post()
        }
        .onChange(of: visit?.id) { _, id in
            guard id != nil else { return }
            AccessibilityNotification.Announcement(lineString).post()
            if animates, !reduceMotion { hops += 1 }
        }
        .onChange(of: visit?.line) { old, new in
            // A new visit's line is announced with the visit; this is a tap's new line.
            guard old != nil, new != nil else { return }
            AccessibilityNotification.Announcement(lineString).post()
        }
        // An offer's buttons wait for its line to come in whole.
        .task(id: buttonsReveal) {
            await revealButtons(animates: animates)
        }
        // The tap tip's line come in, the ghost finger shows the tap it talks about.
        .task(id: tapHintCue) {
            await cueTapHint(animates: animates)
        }
        // The goal's high five lands as the creature's loop-the-loop ends: the lamps flash.
        .task(id: visit?.moment) {
            guard animates, visit?.moment == .goalMet else { return }
            try? await Task.sleep(for: Reaction.loop.duration)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.12)) { lampBrightness = 2 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeIn(duration: 0.4)) { lampBrightness = 1 }
        }
    }

    /// Whether the diver and its line are drawn invisible, their places kept: 02_Grow's App Store
    /// capture (`screenshotDiverHello`), over which the studio stands a large Pixfin of its own
    /// and sets the line in a speech bubble, so the phone's would be a second Pixfin and a second
    /// line in the frame.
    private static var hidesDiverForCapture: Bool {
        #if DEBUG
        UITestLaunchArgument.screenshotDiverHello.isEnabled
        #else
        false
        #endif
    }

    /// The line, and an offer's buttons under it.
    private func lineColumn(_ visit: TankFeature.DiverVisit, animates: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            DiverLineView(
                visit.line,
                reveals: animates,
                drawsWhole: visit.drawsLineWhole,
                revealDelay: animates ? TankFeature.diverArrival : .zero,
                onVoice: { line, speaking in onVoice(visit.id, line, speaking) }
            )
            // A new line takes the old one's place at once and comes in a word at a time.
            // Never cross-faded: a line that changes as it comes into view (the
            // creature-tap demo's next line) would otherwise flash the old one as it fades
            // in, the old words fading out under the new.
            .transaction(value: visit.line) { $0.animation = nil }
            // The water behind the line stays the creature's: only the diver and the
            // offer's buttons take a touch.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // 02_Grow's capture draws its own speech bubble over the water, so the app's line
            // goes invisible there too, keeping its place for the marker below.
            .opacity(Self.hidesDiverForCapture ? 0 : 1)
            #if DEBUG
            .background { DiverLineCaptureMarker() }
            #endif

            Group {
                if visit.asksAboutWidgetGuide {
                    widgetGuideButtons
                } else if visit.asksAboutVoice {
                    voiceButtons
                } else if visit.asksAboutSound {
                    soundButtons
                } else if visit.asksAboutWeather {
                    weatherButtons
                } else if visit.asksAboutSharing {
                    shareButtons
                } else if visit.asksForReview {
                    reviewButtons
                }
            }
            .opacity(buttonsShown ? 1 : 0)
            .allowsHitTesting(buttonsShown)
            .accessibilityHidden(!buttonsShown)
            // Disabled as well: the glass buttons stay in the accessibility tree through
            // `accessibilityHidden`, so without it VoiceOver could press an answer nobody can see,
            // and UI automation finds them tappable while every touch still falls through.
            .disabled(!buttonsShown)
            .transition(.opacity)
        }
    }

    /// The line column's coming and going, wherever it stands.
    private struct LineColumnPresence: ViewModifier {
        let visit: TankFeature.DiverVisit
        let talking: Bool
        let animates: Bool

        func body(content: Content) -> some View {
            content
                // A new visit is a new line, revealed from its first word again.
                .id(visit.id)
                .opacity(talking ? 1 : 0)
                // The offer's buttons take no touch while the line is fading.
                .allowsHitTesting(talking)
                .animation(.easeInOut(duration: 0.25), value: visit.hasButtons)
                .animation(animates ? .easeIn(duration: 0.3) : nil, value: talking)
                .transition(.opacity)
        }
    }

    /// What starts an offer's buttons over: a new visit, or a new line in the same one.
    private struct ButtonsReveal: Equatable {
        let visitID: Int?
        let line: DiverLine?
    }

    /// Hides an offer's buttons, then brings them in once its line has come in a word at a time
    /// (after the diver's arrival, as the line waits for it); at once where the line is drawn
    /// whole (Reduce Motion, the snapshot suites).
    private func revealButtons(animates: Bool) async {
        guard let visit, visit.hasButtons else { return }
        let reveal = buttonsReveal
        guard animates, !reduceMotion, !visit.drawsLineWhole else {
            buttonsShownFor = reveal
            return
        }
        let words = RevealedWords(visit.line.text(locale: locale))
        let wait = TankFeature.diverArrival + .milliseconds(32) + .seconds(words.revealDuration)
        try? await Task.sleep(for: wait)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) { buttonsShownFor = reveal }
    }

    /// The visit saying the tap tip, which starts the ghost finger's wait; nil otherwise. The tip
    /// is said once ever, so the finger taps once ever.
    private var tapHintCue: Int? {
        guard let visit, visit.line == .tapTip else { return nil }
        return visit.id
    }

    /// Waits for the tap tip's line to come in whole (after the diver's arrival, as the line's
    /// reveal starts over for it), and a beat to read it, then plays the ghost finger's tap. At
    /// once and a beat where the line is drawn whole (Reduce Motion); never where nothing moves
    /// (the snapshot suites). The tip's hold outlasts it (`TankDiverTapHintTests`).
    private func cueTapHint(animates: Bool) async {
        guard animates, let visit, visit.line == .tapTip else { return }
        let lineIn: Duration = reduceMotion
            ? .zero
            : TankDiverTapHint.lineIn(RevealedWords(visit.line.text(locale: locale)))
        try? await Task.sleep(for: lineIn + .seconds(TankDiverTapHint.lead))
        guard !Task.isCancelled else { return }
        tapHints += 1
    }

    /// The widget offer's answers, stacked full width in the line's column: the forward one first.
    private var widgetGuideButtons: some View {
        VStack(spacing: 8) {
            Button(action: onShowWidgetGuide) {
                Text("Tank.Diver.WidgetGuide.Show", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverWidgetGuideShow)

            Button(action: onDeclineWidgetGuide) {
                Text("Tank.Diver.WidgetGuide.NotNow", bundle: .module)
            }
            .glassButtonStyle()
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverWidgetGuideNotNow)
        }
        // The line's column stops growing at the first accessibility size; so do its buttons.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The voice offer's answers, drawn like the widget offer's: the forward one first.
    private var voiceButtons: some View {
        VStack(spacing: 8) {
            Button(action: onTurnOnVoice) {
                Text("Tank.Diver.Voice.TurnOn", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverVoiceTurnOn)

            Button(action: onDeclineVoice) {
                Text("Tank.Diver.Voice.NotNow", bundle: .module)
            }
            .glassButtonStyle()
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverVoiceNotNow)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The sound offer's answers, drawn like the widget offer's: the forward one first.
    private var soundButtons: some View {
        VStack(spacing: 8) {
            Button(action: onTurnOnSound) {
                Text("Tank.Diver.Sound.TurnOn", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverSoundTurnOn)

            Button(action: onDeclineSound) {
                Text("Tank.Diver.Sound.NotNow", bundle: .module)
            }
            .glassButtonStyle()
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverSoundNotNow)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var weatherButtons: some View {
        VStack(spacing: 8) {
            Button(action: onTurnOnWeather) {
                Text("Tank.Diver.Weather.TurnOn", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverWeatherTurnOn)

            Button(action: onDeclineWeather) {
                Text("Tank.Diver.Weather.NotNow", bundle: .module)
            }
            .glassButtonStyle()
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverWeatherNotNow)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var reviewButtons: some View {
        Button(action: onRate) {
            Text("Tank.Diver.Review.Rate", bundle: .module)
        }
        .glassButtonStyle(tint: .accentColor)
        .contentShape(Capsule())
        .accessibilityIdentifier(AccessibilityID.Tank.diverReviewRate)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var shareButtons: some View {
        VStack(spacing: 8) {
            Button(action: onShare) {
                Text("Tank.Diver.Share.Share", bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverShare)

            Button(action: onDeclineShare) {
                Text("Tank.Diver.Share.NotNow", bundle: .module)
            }
            .glassButtonStyle()
            .contentShape(Capsule())
            .accessibilityIdentifier(AccessibilityID.Tank.diverShareNotNow)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The line as VoiceOver reads it, resolved in the screen's locale; empty while the diver
    /// rests.
    private var lineString: String {
        guard let visit else { return "" }
        return String(visit.line.text(locale: locale).characters)
    }
}

/// The steps panel stepping aside for the diving buddy's buttons: faded out in its place, so
/// nothing around it moves, out of VoiceOver and taking no touch. Applied under the buddy's
/// overlay, which stays.
struct StepsPanelYield: ViewModifier {

    let hidden: Bool

    func body(content: Content) -> some View {
        content
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            // Disabled as well: glass buttons stay in the accessibility tree through
            // `accessibilityHidden`, so without it VoiceOver could press a faded "Start a new
            // tank" mid-talk, and UI automation finds it tappable while every touch falls through.
            .disabled(hidden)
            .animation(.easeInOut(duration: 0.25), value: hidden)
    }
}

#if DEBUG
/// Where Pixfin's line sits, for 02_Grow's capture: an invisible element over the line's frame
/// while that capture runs (`UITestLaunchArgument.screenshotDiverHello`), and nothing at any other
/// time. The line is hidden from VoiceOver (the diver's button reads it), so it has no element of
/// its own for the capture to record; the studio lays Pixfin's speech bubble over this frame.
private struct DiverLineCaptureMarker: View {

    /// Read once: the flag is a launch argument, so it cannot change while the app runs.
    private static let isCapturing = UITestLaunchArgument.screenshotDiverHello.isEnabled

    var body: some View {
        if Self.isCapturing {
            Color.clear
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: AccessibilityID.Tank.diverLine))
                .accessibilityIdentifier(AccessibilityID.Tank.diverLine)
        }
    }
}
#endif
