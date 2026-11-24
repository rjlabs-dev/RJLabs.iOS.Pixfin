import SwiftUI

/// Labelled steps bar - icon, delta, segmented bar. The tank's one bar, and
/// the creature's growth bar: every segment walked is a stage advance, and
/// the bar fills as the creature reaches its terminal stage.
///
/// `segmentsPerBar` comes from the active tank's `growthSegmentsPerBar`
/// (= the species's growth-stage count minus one), so a 5-stage goldfish
/// walks a 4-segment bar and a 7-stage moray a 6-segment one.
///
/// **Here rather than in Tank, because onboarding's meet page draws it too**,
/// filling under the reader's own companion as they drag it. That page is the first
/// place anyone grows a creature, so it shows the bar the tank actually draws rather
/// than a drawing of one - the rule the widget tile and the watch on the placement page
/// follow. The tank sets its accessibility identifier at its own call site for the same
/// reason: onboarding's copy is not the tank's.
///
/// **Onboarding's meet page drags it**, with a thumb on its track, so the bar says
/// where its track is (`StepsBarTrackAnchorKey`) and can leave more room above it
/// (`trackSpacing`). The tank uses neither.
public struct StepsBarView: View {

    let stepDelta: Int
    let stepBudget: Int
    let actualSteps: Int?
    let segmentsPerBar: Int
    let backdropIsBright: Bool
    let trackSpacing: CGFloat

    /// - Parameters:
    ///   - stepDelta: The steps the bar fills to, at most the budget: the fill's count.
    ///   - actualSteps: Every step actually walked, which can run past the budget (a long
    ///     walk on the last day, a return after weeks away). Printed instead of `stepDelta`
    ///     once the bar is full, so the label says what was walked ("200,000 / 40,000")
    ///     rather than stopping at the budget. `nil` prints `stepDelta` throughout.
    ///   - trackSpacing: The space between the label row and the segmented
    ///     track. The tank's 4 pt unless a caller draws something taller than the
    ///     track on it, which needs the room to clear the label row.
    public init(
        stepDelta: Int,
        stepBudget: Int,
        actualSteps: Int? = nil,
        segmentsPerBar: Int,
        backdropIsBright: Bool,
        trackSpacing: CGFloat = 4
    ) {
        self.stepDelta = stepDelta
        self.stepBudget = stepBudget
        self.actualSteps = actualSteps
        self.segmentsPerBar = segmentsPerBar
        self.backdropIsBright = backdropIsBright
        self.trackSpacing = trackSpacing
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.title3)
                .foregroundStyle(Color.green)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: trackSpacing) {
                HStack {
                    Text("StepsBar.Label", bundle: .module)
                        .font(.subheadline.weight(.bold))
                        // Adaptive over the tank water (white on glass, .primary
                        // on the opaque fallback), matching the pills.
                        .sceneOverlayForegroundStyle()
                    Spacer()
                    Text(verbatim: "\(shownSteps.formatted()) / \(stepBudget.formatted())")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .sceneOverlayForegroundStyle(secondary: true)
                }
                SegmentedBarView(
                    progress: stepBudget > 0 ? Double(max(0, stepDelta)) / Double(stepBudget) : 0,
                    totalSegments: segmentsPerBar,
                    tint: .green,
                    backdropIsBright: backdropIsBright
                )
                .anchorPreference(key: StepsBarTrackAnchorKey.self, value: .bounds) { $0 }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The count the label prints: the fill's while the bar fills, the steps actually walked
    /// once it is full, since past the budget the fill's count would understate them.
    private var shownSteps: Int {
        Self.shownSteps(stepDelta: stepDelta, stepBudget: stepBudget, actualSteps: actualSteps)
    }

    /// The rule, shared with the widget's bar label so the two surfaces print the same count:
    /// `stepDelta` (the fill's) until the bar is full, then `actualSteps` when given.
    public static func shownSteps(stepDelta: Int, stepBudget: Int, actualSteps: Int?) -> Int {
        guard let actualSteps, stepBudget > 0, stepDelta >= stepBudget else { return stepDelta }
        return max(stepDelta, actualSteps)
    }
}

