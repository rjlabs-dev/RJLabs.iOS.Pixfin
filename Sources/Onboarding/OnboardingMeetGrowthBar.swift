import Models
import Progression
import SharedUI
import SwiftUI

/// The meet page's bar: the tank's own steps bar for the reader's first tank of their companion,
/// with a thumb to drag, and the line under it. Dragging it grows the companion above it through
/// its stages, the way walking will (`OnboardingFeature.MeetGrowth`).
///
/// **The tank's bar, not a slider drawn to look like one**: `AnimatedStepsBarView`, as the tank
/// draws it, over a first tank's budget (`ProgressionBudgets.stepsBudget(forTankOrdinal: 1)`)
/// with one segment per stage transition, the tank's `growthSegmentsPerBar`. It opens empty, and
/// its count reads the steps at the fill ("20,000 / 40,000") as the fill follows the finger.
/// Once on arrival, it demonstrates the first stage and returns to empty. That preview is
/// view-local and never reports a user drag, segment crossing or grown-up creature.
///
/// **The finger's position is the bar's own.** The fill is state here, and the reducer hears
/// only when a drag begins and when the fill crosses a line - at most once a line, never once
/// a frame. The creature above waits a stage-up at every line it is carried across; the fill
/// never waits. A touch anywhere on the bar puts the fill under the finger.
///
/// **The thumb is the companion's face**, as the reference app's is its mascot's: its hero art
/// in a 36 pt disc on the tour's clear glass, at the fill's leading edge. Until the first drag
/// it nudges forward and back every few seconds; under Reduce Motion it stays still, and the
/// line under the bar does the inviting.
///
/// **The line under it** invites a drag until the first one, then names the stage the creature
/// is drawn at, in the growth-stage names the tank's day line uses. Every line it can show is
/// laid out in the same place at once, all but one hidden, so the bar is as tall as the tallest
/// of them from the start and the page never moves under the finger.
///
/// **One adjustable element to VoiceOver**, the thumb and the line part of it: labelled with
/// whose growth it is, valued with the stage the fill has reached and the steps at it, and moved
/// a stage at a time by a swipe up or down, which plays the stage-up as a drag across that line
/// would.
struct OnboardingMeetGrowthBar: View {

    let species: Species
    /// The companion's name, or `nil` for the no-name copy.
    let name: String?
    /// The reducer's side: the stage the fill has reached, the stage the creature is drawn at,
    /// and whether the reader has dragged yet.
    let growth: OnboardingFeature.MeetGrowth
    let reduceMotion: Bool
    let onDragBegan: () -> Void
    let onSegmentReached: (Int) -> Void
    let onAdjusted: (OnboardingFeature.MeetGrowth.Adjustment) -> Void
    let onDemonstrationStageChanged: (Int?) -> Void

    /// The steps at the fill, where the finger or VoiceOver's last swipe put it. Seeded from the
    /// reducer's target, which is the empty bar on arrival, so a bar built again mid-visit opens
    /// where the creature is headed.
    @State private var fillSteps: Double
    /// From a drag's first touch until it ends, so each drag says it began once.
    @State private var isDragging = false
    @State private var hasDemonstrated = false
    @State private var isDemonstrating = false
    /// Set synchronously on touch-down, before the reducer's updated growth comes back.
    @State private var hasInteracted = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    /// The same flag the headline's colour follows, so the bar's empty track goes dark over
    /// water that is bright in Light mode, as the headline does.
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var backdropIsBright

