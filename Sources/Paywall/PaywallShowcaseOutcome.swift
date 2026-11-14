import AudioServices
import CreatureSimulation
import Models
import Progression
import SharedUI
import SwiftUI
import TankBackground

/// The showcase's last picture, where the video ends on the reader rather than the creature, and
/// says it without a word: their plan as a line rising from today's goal to 8,000 steps a day on
/// the day walking it gets there (`WalkPlanProjection`), drawn in from today while their creature
/// rides its tip. At every stage point along the way the creature grows into its next stage with
/// the tank's own stage-up - rings, bubbles, its sound and its heavy tap - and it lands at the end
/// as the adult, in the completion's aura, with the success. Under the line the number climbs
/// from today's goal to the plan's and the date counts forward, and a row of the tank's day rings
/// fills as the days pass: ordinary days, no streak, nothing red. A reader already past 8,000 a
/// day gets the line held level at their own number for four weeks: the plan is to keep it.
///
/// **The reader's numbers are the plan's arithmetic; the stages are the journey's marks.** They
/// sit evenly along the line - the creature growing as the reader's walking does - rather than on
/// the days a first tank would grow, which come long before the plan's end.
///
/// **Under Reduce Motion** nothing travels: the line is drawn, the numbers are final, the adult
/// stands at the end, and the stage-up sounds once. VoiceOver reads the closing sentence instead
/// (the page's).
struct PaywallShowcaseOutcome: View {

    /// The plan's goal today, where the line starts.
    let goal: Int
    /// The creature that rides the line.
    let species: Species?
    let now: Date
    let reduceMotion: Bool
    /// Whether the picture is in sight: the ride starts when it comes into sight.
    let revealed: Bool
    /// Told on every stage the rider grows into, so the page plays the stage-up's sound. The
    /// haptics are this view's own.
    var onStageUp: @MainActor () -> Void = {}

    /// A beat before the line starts, so the card is seen before it moves.
    nonisolated static let lead = 0.3
    /// The ride, from today to the plan's end: brisk, as the rest of the video now is
    /// (2026-11-14; 4.2 s before).
    nonisolated static let rideDuration = 3.6
    /// How long the scene holds: the ride, the landing's aura, and a moment on the result.
    nonisolated static let playTime = lead + rideDuration + 1.4

    @Environment(\.calendar) private var calendar
    @Environment(\.paywallPageScale) private var scale
    /// When the ride started, or `nil` before the picture is in sight.
    @State private var startedAt: Date?
    /// The rider's stage, as an index into its ladder: what it has grown into so far.
    @State private var stageIndex = 0
    /// Whether the rider has landed, grown, at the end.
    @State private var landed = false
    /// The finished tank's celebration music (`tank-complete`, the loop the completed tank
    /// plays), played once as the rider lands and stopped the moment the card goes. The view's
    /// own player rather than the app's ambient service: that one orders its commands by the
    /// tank's own count, which a second caller would put out of step.
    @State private var celebration = SustainedSoundEffectPlayer(AmbientAudioID.tankComplete)

    private var points: [WalkPlanProjection.Point] { WalkPlanProjection.curve(startingAt: goal) }
    private var end: WalkPlanProjection.Point { points.last ?? .init(day: 0, steps: goal) }
    private var stages: [GrowthStage] { species?.growthStages ?? [] }

    private var creatureSide: CGFloat { 64 * scale }
    /// The rider's square, with room round the creature for its stage-up rings.
    private var riderSide: CGFloat { creatureSide * 2.2 }
    private static let dayRings = 10

