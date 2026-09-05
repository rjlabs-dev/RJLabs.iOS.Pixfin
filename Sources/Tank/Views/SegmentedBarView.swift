import SharedUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Variable-width segmented progress bar shared by both the water and steps
/// bars.
///
/// Renders `totalSegments` rounded-rectangle segments side-by-side, each
/// filling proportionally so a 5-segment bar and a 10-segment bar both
/// span the same horizontal width — the user-facing visual is "more
/// segments = denser bar," not "more segments = wider bar." `totalSegments`
/// is per-tank now (water = species's growth-stage count, steps = journey's
/// segment count), no longer a global constant.
///
/// Fills **continuously**, not in whole-segment jumps: the segment the user is
/// currently inside is partially filled by the leftover fraction, so every log
/// / step moves the bar. A tank at 2 of 30 logs shows a sliver of the first
/// segment instead of an untouched bar. Whole-segment crossings remain the
/// milestone events (they advance the creature's stage) — this only makes the
/// travel between them visible.
///
/// No animation — segment fills update with the underlying state, snap-style.
struct SegmentedBarView: View {

    /// Progress across the whole bar, `0...1` (renderer clamps). Segment `i` is
    /// full when `progress ≥ (i+1)/totalSegments`; the segment straddling the
    /// value renders the remainder.
    let progress: Double

    /// Total segments to render. Per-tank value: a 5-stage species → 5
    /// water-bar segments; a 10-segment Titanic descent journey → 10
    /// steps-bar segments.
    let totalSegments: Int

    let tint: Color

    /// Whether the scene behind the bar is bright in Light mode. The bar sits at
    /// the tank's (always-dark) bottom, so the empty-segment track is **light**
    /// over a dark backdrop (Dark mode, or a dark scene in Light mode) and
    /// **dark** over a bright scene in Light mode — mirroring the over-water text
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
    /// otherwise (Dark mode, or a dark scene in Light mode — where a dark track
    /// would vanish into the dark water).
    private var trackColor: Color {
        (colorScheme == .light && backdropIsBright)
            ? Color.secondary.opacity(0.18)
            : Color.white.opacity(0.25)
    }

    var body: some View {
        // Spacing scales down at higher segment counts so a 10-segment bar
        // doesn't overflow horizontal space on iPhone narrow widths. 4pt at
        // 5 segments, ~2pt at 10+ segments.
        let spacing: CGFloat = max(2, 4 - CGFloat(clampedTotal - 5) * 0.4)
        HStack(spacing: spacing) {
            ForEach(0..<clampedTotal, id: \.self) { index in
                segment(fill: fill(forSegment: index))
            }
        }
        .frame(height: 14)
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
                        // *something* — floor the sliver at 4pt so the first
                        // log of a 30-log tank is visible rather than sub-pixel.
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

/// Labelled water bar — icon, count, segmented bar.
///
/// `segmentsPerBar` comes from the active tank's `waterSegmentsPerBar`
/// (= species's growth-stage count). The user always sees N evenly-sized
/// segments; the species's biology dictates how many.
struct WaterBarView: View {

    let logCount: Int
    let logBudget: Int
    let segmentsPerBar: Int
    let backdropIsBright: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.title3)
                .foregroundStyle(Color.blue)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tank.Bar.Water.Label", bundle: .module)
                        .font(.subheadline.weight(.bold))
                        // White over the live glass/water, adaptive over the
                        // opaque fallback (Reduce Transparency / snapshots) —
                        // matches the quick-stat pills so the label reads over
                        // the tank water instead of staying dark.
                        .sceneOverlayForegroundStyle()
                    Spacer()
                    Text(verbatim: "\(logCount.formatted()) / \(logBudget.formatted())")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .sceneOverlayForegroundStyle(secondary: true)
                }
                SegmentedBarView(
                    progress: logBudget > 0 ? Double(logCount) / Double(logBudget) : 0,
                    totalSegments: segmentsPerBar,
                    tint: .blue,
                    backdropIsBright: backdropIsBright
                )
            }
        }
        // One VoiceOver element — "Water, 7 / 15" — with the icon hidden above.
        // The combined label also carries the count, so e2e reads `.label` to
        // confirm a log advanced the bar.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Tank.waterBar)
    }
}

/// Shown under the water bar once the day's four logs have landed.
///
/// The bar alone can't say this either: past the cap it simply stops moving,
/// which is indistinguishable from a bug. The notice appears at the log that
/// *reaches* the cap rather than after one that overshot it, so the user knows
/// where they stand before tapping again and the message reads as "today's
/// water is done" rather than as a refusal.
///
/// Two things it must never do. It must not tell the user to stop drinking -
/// this is a hydration app, and the cap is about the tank, so the copy keeps
/// the "keep sipping" clause in every locale. And it must not imply a daily
/// goal: it exists only in the state where the allowance is already met, so
/// there is never an unmet target on screen.
///
/// Non-interactive, unlike its steps-side neighbour below - there is nothing
/// here to fix, only something to know.
struct DailyWaterCapNoticeView: View {