    /// Spelled out for the seeded fill, and because the private state above would otherwise make
    /// the memberwise initializer private, out of reach of the page.
    init(
        species: Species,
        name: String?,
        growth: OnboardingFeature.MeetGrowth,
        reduceMotion: Bool,
        onDragBegan: @escaping () -> Void,
        onSegmentReached: @escaping (Int) -> Void,
        onAdjusted: @escaping (OnboardingFeature.MeetGrowth.Adjustment) -> Void,
        onDemonstrationStageChanged: @escaping (Int?) -> Void
    ) {
        self.species = species
        self.name = name
        self.growth = growth
        self.reduceMotion = reduceMotion
        self.onDragBegan = onDragBegan
        self.onSegmentReached = onSegmentReached
        self.onAdjusted = onAdjusted
        self.onDemonstrationStageChanged = onDemonstrationStageChanged
        _fillSteps = State(initialValue: Ladder(species: species).steps(atLine: growth.targetStage))
    }

    enum Metrics {
        /// The thumb's diameter. The companion's art keeps 5 pt in from its rim
        /// (`OnboardingCompanionDisc.artInset(for:)`).
        static let thumbDiameter: CGFloat = 36
        /// The space between the bar's label row and its track. The thumb reaches 11 pt above
        /// and below the 14 pt track, so 14 pt keeps it 3 pt clear of the count over the track's
        /// end, where the thumb sits at a full bar.
        static let trackSpacing: CGFloat = 14
        /// Between the track and the line under it, for the same 3 pt below the thumb.
        static let captionSpacing: CGFloat = 14
    }

    /// The thumb's invitation before the first drag: a long rest, then a nudge forward and back.
    struct Nudge {
        var offset: CGFloat = 0

        /// How long the thumb rests between two nudges, the first included, so the page has
        /// landed and been read before anything moves.
        static let restSeconds: Double = 2.4
        /// How far forward it goes, and how long it takes to go and come back.
        static let distance: CGFloat = 8
        static let outSeconds: Double = 0.35
        static let backSeconds: Double = 0.45
    }

    /// How the fill travels to a line after VoiceOver's swipe: quick, so the count and the fill
    /// arrive together without the stage-up having to wait for them.
    private static let followAnimation: Animation = .easeInOut(duration: 0.3)

    private var ladder: Ladder { Ladder(species: species) }

    private enum Demonstration {
        static let delay: Duration = .seconds(1)
        static let forwardSeconds: Double = 0.65
        static let backSeconds: Double = 0.45
    }

    private var demonstrates: Bool {
        scenePhase == .active && !reduceMotion && !voiceOverEnabled
            && !hasInteracted && !growth.hasDragged && species.stageCount > 1
    }

