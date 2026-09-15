import Models
import SwiftUI

/// The shareable **in-progress** tank card — a day-N progress report the user
/// can post on any day of any tank, rather than only at completion.
///
/// This is the card that makes sharing repeatable. The completion portrait is a
/// trophy: one post per finished tank, which at a ~5–10 day tank means the
/// share loop fires a handful of times a month. A progress report is postable
/// on day 1, day 3, day 6 and at maturity, off the same tank — an order of
/// magnitude more posts from the same user, which is what turns sharing from an
/// event into a habit.
///
/// Anatomy, top to bottom: the day counter as the headline number, the current
/// growth stage as its subtitle, the creature at that stage, today's
/// contribution, then the tank-cumulative totals over segmented bars for both
/// water and steps.
///
/// Every number arrives pre-resolved in `TankProgressShareData` — budgets and
/// segment counts come from the same progression rules and per-tank snapshots
/// the Home tab's bars render from, so the card cannot drift from the live
/// screen. The card divides and formats; it derives no progression math.
///
/// `internal`: only `SharingService` builds it, and `@testable import SharedUI`
/// exposes it to snapshot tests.
struct TankProgressCard: View {

    let data: TankProgressShareData
    let format: ShareCardFormat

    /// `Int.formatted()` reads `Locale.autoupdatingCurrent`, NOT SwiftUI's
    /// environment — so without threading this through, the card's numbers take
    /// the locale of whatever process renders them (a render on a simulator in
    /// another region came out with narrow-space group separators: "40 000").
    /// Reading the environment makes the card follow its context and lets a
    /// snapshot suite pin a locale deterministically.
    @Environment(\.locale) private var locale

    /// The card follows the app's appearance so it looks like the tank it was
    /// shared from, which means its labels can't be a fixed white — over a
    /// bright-in-Light scene they flip to near-black, exactly as the tank's own
    /// chrome does. `SharingService` injects the live appearance into the render.
    @Environment(\.colorScheme) private var colorScheme