    /// The creature's name, so the sentence is about *this* tank's animal
    /// rather than a generic one. User-chosen, so it carries no grammatical
    /// gender for the translations to agree with.
    let creatureName: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.blue)
                .accessibilityHidden(true)
            Text("Tank.Water.DailyCapReached \(creatureName)", bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.leading)
                // Two lines in most locales, so it needs its natural multi-line
                // height rather than one truncated one.
                .fixedSize(horizontal: false, vertical: true)
                // But not unbounded: `creatureName` is user input interpolated
                // mid-sentence, and this notice sits inside the bars card above
                // the tab bar, so a long name grows the card upward into the
                // water. Three lines covers every locale's own wrapping (the
                // longest is two) plus a name at the 32-Character limit; past
                // that it truncates rather than eating the scene.
                .lineLimit(3)
            Spacer(minLength: 4)
        }
        // Same adaptive treatment as the bar labels above it: white over the
        // live glass, `.primary` over the opaque Reduce-Transparency and
        // snapshot fallback.
        .sceneOverlayForegroundStyle()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Tank.dailyWaterCapNotice)
    }
}

/// Labelled steps bar — icon, delta, segmented bar.
///
/// `segmentsPerBar` comes from the active tank's `stepsSegmentsPerBar`
/// (= journey's segment count). A 5-segment "Quiet Pond" journey reads
/// "3/5"; a 10-segment "Titanic Descent" reads "3/10".
struct StepsBarView: View {

    let stepDelta: Int
    let stepBudget: Int
    let segmentsPerBar: Int
    let backdropIsBright: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.title3)
                .foregroundStyle(Color.green)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tank.Bar.Steps.Label", bundle: .module)
                        .font(.subheadline.weight(.bold))
                        // Adaptive over the tank water (white on glass, .primary
                        // on the opaque fallback), matching WaterBarView + the pills.
                        .sceneOverlayForegroundStyle()
                    Spacer()
                    Text(verbatim: "\(stepDelta.formatted()) / \(stepBudget.formatted())")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .sceneOverlayForegroundStyle(secondary: true)
                }
                SegmentedBarView(
                    progress: stepBudget > 0 ? Double(max(0, stepDelta)) / Double(stepBudget) : 0,
                    totalSegments: segmentsPerBar,
                    tint: .green,
                    backdropIsBright: backdropIsBright
                )
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Tank.stepsBar)
    }
}

/// Shown under the steps bar when Pixfin cannot read steps from Health.
///
/// The bar alone can't say this. A pinned `0 / 40,000` looks identical to a
/// tank whose owner simply hasn't walked yet, so without a word here the one
/// state the user must act on is the one that looks most like normal progress -
/// and tank completion is AND-gated on that bar, so the tank silently can never
/// finish. Deliberately calm and non-blocking: it explains and offers the fix
/// rather than scolding or interrupting - a missed permission is not a failure
/// the user should be told off for.
struct StepsAccessNoticeView: View {

    /// Forces a copy variant in snapshots. `nil` reads the real device, which is
    /// what ships - the host running the test must not decide which string is
    /// under test. Declared BEFORE `onConnect` so the trailing closure at the
    /// call site still binds to the handler.
    var forcedIsPad: Bool? = nil

    let onConnect: () -> Void

    var body: some View {
        // An iPad has no pedometer, so its steps can only arrive from a paired
        // iPhone or Watch - there is no permission on this device to grant, and
        // the iPhone copy's "check Steps in Health" would send the user somewhere
        // that cannot help. Read here rather than threaded through state because
        // it is a device constant, not an input that changes.
        let isPad: Bool
        if let forcedIsPad {
            isPad = forcedIsPad
        } else {
            #if os(iOS)
            isPad = UIDevice.current.userInterfaceIdiom == .pad
            #else
            isPad = false
            #endif
        }
        return Button(action: onConnect) {
            HStack(spacing: 10) {
                Image(systemName: "heart.text.square")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
                Text(isPad ? "Tank.Steps.NoAccess.Pad" : "Tank.Steps.NoAccess", bundle: .module)
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    // The row wraps to two lines in most locales, so it needs the
                    // natural multi-line height rather than a single truncated one.
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            // Same adaptive treatment as the bar labels above it: white over the
            // live glass, `.primary` over the opaque Reduce-Transparency and
            // snapshot fallback.
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity, alignment: .leading)
            // A glass fill contributes no hit region, and this row sits inside
            // the bars' glass panel - without an explicit shape only the glyphs
            // and text would be tappable.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Tank.connectHealth)
    }
}