    var body: some View {
        VStack(spacing: Metrics.captionSpacing) {
            AnimatedStepsBarView(
                steps: fillSteps,
                stepBudget: ladder.budget,
                segmentsPerBar: ladder.segments,
                backdropIsBright: backdropIsBright,
                trackSpacing: Metrics.trackSpacing
            )
            caption
        }
        // The thumb, on the track wherever the bar laid it out, and over the whole bar the one
        // surface that takes the drag: a touch on the count or the line moves the fill too.
        .overlayPreferenceValue(StepsBarTrackAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let anchor {
                    let track = proxy[anchor]
                    nudgingThumb
                        .position(x: ladder.thumbCentre(atSteps: fillSteps, on: track), y: track.midY)
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(drag(on: track))
                }
            }
        }
        .onChange(of: growth.targetStage) { _, target in
            follow(target)
        }
        .task(id: demonstrates) {
            guard demonstrates, !hasDemonstrated else { return }
            await demonstrateGrowth()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            takeControl()
            switch direction {
            case .increment: onAdjusted(.increment)
            case .decrement: onAdjusted(.decrement)
            @unknown default: break
            }
        }
        .accessibilityIdentifier(AccessibilityID.Onboarding.meetGrowthBar)
    }

    // MARK: The demonstration

    /// A single first-stage preview, cancelled with its view or as soon as interaction,
    /// accessibility settings or foreground state change. The reader's callbacks are never
    /// used here, so automatic movement cannot inflate interaction analytics.
    private func demonstrateGrowth() async {
        hasDemonstrated = true
        defer {
            // A cancellation after touch-down must not overwrite the reader's new position.
            if !hasInteracted { resetDemonstration() }
        }
        do {
            try await Task.sleep(for: Demonstration.delay)
            try Task.checkCancellation()
            guard demonstrates else { return }
            isDemonstrating = true
            withAnimation(.easeInOut(duration: Demonstration.forwardSeconds)) {
                fillSteps = ladder.steps(atLine: 1)
            }
            try await Task.sleep(for: .seconds(Demonstration.forwardSeconds))
            try Task.checkCancellation()
            guard demonstrates else { return }
            onDemonstrationStageChanged(1)
            // Let the creature's existing stage-up finish before returning to its first form.
            try await Task.sleep(for: OnboardingFeature.MeetGrowth.stageUpHold)
            try Task.checkCancellation()
            guard demonstrates else { return }
            onDemonstrationStageChanged(nil)
            withAnimation(.easeInOut(duration: Demonstration.backSeconds)) {
                fillSteps = 0
            }
            try await Task.sleep(for: .seconds(Demonstration.backSeconds))
        } catch {
            // Leaving the screen, backgrounding or touching the bar cancels the preview.
        }
    }

    private func resetDemonstration() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isDemonstrating = false
            fillSteps = ladder.steps(atLine: growth.targetStage)
            onDemonstrationStageChanged(nil)
        }
    }

    /// Restore the reducer's position before comparing a real drag's segment, so a touch at
    /// the preview's first line still reports that crossing and grows the real interaction.
    private func takeControl() {
        guard !hasInteracted else { return }
        hasInteracted = true
        resetDemonstration()
    }

    // MARK: The drag

    /// The fill under the finger, from the first touch, telling the reducer when a drag begins
    /// and when the fill crosses a line.
    private func drag(on track: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    takeControl()
                    onDragBegan()
                }
                moveFill(to: ladder.steps(atThumbCentre: value.location.x, on: track))
            }
            .onEnded { _ in
                isDragging = false
            }
    }

    /// Puts the fill at `steps`, and tells the reducer the segment it has reached when that
    /// changed.
    private func moveFill(to steps: Double) {
        let before = ladder.segment(atSteps: fillSteps)
        fillSteps = steps
        let after = ladder.segment(atSteps: steps)
        if after != before {
            onSegmentReached(after)
        }
    }

    /// Takes the fill to the line of the stage the reducer is aiming at, when the fill is not at
    /// that stage already: after VoiceOver's swipe, which moves the reducer's target rather than
    /// the fill. A drag never needs it - the target it moves is the stage under the finger.
    private func follow(_ target: Int) {
        guard ladder.segment(atSteps: fillSteps) != target else { return }
        let steps = ladder.steps(atLine: target)
        if reduceMotion {
            fillSteps = steps
        } else {
            withAnimation(Self.followAnimation) { fillSteps = steps }
        }
    }

    // MARK: The thumb

    /// The companion's hero in a disc of the tour's clear glass (`OnboardingCompanionDisc`), the
    /// disc the top band keeps on the question pages after this one. It takes no touch of its
    /// own; the bar under it takes the drag.
    private var thumb: some View {
        OnboardingCompanionDisc(species: species, diameter: Metrics.thumbDiameter)
    }

    /// The thumb, nudging until the first drag and then still for good. Still throughout under
    /// Reduce Motion, where the line under the bar is the invitation. Keyframes, as the rating
    /// page's star glints, so the rest is a real stretch of the timeline.
    @ViewBuilder
    private var nudgingThumb: some View {
        if reduceMotion || voiceOverEnabled || isDemonstrating || hasInteracted || growth.hasDragged {
            thumb
        } else {
            thumb.keyframeAnimator(initialValue: Nudge(), repeating: true) { content, nudge in
                content.offset(x: nudge.offset)
            } keyframes: { _ in
                KeyframeTrack(\.offset) {
                    LinearKeyframe(0, duration: Nudge.restSeconds)
                    CubicKeyframe(Nudge.distance, duration: Nudge.outSeconds)
                    CubicKeyframe(0, duration: Nudge.backSeconds)
                }
            }
        }
    }

    // MARK: The line

    /// The invitation until the first drag, then the name of the stage the creature is drawn at.
    /// Every line is laid out in the same place, all but one hidden, so the bar is as tall as the
    /// tallest of them throughout. Part of the bar's element, whose value says the same.
    ///
    /// **The invitation shimmers** until the first drag: a band of the headline's brighter ink
    /// sweeps across the line every few seconds, which reads as "try me" where a still line under
    /// a bar reads as a caption. Not under Reduce Motion, where it is only the line.
    private var caption: some View {
        ZStack {
            invitation
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .overlay {
                    if !reduceMotion && !voiceOverEnabled && !isDemonstrating && !hasInteracted && !growth.hasDragged {
                        invitation
                            .font(.body)
                            .sceneOverlayForegroundStyle()
                            .mask { ShimmerBand() }
                    }
                }
                .opacity(growth.hasDragged ? 0 : 1)
            ForEach(Array(species.growthStages.enumerated()), id: \.offset) { index, stage in
                Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)
                    .font(.body.weight(.semibold))
                    .sceneOverlayForegroundStyle()
                    .opacity(growth.hasDragged && index == growth.drawnStage ? 1 : 0)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: growth.drawnStage)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: growth.hasDragged)
    }

    /// The localized invitation followed by a right arrow, kept with its last word. The name
    /// is the reader's own text, so it goes in as an argument, never as part of a key.
    private var invitation: Text {
        let prompt: Text
        if let name {
            prompt = Text("Onboarding.Meet.Drag \(name)", bundle: .module)
        } else {
            prompt = Text("Onboarding.Meet.Drag.NoName", bundle: .module)
        }
        return Text("\(prompt)\u{00a0}→", bundle: .module)
    }

    // MARK: VoiceOver

    /// "Pip's growth", or "Your companion's growth".
    private var label: Text {
        guard let name else { return Text("Onboarding.Meet.Growth.Label.NoName", bundle: .module) }
        return Text("Onboarding.Meet.Growth.Label \(name)", bundle: .module)
    }

    /// "Juvenile, 20,000 of 40,000 steps": the stage the fill has reached and the steps at it,
    /// which are the bar's position. The creature may still be growing toward that stage; the
    /// bar says where it is headed.
    private var value: Text {
        let stage = species.growthStage(at: ladder.segment(atSteps: fillSteps))
        let stageName = Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)
        let steps = Int(fillSteps.rounded())
        return Text(
            "Onboarding.Meet.Growth.Value \(stageName) \(steps, format: .number) \(ladder.budget, format: .number)",
            bundle: .module
        )
    }
}

