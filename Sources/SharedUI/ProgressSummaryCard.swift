#if os(iOS)
import Models
import SwiftUI

/// The Progress tab's share card: the reader's walking plan and how it is going, as an image they
/// post in their own voice.
///
///     MY PLAN
///     5,300 steps a day
///     ↗ +1,200 steps a day since I started
///     [███████████████░░░░░░░░░░░░░░░░░░░]
///     Start: 4,800                  Target: 8,000
///
///     12 goals met
///       M     T     W     T     F     S     S
///      (✓)   (◔)   (✓)   (◑)   ( )   ( )   ( )
///
///                   (the creature)
///                        Pip
///                       Pixfin
///
/// **Every number is the tab's own**, passed in by the tab from what its cards draw
/// (`ProgressShareData`): today's goal, the plan's bar - or, for a plan that started at 8,000 a day
/// or past it, the tab's scale of today's goal against the target in its place - the rise since
/// the plan started, the goals met and this week under the tank's ring, and the creature at today's
/// stage. The card lays them out and works none of them out again, so it cannot drift from the
/// screen - and it says them in the tab's own words (`WalkPlanWords`), so it cannot drift in what
/// it says either.
///
/// **The reader's own post.** First person ("My plan"), and it never states a drop or a zero: the
/// rise line is there only when they walk more than before their plan, and Goals met only once one
/// is met. With neither, it is the plan on its own.
///
/// **Plain ground, like the tab's.** The creature cards draw the tank's water, which carries their
/// type in two bands with the creature between; this card has type most of the way down, a bar and
/// a row of rings, all of which want the steady ground the tab gives them. A wash of the tint at the
/// top and a glow behind the creature keep it from reading as a screenshot of a form. It follows the
/// app's appearance, which `SharingService` injects into the render.
///
/// iOS only, as the ring and the plan's words are: the watch never shares anything.
///
/// `internal`: only `SharingService` builds it, and `@testable import SharedUI` exposes it to
/// snapshot tests.
struct ProgressSummaryCard: View {

    let data: ProgressShareData
    let format: ShareCardFormat

    /// The week's initials are read in these, as the tab reads them: the environment's rather than
    /// the process's, so a render follows its context and a snapshot suite can pin a language.
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if let bar = data.bar {
                planBar(bar)
                    .padding(.top, 16)
            }

            if let goalsMet = data.goalsMet {
                goalsMetRow(goalsMet)
                    .padding(.top, 22)
            }

