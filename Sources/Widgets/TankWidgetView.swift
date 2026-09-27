import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI
import WidgetKit

/// Renders the home-screen tank widget for whichever family the system asks
/// for. System families (small/medium/large, plus the iPad-only extra-large)
/// draw the creature sprite over the theme gradient with the tank's steps bar,
/// today's walk under it, and a "Day N · stage" caption; accessory families
/// (lock-screen) lean on gauges + text, which survive the system monochrome
/// tint (a full-colour sprite would desaturate to a silhouette).
///
/// All progress math comes from `ProgressionBudgets` - the same rules the home
/// tab and watch complication use - so the surfaces can never drift. Today's
/// walk is the snapshot's own (`WatchTankSnapshot.dailyWalk`), already carried
/// onto the entry's day by the provider, so the view draws it as it draws the
/// day counter: as it is.
struct TankWidgetView: View {

    @Environment(\.widgetFamily) private var family

    let entry: TankWidgetEntry

    var body: some View {
        content(for: family)
            .containerBackground(for: .widget) { widgetBackground(for: family) }
            // Tap-through: opens the app to the tank tab and records
            // `widget_opened` with this family. The whole widget is the target.
            .widgetURL(WidgetFamilyKind(family).map(WidgetDeepLink.url(family:)))
    }

    /// Family-specific content, taking the family explicitly so snapshot tests
    /// can render a given family directly — the `\.widgetFamily` environment
    /// value is read-only, so it can't be injected via `.environment(_:_:)`.
    @ViewBuilder
    func content(for family: WidgetFamily) -> some View {
        switch family {
        case .systemSmall:          small
        case .systemMedium:         medium
        case .systemLarge:          large
        case .systemExtraLarge:     extraLarge
        case .accessoryCircular:    circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:      inline
        default:                    small
        }
    }