    var body: some View {
        TimelineView(.animation(paused: startedAt == nil || landed)) { timeline in
            let progress = progress(at: timeline.date)
            VStack(spacing: 14 * scale) {
                chart(progress: progress)
                    .frame(height: 150 * scale + creatureSide)
                labels(progress: progress)
                rings(progress: progress)
            }
        }
        .padding(20 * scale)
        .glassSurface(in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous), clear: true)
        .frame(maxWidth: 420 * scale)
        .padding(.horizontal, 24 * scale)
        .sensoryFeedback(.impact(weight: .heavy), trigger: stageIndex) { old, new in new > old }
        .sensoryFeedback(.success, trigger: landed) { _, landed in landed }
        .task(id: revealed) { await ride() }
        .onChange(of: landed) { _, landed in
            if landed { celebration.start() } else { celebration.stop() }
        }
        .onDisappear { celebration.stop() }
    }

    // MARK: The ride

    /// How far along the ride is, 0 to 1: nothing before the picture is in sight, everything
    /// under Reduce Motion or once landed.
    private func progress(at date: Date) -> Double {
        if reduceMotion || landed { return revealed ? 1 : 0 }
        guard let startedAt else { return 0 }
        let elapsed = date.timeIntervalSince(startedAt) - Self.lead
        return min(1, max(0, elapsed / Self.rideDuration))
    }

    /// Starts the ride as the picture comes into sight and grows the rider at each stage point,
    /// evenly along the line, the last at the end, where it lands. Resets when it goes.
    private func ride() async {
        guard revealed else {
            startedAt = nil
            stageIndex = 0
            landed = false
            return
        }
        let last = max(0, stages.count - 1)
        if reduceMotion {
            stageIndex = last
            landed = true
            onStageUp()
            return
        }
        stageIndex = 0
        landed = false
        let started = Date.now
        startedAt = started
        for next in stride(from: 1, through: last, by: 1) {
            let at = Self.lead + Self.rideDuration * Double(next) / Double(last)
            let wait = at - Date.now.timeIntervalSince(started)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            stageIndex = next
            onStageUp()
        }
        withAnimation(.easeOut(duration: 0.4)) { landed = true }
    }

    // MARK: The chart

    /// The line under room for the rider, which stands on its tip; and, once landed, the
    /// completion's aura round the grown creature at the end.
    private func chart(progress: Double) -> some View {
        GeometryReader { proxy in
            let lineRect = CGRect(
                x: creatureSide / 2,
                y: creatureSide,
                width: max(0, proxy.size.width - creatureSide),
                height: max(0, proxy.size.height - creatureSide)
            )
            let plotted = PlanLine.plot(points: points, start: goal, in: lineRect)
            let tip = PlanLine.point(along: plotted, at: progress)
            ZStack(alignment: .topLeading) {
                PlanLine(points: points, start: goal, drawn: progress, closed: true)
                    .fill(LinearGradient(
                        colors: [Color.accentColor.opacity(0.28), Color.accentColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .frame(width: lineRect.width, height: lineRect.height)
                    .offset(x: lineRect.minX, y: lineRect.minY)
                PlanLine(points: points, start: goal, drawn: progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round, lineJoin: .round))
                    .frame(width: lineRect.width, height: lineRect.height)
                    .offset(x: lineRect.minX, y: lineRect.minY)
                if landed, !reduceMotion, let species {
                    TankAuraView(palette: species.theme.galleryGradientColors, reduceMotion: false, fillsScreen: false)
                        .frame(width: riderSide * 1.3, height: riderSide * 1.3)
                        .position(x: tip.x, y: tip.y - creatureSide / 2)
                        .transition(.opacity)
                }
                rider
                    .frame(width: riderSide, height: riderSide)
                    .position(x: tip.x, y: tip.y - creatureSide / 2)
            }
        }
    }

    /// The creature on the line's tip, at the stage it has grown into. One scene throughout, so
    /// each new stage plays the tank's stage-up on the same creature rather than swapping it.
    @ViewBuilder
    private var rider: some View {
        if let species, stages.indices.contains(stageIndex) {
            let inset = (riderSide - creatureSide) / 2 / riderSide
            CreatureShowcaseView(
                creatures: [
                    CreatureShowcaseView.Creature(
                        species: species,
                        stage: stages[stageIndex],
                        frame: CGRect(x: inset, y: inset, width: 1 - 2 * inset, height: 1 - 2 * inset)
                    ),
                ],
                reduceMotion: reduceMotion
            )
        }
    }

    // MARK: The numbers

    /// Today's goal on the left, and on the right the goal where the tip has got to, with its
    /// day: counting up to the plan's end as the rider goes.
    private func labels(progress: Double) -> some View {
        let day = Int((Double(end.day) * progress).rounded())
        let climbing = Int(WalkPlanProjection.goal(onDay: day, startingAt: goal) / 100) * 100
        let steps = progress >= 1 ? end.steps : max(goal, climbing)
        let date = calendar.date(byAdding: .day, value: day, to: now) ?? now
        return HStack(alignment: .firstTextBaseline) {
            endLabel(title: Text("Today", bundle: .module), steps: goal, highlighted: false)
            Spacer(minLength: 12 * scale)
            endLabel(
                title: day == 0 ? Text("Today", bundle: .module) : Text(date, format: .dateTime.month(.abbreviated).day()),
                steps: steps,
                highlighted: true
            )
        }
    }

    private func endLabel(title: Text, steps: Int, highlighted: Bool) -> some View {
        VStack(alignment: highlighted ? .trailing : .leading, spacing: 2 * scale) {
            title
                .paywallFont(.subheadline, weight: .semibold)
                .sceneOverlayForegroundStyle(secondary: true)
            // Where the plan goes in the accent, as the page marks the reader's numbers.
            if highlighted {
                number(steps).foregroundStyle(Color.accentColor)
            } else {
                number(steps).sceneOverlayForegroundStyle()
            }
        }
    }

    private func number(_ steps: Int) -> some View {
        Text(steps, format: .number)
            .paywallFont(.title2, weight: .bold)
            .monospacedDigit()
    }

    /// The tank's day rings, filling one by one as the days pass under the rider.
    private func rings(progress: Double) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<Self.dayRings, id: \.self) { index in
                let met = progress >= Double(index + 1) / Double(Self.dayRings)
                DailyWalkRing(fraction: met ? 1 : 0, isMet: met, ground: .overWater(isBright: false), diameter: 18 * scale)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// The plan's line in a rectangle: day across, steps up, from the plan's start at the bottom left
/// to its end at the top right (level across the middle for a plan already at its target), cut
/// at `drawn` of its length, and closed down to the foot for its fill.
private struct PlanLine: Shape {
    let points: [WalkPlanProjection.Point]
    let start: Int
    var drawn: Double
    var closed = false

    var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    /// The line's points in `rect`.
    static func plot(points: [WalkPlanProjection.Point], start: Int, in rect: CGRect) -> [CGPoint] {
        guard let last = points.last, last.day > 0 else { return [] }
        let span = Double(max(1, last.steps - start))
        let level = last.steps <= start
        return points.map { point in
            CGPoint(
                x: rect.minX + rect.width * CGFloat(point.day) / CGFloat(last.day),
                y: level ? rect.midY : rect.maxY - rect.height * CGFloat(Double(point.steps - start) / span)
            )
        }
    }

    /// The point `fraction` of the way along `plotted`, by length: where the rider stands. The
    /// line is trimmed by length too, so the rider stays on its tip.
    static func point(along plotted: [CGPoint], at fraction: Double) -> CGPoint {
        guard let first = plotted.first else { return .zero }
        let segments = zip(plotted, plotted.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let total = segments.reduce(0, +)
        guard total > 0 else { return first }
        var remaining = CGFloat(min(1, max(0, fraction))) * total
        for (index, length) in segments.enumerated() {
            if remaining <= length {
                let from = plotted[index]
                let to = plotted[index + 1]
                let share = length > 0 ? remaining / length : 0
                return CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
            }
            remaining -= length
        }
        return plotted.last ?? first
    }

    func path(in rect: CGRect) -> Path {
        // In the shape's own frame, which is the line's rectangle.
        let plotted = Self.plot(points: points, start: start, in: CGRect(origin: .zero, size: rect.size))
        guard !plotted.isEmpty else { return Path() }
        var line = Path()
        line.addLines(plotted)
        let cut = line.trimmedPath(from: 0, to: min(1, max(0, drawn)))
        guard closed else { return cut }
        guard let tip = cut.currentPoint, let first = plotted.first else { return Path() }
        var area = cut
        area.addLine(to: CGPoint(x: tip.x, y: rect.height))
        area.addLine(to: CGPoint(x: first.x, y: rect.height))
        area.closeSubpath()
        return area
    }
}