extension OnboardingMeetGrowthBar {

    /// The invitation's shimmer: a soft band sweeping from past the line's leading edge to past
    /// its trailing one, then a rest, forever. Used as a mask over the line in brighter ink, so
    /// only the letters under the band light up. The band starts and ends off the line, so the
    /// jump back to the start at each repeat never shows.
    struct ShimmerBand: View {

        struct Sweep {
            var progress: CGFloat = 0
        }

        /// How long the band takes to cross, and how long the line rests between two sweeps.
        static let sweepSeconds: Double = 1.4
        static let restSeconds: Double = 1.2
        /// The band's width against the line's, and the least it is on a short line.
        static let widthFraction: CGFloat = 0.35
        static let minimumWidth: CGFloat = 60

        var body: some View {
            GeometryReader { proxy in
                let width = proxy.size.width
                let band = max(Self.minimumWidth, width * Self.widthFraction)
                LinearGradient(colors: [.clear, .black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: band, height: proxy.size.height)
                    .keyframeAnimator(initialValue: Sweep(), repeating: true) { content, sweep in
                        content.offset(x: -band + sweep.progress * (width + band))
                    } keyframes: { _ in
                        KeyframeTrack(\.progress) {
                            CubicKeyframe(1, duration: Self.sweepSeconds)
                            LinearKeyframe(1, duration: Self.restSeconds)
                        }
                    }
            }
        }
    }