    /// Full-bleed widget background: the theme gradient behind system families
    /// (a neutral fill when there's no tank), clear behind accessory families
    /// (the lock screen shows through).
    ///
    /// `ThemeBackdrop` rather than the raw gradient, because every system
    /// family hardcodes white text over this and the themes' Light stops are
    /// pale — Freshwater, the free tier's only theme and so the widget most new
    /// users place, rendered its whole tile at 1.31:1. The backdrop pins the
    /// dark stops; the secondary lines below also dropped an `.opacity(0.85)`
    /// that took Freshwater's palest stop to 4.05:1, under the 4.5:1 floor.
    /// They stay de-emphasised by size, which is what was carrying it anyway.
    @ViewBuilder
    func widgetBackground(for family: WidgetFamily) -> some View {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge:
            if let metrics {
                ThemeBackdrop(metrics.theme)
            } else {
                Color(.systemBackground)
            }
        default:
            Color.clear
        }
    }

    // MARK: - System families

    @ViewBuilder
    private var small: some View {
        if let metrics {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    nameLabel(metrics, font: .caption.weight(.semibold))
                    Spacer(minLength: 0)
                    Text("Widget.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                }
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let walk = metrics.walk {
                    // Today's ring ahead of the tank's bar: a ring for today and a bar
                    // for the tank, the tank screen's own grammar. No count beside it -
                    // this tile has no room for a second number - so VoiceOver gets the
                    // walk in words instead.
                    HStack(spacing: BarStyle.compact.spacing) {
                        walkRing(walk, style: .compact)
                            .dailyWalkAccessibility(walk)
                        miniBar(metrics.stepsFraction, tint: .green)
                    }
                } else {
                    miniBar(metrics.stepsFraction, tint: .green)
                }
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    @ViewBuilder
    private var medium: some View {
        if let metrics {
            HStack(spacing: 14) {
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    if metrics.walk != nil {
                        // The first thing to go when the column runs out of height is
                        // the time left, never the name: a creature name on two lines,
                        // on a phone's smaller tile, leaves no room for the row's second
                        // line. `ViewThatFits` measures each column at its full width,
                        // so it knows how many lines the name takes there.
                        ViewThatFits(in: .vertical) {
                            mediumColumn(metrics, showsWalkStatus: true)
                            mediumColumn(metrics, showsWalkStatus: false)
                        }
                    } else {
                        mediumColumn(metrics, showsWalkStatus: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    private func mediumColumn(_ metrics: Metrics, showsWalkStatus: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            nameLabel(metrics, font: .headline)
            caption(metrics)
                .font(.caption)
            Spacer(minLength: 0)
            tankProgress(metrics, style: .compact, showsWalkStatus: showsWalkStatus)
        }
    }

    @ViewBuilder
    private var large: some View {
        if let metrics {
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    nameLabel(metrics, font: .title3.weight(.bold), alignment: .center)
                    caption(metrics)
                        .font(.subheadline)
                }
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                tankProgress(metrics, style: .compact)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
        }
    }

    /// iPad-only. Roughly 2:1 (752×364 on a 13" iPad) - twice `large`'s width
    /// at about its height - so it takes `medium`'s side-by-side shape rather
    /// than a stretched `large`, with the creature given the whole left half.
    /// Everything is scaled up rather than padded out: at `large`'s type sizes
    /// this canvas reads as a small widget stranded in a big frame.
    @ViewBuilder
    private var extraLarge: some View {
        if let metrics {
            HStack(spacing: 28) {
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    nameLabel(metrics, font: .title.weight(.bold))
                    caption(metrics)
                        .font(.title3)
                    Spacer(minLength: 0)
                    tankProgress(metrics, style: .expanded)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem(symbolFont: .system(size: 64), textFont: .title2)
        }
    }

    /// Takes its type sizes as parameters so the extra-large canvas doesn't
    /// render a `largeTitle` fish adrift in 750pt of width. The defaults are
    /// what small/medium/large draw.
    private func emptySystem(
        symbolFont: Font = .largeTitle,
        textFont: Font = .callout
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "fish")
                .font(symbolFont)
                .foregroundStyle(.secondary)
            Text("Widget.Empty", bundle: .module)
                .font(textFont)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Accessory families (lock screen)

    private var circular: some View {
        Gauge(value: metrics?.stepsFraction ?? 0) {
            Image(systemName: "figure.walk")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.green)
    }

    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    // One line, unlike every system family: this canvas is a
                    // fixed ~3 text rows tall, and it was sized when two bars
                    // took two of them. With one bar left a wrapped name would
                    // fit, but the name shares its row with the day counter,
                    // and scaling down still shows the whole name - just
                    // smaller - without reflowing the row.
                    metrics.nameText
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(Self.accessoryNameMinimumScale)
                    Spacer(minLength: 0)
                    Text("Widget.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                accessoryBar(icon: "figure.walk", value: metrics.stepsFraction, tint: .green)
            }
        } else {
            emptyLabel
        }
    }

    @ViewBuilder
    private var inline: some View {
        if let metrics {
            // How far the tank has been walked, which is how far it is from
            // completing.
            Label {
                Text(metrics.stepsFraction, format: .percent.precision(.fractionLength(0)))
            } icon: {
                Image(systemName: "figure.walk")
            }
        } else {
            emptyLabel
        }
    }

    private var emptyLabel: some View {
        Label {
            Text("Widget.Empty", bundle: .module)
        } icon: {
            Image(systemName: "fish")
        }
    }

    // MARK: - Building blocks

    /// The creature at its current growth stage, or the species' SF Symbol
    /// fallback when that stage's imageset hasn't shipped.
    ///
    /// Three sources, in order. `entry.sprite` is the App Group cache the host
    /// app fills, and the only one the shipping extension can use: this target
    /// does not link `CreatureArt`, because Xcode copies an SPM resource bundle
    /// into every product that links its target and doing so here would put a
    /// second ~93 MB copy of the catalog inside the app.
    ///
    /// The catalog branch is not dead code, and it is never taken in the
    /// extension: `TankWidgetShowcase` mounts this same view *inside the app*,
    /// for onboarding's home-screen page and the App Store deck's
    /// `07_WidgetAndWatch` frame, where the catalog is present. Without it both
    /// would render an SF Symbol.
    @ViewBuilder
    private func sprite(_ metrics: Metrics) -> some View {
        if let cached = entry.sprite {
            Image(uiImage: cached)
                .resizable()
                .scaledToFit()
        } else if let art = metrics.species.image(.stage(metrics.stage), variant: metrics.variantID) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: metrics.species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
                .padding(8)
        }
    }

    /// "Day N · {localized stage name}" — leads with the real progress signal
    /// (the creature's stage), or a completion line once the tank is done.
    @ViewBuilder
    private func caption(_ metrics: Metrics) -> some View {
        if metrics.isCompleted {
            Text("Widget.Complete", bundle: .module)
        } else {
            // The stage name is interpolated as a `Text`, not a resolved
            // `String`. A `String` has to be looked up before the outer format
            // is localized, and `String(localized:)` reads the process language
            // rather than the environment locale — so the caption would
            // localize while the stage name inside it stayed in English.
            // Interpolating a `Text` defers that lookup, and the key it
            // resolves comes from a `String` variable, which is what selects
            // `LocalizedStringKey.init(_ value: String)` over the
            // interpolation overload that would look up "GrowthStage.%@".
            // The extracted key is unchanged ("Widget.Day.Stage %lld %@").
            Text(
                "Widget.Day.Stage \(metrics.dayNumber) \(Text(LocalizedStringKey(metrics.stage.nameKey), bundle: .sharedUI))",
                bundle: .module
            )
        }
    }

    /// The creature name, wrapped rather than truncated.
    ///
    /// The name is the one string here with no length ceiling - it is user
    /// data, and the default is the localized species name, which is already
    /// long enough to ellipse on the *widest* canvas the widget ships
    /// ("Blacktip reef sh…" on extra-large). A truncated name is the worst
    /// failure available to this surface, because the name is what the glance
    /// is about, so it takes a second line; the scale factor only engages when
    /// two lines still don't fit, which is where the small family lands on the
    /// longest names.
    private static let nameLineLimit = 2
    private static let nameMinimumScale = 0.7

    /// The floor for the lock-screen rectangular family, whose canvas can't
    /// take a second line (`rectangular` says why) and so has nothing but the
    /// scale factor to work with. It has to reach further down than the system
    /// families' 0.7: the longest name in any catalog is the German peacock
    /// mantis shrimp, "Pfauen-Fangschreckenkrebs", and on 172pt shared with the
    /// day counter that still ellipses at 0.7.
    private static let accessoryNameMinimumScale = 0.6

    private func nameLabel(
        _ metrics: Metrics,
        font: Font,
        alignment: TextAlignment = .leading
    ) -> some View {
        metrics.nameText
            .font(font)
            .lineLimit(Self.nameLineLimit)
            .minimumScaleFactor(Self.nameMinimumScale)
            .multilineTextAlignment(alignment)
    }

    /// Bar sizing per family. `compact` is what small/medium/large draw;
    /// `expanded` is for the extra-large canvas, where a 5pt capsule spanning
    /// ~350pt reads as a hairline rather than a progress bar.
    ///
    /// Today's walk under the bar takes its sizes from here too, so it scales with
    /// the bar it sits under: its ring in the bar's icon column, a little narrower
    /// than the column, today's count set semibold, and the time left a size down
    /// from the count.
    private struct BarStyle {
        let barHeight: CGFloat
        let iconWidth: CGFloat
        let font: Font
        let spacing: CGFloat
        let ringDiameter: CGFloat
        /// Today's count, set semibold.
        let walkFont: Font
        /// The time left, or "Goal met" set semibold.
        let walkStatusFont: Font
        /// Between the tank's bar and today's walk under it.
        let walkRowSpacing: CGFloat

        static let compact = BarStyle(
            barHeight: 5, iconWidth: 16, font: .caption2, spacing: 6,
            ringDiameter: 14, walkFont: .caption, walkStatusFont: .caption2, walkRowSpacing: 6
        )
        static let expanded = BarStyle(
            barHeight: 10, iconWidth: 26, font: .body, spacing: 12,
            ringDiameter: 22, walkFont: .body, walkStatusFont: .subheadline, walkRowSpacing: 10
        )
    }

    /// The tank's bar, and under it today's walk while the tank has one to draw,
    /// on the families with room for words: a bar for the tank and a ring for
    /// today, as the tank screen draws them. With no walk it is the bar alone,
    /// exactly as the widget drew it before there was a walk.
    ///
    /// `showsWalkStatus` drops the time left, which the medium family does when a
    /// name on two lines leaves its column no room for the row's second line.
    @ViewBuilder
    private func tankProgress(_ metrics: Metrics, style: BarStyle, showsWalkStatus: Bool = true) -> some View {
        let bar = labelledBar(
            icon: "figure.walk",
            value: metrics.stepsFraction,
            trailing: metrics.stepsTrailing,
            tint: .green,
            style: style
        )
        if let walk = metrics.walk {
            VStack(alignment: .leading, spacing: style.walkRowSpacing) {
                bar
                walkRow(walk, style: style, showsStatus: showsWalkStatus)
            }
        } else {
            bar
        }
    }

    /// Today's walk: the ring in the bar's icon column, then "Today 2,900 / 4,800",
    /// then "about 20 min left" or "Goal met" - beside the count where the row is
    /// wide enough for both, under it where it is not.
    ///
    /// **The numbers in full**, as the tank draws them, not compact like the bar's
    /// "48K/60K": today's are four digits, and the bar's count is where the room ran
    /// out. Both lines scale down before they clip, a French count on a phone's
    /// medium tile being the case that needs it.
    ///
    /// One element to VoiceOver, which reads the whole of it whichever parts the
    /// canvas had room to draw.
    private func walkRow(_ walk: DailyWalk, style: BarStyle, showsStatus: Bool) -> some View {
        Group {
            if showsStatus {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: style.spacing) {
                        walkRing(walk, style: style)
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            walkCount(walk, style: style)
                            Spacer(minLength: Self.walkStatusGap)
                            walkStatus(walk, style: style)
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        walkCountLine(walk, style: style)
                        // Under the count, not under the ring.
                        walkStatus(walk, style: style)
                            .padding(.leading, style.iconWidth + style.spacing)
                    }
                }
            } else {
                walkCountLine(walk, style: style)
            }
        }
        .dailyWalkAccessibility(walk)
    }

    /// The least space between today's count and the time left beside it.
    private static let walkStatusGap: CGFloat = 12

    /// How far today's words may shrink before they clip. French sets the floor: its
    /// count is the longest ("Aujourd’hui 24 800 / 12 500" at a five-digit walk), and
    /// on the medium tile of the smallest iPhone iOS 26 runs on, the SE, it needs 0.7
    /// to fit beside the ring.
    private static let walkMinimumScale: CGFloat = 0.7

    /// The ring and today's count, the part of the row every family keeps.
    private func walkCountLine(_ walk: DailyWalk, style: BarStyle) -> some View {
        HStack(spacing: style.spacing) {
            walkRing(walk, style: style)
            walkCount(walk, style: style)
        }
    }

    /// Today's ring, as the tank draws it under its steps bar and the Progress tab
    /// on its Goals met card: filling in green, a check once the goal is met. It
    /// sits in the bar's icon column, under the walking figure. Its ground is dark
    /// water, since the widget draws on the theme's pinned dark stops, which gives
    /// it the same white track the bar has.
    private func walkRing(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkRing(
            fraction: walk.fraction,
            isMet: walk.isMet,
            ground: .overWater(isBright: false),
            diameter: style.ringDiameter
        )
        .frame(width: style.iconWidth)
    }

    /// "Today 2,900 / 4,800": the one sentence for today's walk, which the tank
    /// says too (`DailyWalkWords`).
    private func walkCount(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkWords.today(walk)
            .font(style.walkFont.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(Self.walkMinimumScale)
    }

    /// "about 20 min left", or "Goal met": the tank's own words
    /// (`DailyWalkStatusText`). A size down from today's count rather than a
    /// shade lighter, as the widget's other secondary lines are: the backdrop's
    /// dark stops leave no contrast to spend on opacity.
    private func walkStatus(_ walk: DailyWalk, style: BarStyle) -> some View {
        DailyWalkStatusText(isMet: walk.isMet, minutesLeft: walk.minutesLeft)
            .font(walk.isMet ? style.walkStatusFont.weight(.semibold) : style.walkStatusFont)
            .lineLimit(1)
            .minimumScaleFactor(Self.walkMinimumScale)
    }

    /// Thin unlabelled progress capsule for the small family.
    private func miniBar(_ value: Double, tint: Color, height: CGFloat = BarStyle.compact.barHeight) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
    }

    /// Icon + capsule + trailing count, for the medium/large/extra-large families.
    private func labelledBar(
        icon: String,
        value: Double,
        trailing: String,
        tint: Color,
        style: BarStyle = .compact
    ) -> some View {
        HStack(spacing: style.spacing) {
            Image(systemName: icon)
                .font(style.font)
                .frame(width: style.iconWidth)
            miniBar(value, tint: tint, height: style.barHeight)
            Text(verbatim: trailing)
                .font(style.font.monospacedDigit())
        }
    }

    /// Compact icon + system `ProgressView`, for the tinted rectangular
    /// accessory complication. (`.accessoryLinearCapacity` stacks the icon
    /// above the bar, which overflows the ~3-line accessory height.)
    private func accessoryBar(icon: String, value: Double, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2)
                .frame(width: 14)
            ProgressView(value: value)
                .tint(tint)
        }
    }

    // MARK: - Derived metrics

    private struct Metrics {
        let species: Species
        let stage: GrowthStage
        /// A `Text`, not a `String`: an unnamed creature falls back to its
        /// species name, and resolving that eagerly reads the process language
        /// instead of the environment locale.
        let nameText: Text
        let dayNumber: Int
        let stepsFraction: Double
        let stepsTrailing: String
        let theme: SpeciesTheme
        let isCompleted: Bool
        let variantID: String?
        /// Today's walk, or `nil` for a family to draw exactly what it drew before
        /// there was one: a completed tank, and a running one whose phone has not
        /// read a walk (no step access, or a fresh install before its first read).
        let walk: DailyWalk?
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        // Credited: bounded to the tank's steps budget so the trailing label
        // can't read past its own denominator, exactly as the phone's bar does.
        let stepDelta = ProgressionBudgets.creditedStepDelta(
            stepDelta: entry.snapshot.tankStepDelta,
            tankOrdinal: tank.tankOrdinal
        )
        // The stage the phone draws - steps walked on the growth segments,
        // floored by the stage the tank has reached.
        let stage = tank.companionSpecies.growthStage(at: entry.snapshot.stageIndex)
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        return Metrics(
            species: tank.companionSpecies,
            stage: stage,
            nameText: tank.companionName.isEmpty
                ? tank.companionSpecies.displayNameText
                : Text(verbatim: tank.companionName),
            dayNumber: entry.snapshot.dayNumber,
            // Continuous, not segment-quantized: the widget's bar is a plain
            // progress fill, so every walk should move it. The segment
            // crossings still drive the growth stage.
            stepsFraction: ProgressionBudgets.stepsFraction(
                stepDelta: stepDelta,
                tankOrdinal: tank.tankOrdinal
            ),
            stepsTrailing: "\(stepDelta.formatted(.number.notation(.compactName)))/\(stepsBudget.formatted(.number.notation(.compactName)))",
            theme: tank.companionSpecies.theme,
            isCompleted: tank.isCompleted,
            variantID: tank.variantID,
            walk: entry.snapshot.dailyWalk
        )
    }
}

private extension View {

    /// Today's walk as one element to VoiceOver, wherever the widget draws it: "Today,
    /// 2,900 of 4,800 steps", then "about 20 minutes left" or "Goal met". The time left
    /// is its value, so it is read even where the tile had no room to draw it - the
    /// small family's lone ring, and a medium column that dropped it for a long name.
    func dailyWalkAccessibility(_ walk: DailyWalk) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(DailyWalkWords.todayAccessibility(walk))
            .accessibilityValue(DailyWalkStatusText.spokenText(isMet: walk.isMet, minutesLeft: walk.minutesLeft))
    }
}