    private var ink: ShareCardInk {
        ShareCardInk.resolve(scene: data.scene, theme: data.theme, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            creatureSprite
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Beyond the card's own padding: `scaledToFit` grows every
                // sprite to fill the width, so the longest species (moray,
                // giant squid) end up with their snout flush against the
                // margin. Inset so no creature touches the card edge.
                .padding(.horizontal, 20)
                .padding(.vertical, 8)

            todayLine
                .padding(.bottom, 14)

            VStack(spacing: 12) {
                progressRow(
                    systemImage: "drop.fill",
                    value: data.waterLogCount,
                    budget: data.waterBudget,
                    segments: data.waterSegmentsPerBar,
                    // Water logs are small counts — a plain number reads better
                    // than compact notation ("7 / 15", never "7 / 15K").
                    format: .plain
                )
                progressRow(
                    systemImage: "figure.walk",
                    value: data.stepDelta,
                    budget: data.stepBudget,
                    segments: data.stepsSegmentsPerBar,
                    format: .grouped
                )
            }

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(ink.wordmark)
                .padding(.top, 18)
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .background {
            ShareWaterBackdrop(scene: data.scene, theme: data.theme)
        }
    }

    // MARK: Header

    /// Day counter as the headline, stage name beneath it, creature name on the
    /// trailing edge. The day number is the element that makes the card read as
    /// a progress report rather than a screenshot.
    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Share.Progress.Day \(data.dayNumber)", bundle: .module)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                stageText
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.tier(0.85))
            }
            Spacer(minLength: 12)
            Text(verbatim: data.creatureName)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(ink.tier())
    }

    /// Today's contribution — steps and logs recorded today, above the
    /// tank-cumulative bars. The steps half is dropped when Health steps aren't
    /// readable, so the line never shows a misleading zero.
    private var todayLine: some View {
        HStack(spacing: 10) {
            Text("Share.Progress.Today", bundle: .module)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .tracking(1)
                .foregroundStyle(ink.tier(0.7))

            if let todaySteps = data.todaySteps {
                todayValue(systemImage: "figure.walk", value: todaySteps.formatted(.number.locale(locale)))
            }
            todayValue(systemImage: "drop.fill", value: data.todayWaterLogs.formatted(.number.locale(locale)))

            Spacer(minLength: 0)
        }
    }

    private func todayValue(systemImage: String, value: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
            Text(verbatim: value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(ink.tier(0.95))
    }

    // MARK: Cumulative rows

    private enum NumberFormat { case plain, grouped }

    /// One metric's tank-cumulative line: icon, `value / budget`, and the
    /// segmented bar beneath. Both metrics render identically so the AND-gate
    /// (both bars must fill) reads as symmetric at a glance.
    private func progressRow(
        systemImage: String,
        value: Int,
        budget: Int,
        segments: Int,
        format: NumberFormat
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                Text(verbatim: "\(formatted(value, as: format)) / \(formatted(budget, as: format))")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Spacer(minLength: 0)
            }
            .foregroundStyle(ink.tier())

            SegmentedShareBar(fraction: fraction(value, of: budget), segments: segments, ink: ink)
                .frame(height: 10)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(ink.panelFill(0.16))
        }
    }

    private func formatted(_ value: Int, as format: NumberFormat) -> String {
        switch format {
        case .plain:   return value.formatted(.number.grouping(.never).locale(locale))
        case .grouped: return value.formatted(.number.locale(locale))
        }
    }

    /// Clamped `0…1`. A tank whose bar is already full (surplus is discarded)
    /// renders a full bar rather than overflowing it.
    private func fraction(_ value: Int, of budget: Int) -> Double {
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(value) / Double(budget)))
    }

    // MARK: Creature

    /// The sprite for the tank's current growth stage. Falls back to the
    /// species' SF Symbol when that stage's imageset hasn't shipped.
    @ViewBuilder
    private var creatureSprite: some View {
        if let art = data.species.image(.stage(currentStage), variant: data.variantID) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: data.species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(ink.tier())
                .symbolRenderingMode(.hierarchical)
        }
    }

    /// `stageIndex` clamped to a valid stage, so a stale or out-of-range index
    /// renders the nearest stage rather than crashing.
    private var currentStage: GrowthStage {
        let stages = data.species.growthStages
        guard !stages.isEmpty else {
            return GrowthStage(id: "mature", nameKey: "GrowthStage.Mature")
        }
        return stages[max(0, min(stages.count - 1, data.stageIndex))]
    }

    /// Localized stage name, resolved from this bundle's catalog — the same
    /// source the Home tab's caption and the Encyclopedia read, so the card
    /// says exactly what the app says.
    private var stageText: Text {
        Text(LocalizedStringKey(currentStage.nameKey), bundle: .module)
    }
}

/// The share card's segmented progress bar: `segments` equal-width slots with a
/// continuous fill laid over them, so a partly-filled segment still shows
/// movement. Mirrors the Home tab's bar vocabulary with plain shapes, so the
/// card stays a pure `SharedUI` view with no Tank dependency.
struct SegmentedShareBar: View {

    /// Overall fill across the whole bar, `0…1`.
    let fraction: Double
    let segments: Int
    /// Passed in rather than read from the environment: the bar is drawn inside
    /// a card whose ink depends on the *scene*, which this view has no way to
    /// see. Defaults to white so any other caller gets the original look.
    var ink: ShareCardInk = ShareCardInk(isDark: false)

    var body: some View {
        GeometryReader { proxy in
            let count = max(1, segments)
            let gap: CGFloat = 3
            let slot = (proxy.size.width - gap * CGFloat(count - 1)) / CGFloat(count)

            HStack(spacing: gap) {
                ForEach(0..<count, id: \.self) { index in
                    Capsule()
                        .fill(ink.panelFill(0.22))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(ink.tier())
                                .frame(width: slot * fill(ofSegment: index, slots: count))
                        }
                        .frame(width: slot)
                }
            }
        }
    }

    /// How much of segment `index` is filled, `0…1` — the overall fraction
    /// distributed across the slots, so the bar fills left to right.
    private func fill(ofSegment index: Int, slots: Int) -> CGFloat {
        let filled = max(0, min(1, fraction)) * Double(slots)
        return CGFloat(max(0, min(1, filled - Double(index))))
    }
}