/// Where a steps bar's segmented track is, for a caller that draws over it:
/// onboarding's meet page puts a thumb on the track and maps a drag along it to
/// steps. Read it with `overlayPreferenceValue` and resolve it in a
/// `GeometryReader`. `nil` until the bar has laid out.
///
/// **The track's own frame rather than the bar's**, because the bar leads with its
/// icon, whose width follows the text size, so the track does not start at a fixed
/// distance from the bar's edge.
public struct StepsBarTrackAnchorKey: PreferenceKey {

    /// Computed rather than stored, so the key needs no `Sendable` storage.
    public static var defaultValue: Anchor<CGRect>? { nil }

    /// A bar has one track, so the first one reported is the one.
    public static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Where a steps bar's segment lines fall across its track, for a caller that draws over it:
/// onboarding's meet page puts its thumb's centre over a line at the moment the fill crosses
/// it, so the stage-up's haptic lands as the creature on the thumb passes the line.
public enum SegmentedBarGeometry {

    /// The gap between two segments. It shrinks at higher segment counts so a 10-segment bar
    /// doesn't overflow on a narrow iPhone: 4 pt at 5 segments, ~2 pt at 10 and more.
    public static func spacing(segments: Int) -> CGFloat {
        max(2, 4 - CGFloat(max(1, segments) - 5) * 0.4)
    }

    /// The centre of each gap between segments, from the track's leading edge, for a track
    /// `width` wide: `segments - 1` of them, the first line first.
    public static func lineOffsets(segments: Int, width: CGFloat) -> [CGFloat] {
        let count = max(1, segments)
        let gap = spacing(segments: count)
        let segmentWidth = (width - CGFloat(count - 1) * gap) / CGFloat(count)
        return (1..<count).map { line in
            CGFloat(line) * (segmentWidth + gap) - gap / 2
        }
    }
}

/// Variable-width segmented progress bar, drawn by the steps bar.
///
/// Renders `totalSegments` rounded-rectangle segments side-by-side, each
/// filling proportionally so a 2-segment bar and a 6-segment bar both span
/// the same horizontal width - the user-facing visual is "more segments =
/// denser bar," not "more segments = wider bar." `totalSegments` is per-tank:
/// one segment per growth-stage transition of the tank's species.
///
/// Fills **continuously**, not in whole-segment jumps: the segment the user is
/// currently inside is partially filled by the leftover fraction, so every
/// walk moves the bar. A tank a few hundred steps in shows a sliver of the
/// first segment instead of an untouched bar. Whole-segment crossings remain
/// the milestone events (they advance the creature's stage) - this only makes
/// the travel between them visible.
///
/// No animation of its own - segment fills update with the underlying state,
/// snap-style. Travel is the caller's: surfaces that fill a bar hand it
/// through `AnimatedStepsBarView`, which interpolates the count so the number
/// and the fill arrive together.
struct SegmentedBarView: View {

    /// Progress across the whole bar, `0...1` (renderer clamps). Segment `i` is
    /// full when `progress ≥ (i+1)/totalSegments`; the segment straddling the
    /// value renders the remainder.
    let progress: Double

    /// Total segments to render. Per-tank value: a 5-stage goldfish → 4
    /// segments, a 7-stage moray → 6.
    let totalSegments: Int

    let tint: Color

    /// Whether the scene behind the bar is bright in Light mode. The bar sits at
    /// the tank's (always-dark) bottom, so the empty-segment track is **light**
    /// over a dark backdrop (Dark mode, or a dark scene in Light mode) and
    /// **dark** over a bright scene in Light mode - mirroring the over-water text
    /// rule so the empty segments stay visible either way.
    let backdropIsBright: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var clampedTotal: Int { max(1, totalSegments) }