    /// The bar's arithmetic, for one companion: a first tank's budget over one segment per stage
    /// transition, the tank's own bar for it, and where on the track the thumb sits.
    struct Ladder: Equatable {

        /// A first tank's budget, which is what the tank will ask of the person dragging this.
        let budget: Int
        /// One per stage transition, as the tank's bar has for this creature. The last line is
        /// its last stage.
        let segments: Int

        init(species: Species) {
            budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
            segments = max(1, species.stageCount - 1)
        }

        /// The segment the fill has reached at `steps`: the stage the tank draws the creature at
        /// there. Read off the count the bar prints, so the two cannot disagree at a line.
        func segment(atSteps steps: Double) -> Int {
            ProgressionBudgets.stepsSegment(
                stepDelta: Int(steps.rounded()),
                tankOrdinal: 1,
                segmentsPerBar: segments
            )
        }

        /// The fewest steps that reach line `index`, rounded up so the fill is never a step short
        /// of it: nothing at line 0, the whole budget at the last.
        func steps(atLine index: Int) -> Double {
            let line = min(max(0, index), segments)
            return Double((budget * line + segments - 1) / segments)
        }

        /// The steps under a thumb whose centre is at `x`, on a track whose frame is `track`.
        ///
        /// **The thumb's centre travels between points half its width in from each end**, so it
        /// never hangs past the track - over the bar's icon at one end, past its count at the
        /// other - **and is over each line the moment the fill crosses it**, so the stage-up and
        /// its haptic land as the creature on the thumb passes the line rather than a few points
        /// either side of it. Between two of those points the mapping is linear, which keeps the
        /// fill's leading edge under the thumb all the way.
        func steps(atThumbCentre x: CGFloat, on track: CGRect) -> Double {
            let knots = thumbKnots(on: track)
            guard let first = knots.first, let last = knots.last, last > first else { return 0 }
            if x <= first { return 0 }
            if x >= last { return Double(budget) }
            for index in 1..<knots.count where x <= knots[index] {
                let start = knots[index - 1]
                let t = Double((x - start) / (knots[index] - start))
                return (Double(index - 1) + t) / Double(knots.count - 1) * Double(budget)
            }
            return Double(budget)
        }

        /// Where the thumb's centre sits on `track` with the fill at `steps`: the inverse of
        /// `steps(atThumbCentre:on:)`.
        func thumbCentre(atSteps steps: Double, on track: CGRect) -> CGFloat {
            let knots = thumbKnots(on: track)
            guard knots.count > 1, budget > 0 else { return knots.first ?? track.minX }
            let position = min(1, max(0, steps / Double(budget))) * Double(knots.count - 1)
            let index = min(knots.count - 2, Int(position))
            let t = CGFloat(position - Double(index))
            return knots[index] + t * (knots[index + 1] - knots[index])
        }

        /// The thumb centre's place at each line of the bar, the empty and the full ends included:
        /// half the thumb in from each end, and over the gap the bar draws at each line between.
        /// A track too short for that - a line within half a thumb of an end - falls back to
        /// even spacing between the two ends, so the thumb never runs backwards.
        func thumbKnots(on track: CGRect) -> [CGFloat] {
            let radius = OnboardingMeetGrowthBar.Metrics.thumbDiameter / 2
            let empty = track.minX + radius
            let full = max(empty, track.maxX - radius)
            let lines = SegmentedBarGeometry.lineOffsets(segments: segments, width: track.width)
                .map { track.minX + $0 }
            let knots = [empty] + lines + [full]
            let increasing = zip(knots, knots.dropFirst()).allSatisfy { $0 < $1 }
            if increasing { return knots }
            return (0...segments).map { empty + (full - empty) * CGFloat($0) / CGFloat(segments) }
        }
    }
}