            if let companion = data.companion {
                creature(companion)
                    .padding(.top, 14)
            } else {
                Spacer(minLength: 0)
            }

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 14)
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .background { backdrop }
    }

    // MARK: The plan

    /// "MY PLAN" over today's goal, the number large inside its phrase as Your plan draws it, and the
    /// rise under it when there is one.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Share.ProgressSummary.MyPlan", bundle: .module)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .tracking(1.2)
                .foregroundStyle(.secondary)

            WalkPlanWords.dailyGoal(
                Text(data.goal, format: .number)
                    .font(.system(size: 36, weight: .heavy, design: .rounded).monospacedDigit())
            )
            .font(.system(size: 19, weight: .bold, design: .rounded))
            .fixedSize(horizontal: false, vertical: true)

            // Only ever above zero; held here as well as where the tab packs it, since this is the
            // one surface the reader posts and a drop must never reach it.
            if let rise = data.rise, rise > 0 {
                riseLine(rise)
                    .padding(.top, 2)
            }
        }
    }

    /// "+1,200 steps a day since I started", behind the arrow Changes draws for a rise, in its green.
    /// The words stay in the primary ink: green type on a light card is too faint to read.
    private func riseLine(_ rise: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.green)
            Text("Share.ProgressSummary.Rise \(Text(rise, format: .number))", bundle: .module)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Your plan's bar, as the tab draws it: from the goal the plan started at to the one it rises
    /// toward, over "Start: 4,800" and "Target: 8,000" - or, for a plan that started at the target or
    /// past it, today's goal against the target on the tab's scale.
    @ViewBuilder
    private func planBar(_ bar: ProgressShareData.Bar) -> some View {
        switch bar {
        case let .fromStart(start, target, fraction):
            VStack(alignment: .leading, spacing: 8) {
                Capsule()
                    .fill(Color(.tertiarySystemFill))
                    .frame(height: Self.barHeight)
                    .overlay(alignment: .leading) {
                        if fraction > 0 {
                            GeometryReader { proxy in
                                // Never narrower than it is tall, so a plan a few steps along still
                                // shows a rounded start rather than a sliver - as the tab's bar does.
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(width: max(Self.barHeight, proxy.size.width * min(1, fraction)))
                            }
                        }
                    }

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    WalkPlanWords.barStart(Self.emphasized(start))
                    Spacer(minLength: 0)
                    WalkPlanWords.barTarget(Self.emphasized(target))
                }
                .font(Self.barLabelFont)
                .foregroundStyle(.secondary)
            }
        case let .againstTarget(goal, target):
            WalkPlanTargetScale(
                goal: goal,
                target: target,
                ink: .plain,
                barHeight: Self.barHeight,
                numberWeight: .bold
            )
            .font(Self.barLabelFont)
        }
    }

    /// A number the label around it is read with: "Start: **4,800**".
    private static func emphasized(_ value: Int) -> Text {
        Text(value, format: .number)
            .fontWeight(.bold)
            .foregroundStyle(.primary)
    }

    private static let barHeight: CGFloat = 10
    /// The bar's labels, the numbers in bold over it.
    private static let barLabelFont = Font.system(size: 13, weight: .medium, design: .rounded)

    // MARK: Goals met

    /// "12 goals met" over this week, a weekday's initial over the tank's ring for each day: the
    /// check for a day that met its goal, the way there for one short of it - today as far as it has
    /// got - and an empty track for a day to come or before the plan.
    private func goalsMetRow(_ goalsMet: ProgressShareData.GoalsMet) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            WalkPlanWords.goalsMet(goalsMet.count)
                .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 0) {
                ForEach(goalsMet.week) { day in
                    VStack(spacing: 6) {
                        Text(verbatim: initial(of: day.day))
                            .font(.system(size: 11, weight: day.isToday ? .bold : .medium, design: .rounded))
                            .foregroundStyle(day.isToday ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
                        DailyWalkRing(
                            fraction: day.fraction,
                            isMet: day.isMet,
                            ground: .plain,
                            diameter: Self.ringDiameter
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    /// The day's weekday as one letter, or one character: "M", "月", "一".
    private func initial(of day: DayKey) -> String {
        var counting = calendar
        counting.timeZone = timeZone
        var writing = counting
        writing.locale = locale
        guard let date = day.start(in: counting) else { return "" }
        let symbols = writing.veryShortStandaloneWeekdaySymbols
        let index = counting.component(.weekday, from: date) - 1
        return symbols.indices.contains(index) ? symbols[index] : ""
    }

    private static let ringDiameter: CGFloat = 24

    // MARK: The creature

    /// The creature at today's stage, in the colours it wears, taking what height the card has left,
    /// with its name under it. The name alone: nothing after it may agree with it, and the sprite
    /// already shows the stage.
    private func creature(_ companion: ProgressShareData.Companion) -> some View {
        VStack(spacing: 8) {
            sprite(companion)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Inset so the longest species - a moray, a giant squid - never reach the card's
                // edge, which `scaledToFit` would otherwise take them to.
                .padding(.horizontal, 36)
                .background { glow }

            nameText(companion)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func sprite(_ companion: ProgressShareData.Companion) -> some View {
        let stage = companion.species.growthStage(at: companion.stageIndex)
        if let art = companion.species.image(.stage(stage), variant: companion.variantID) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: companion.species.symbolPlaceholder)
                .font(.system(size: 72, weight: .light))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
        }
    }

    /// The name the reader gave the creature, drawn as they typed it; the species' own name stands in
    /// for a blank, as it does on the tab.
    private func nameText(_ companion: ProgressShareData.Companion) -> Text {
        companion.name.isEmpty ? companion.species.displayNameText : Text(verbatim: companion.name)
    }

    /// A soft light of the tint behind the creature, fading to nothing at the edge of the ellipse its
    /// region holds, so it never shows a rectangle's edge. Decorative.
    private var glow: some View {
        EllipticalGradient(
            colors: [Color.accentColor.opacity(0.16), Color.accentColor.opacity(0)],
            center: .center,
            startRadiusFraction: 0,
            endRadiusFraction: 0.5
        )
    }

    // MARK: Ground

    /// The system's background, with a wash of the tint coming down from the top.
    private var backdrop: some View {
        ZStack {
            Rectangle().fill(.background)
            LinearGradient(
                colors: [Color.accentColor.opacity(0.14), Color.accentColor.opacity(0)],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.55)
            )
        }
        .accessibilityHidden(true)
    }
}
#endif