    /// How much of segment `index` is filled, in `0...1`.
    private func fill(forSegment index: Int) -> Double {
        let clamped = min(1, max(0, progress))
        return min(1, max(0, clamped * Double(clampedTotal) - Double(index)))
    }

    /// Empty-segment fill: dark only in Light mode over a bright scene; light
    /// otherwise (Dark mode, or a dark scene in Light mode - where a dark track
    /// would vanish into the dark water).
    private var trackColor: Color {
        (colorScheme == .light && backdropIsBright)
            ? Color.secondary.opacity(0.18)
            : Color.white.opacity(0.25)
    }

    var body: some View {
        HStack(spacing: SegmentedBarGeometry.spacing(segments: clampedTotal)) {
            ForEach(0..<clampedTotal, id: \.self) { index in
                segment(fill: fill(forSegment: index))
            }
        }
        .frame(height: 14)
        // AnimatedStepsBarView already interpolates the shared count. Animating the derived
        // widths again lets existing segments travel while newly inserted fills appear full.
        .transaction { $0.animation = nil }
    }

    private func segment(fill: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                shape.fill(trackColor)
                if fill > 0 {
                    shape
                        .fill(tint)
                        // A barely-started segment still needs to read as
                        // *something* - floor the sliver at 4pt so a tank's
                        // first few hundred steps are visible rather than
                        // sub-pixel.
                        .frame(width: max(4, geo.size.width * fill))
                }
            }
            // The partial fill is clipped to the segment's rounded shape so the
            // 4pt minimum can't spill past a segment's rounded left edge.
            .clipShape(shape)
        }
        .frame(maxWidth: .infinity)
    }
}

/// `StepsBarView` that **travels** between two step counts rather than cutting to
/// the new one.
///
/// The segment fills are animatable on their own - they are widths - but the count
/// beside them is text, so a plain `.animation` on the value slides the bar while the
/// number jumps to the end of it. Conforming to `Animatable` over a `Double` makes
/// SwiftUI hand this view every value in between and the count is read off that, so the
/// two arrive together.
///
/// **Surfaces that draw a filling bar use it**: onboarding's meet page, whose fill follows the
/// reader's finger, the paywall's showcase as it advances the example tank, and the tank itself,
/// where a step delivery is what moves it. A step delivery is a lump - a few hundred steps, or a
/// few thousand after a walk - and drawn straight it lands as a cut, with the creature's
/// stage-up firing against a bar that had not visibly got there yet. Travelling instead
/// is what lets the tank pace those stage-ups along the fill.
public struct AnimatedStepsBarView: View, Animatable {

    /// The steps the bar shows, fractional while it travels between values.
    public var steps: Double

    let stepBudget: Int
    let actualSteps: Int?
    let segmentsPerBar: Int
    let backdropIsBright: Bool
    let trackSpacing: CGFloat

    /// `nonisolated` because `Animatable` is not main-actor-bound and this view is.
    /// It only reads and writes a `Double`.
    public nonisolated var animatableData: Double {
        get { steps }
        set { steps = newValue }
    }

    /// `trackSpacing` is `StepsBarView`'s: the tank's 4 pt unless something drawn on
    /// the track needs more room above it.
    public init(
        steps: Double,
        stepBudget: Int,
        actualSteps: Int? = nil,
        segmentsPerBar: Int,
        backdropIsBright: Bool,
        trackSpacing: CGFloat = 4
    ) {
        self.steps = steps
        self.stepBudget = stepBudget
        self.actualSteps = actualSteps
        self.segmentsPerBar = segmentsPerBar
        self.backdropIsBright = backdropIsBright
        self.trackSpacing = trackSpacing
    }

    public var body: some View {
        StepsBarView(
            stepDelta: Int(steps.rounded()),
            stepBudget: stepBudget,
            actualSteps: actualSteps,
            segmentsPerBar: segmentsPerBar,
            backdropIsBright: backdropIsBright,
            trackSpacing: trackSpacing
        )
    }
}
