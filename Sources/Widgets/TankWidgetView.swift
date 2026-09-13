import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI
import WidgetKit

/// Renders the home-screen tank widget for whichever family the system asks
/// for. System families (small/medium/large, plus the iPad-only extra-large)
/// draw the creature sprite over the theme gradient with progress bars + a
/// "Day N · stage" caption; accessory families (lock-screen) lean on gauges +
/// text, which survive the system monochrome tint (a full-colour sprite would
/// desaturate to a silhouette).
///
/// All progress math comes from `ProgressionBudgets` — the same rules the home
/// tab and watch complication use — so the surfaces can never drift.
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
                VStack(spacing: 4) {
                    miniBar(metrics.waterFraction, tint: .cyan)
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
                VStack(alignment: .leading, spacing: 8) {
                    nameLabel(metrics, font: .headline)
                    caption(metrics)
                        .font(.caption)
                    Spacer(minLength: 0)
                    labelledBar(
                        icon: "drop.fill",
                        value: metrics.waterFraction,
                        trailing: metrics.waterTrailing,
                        tint: .cyan
                    )
                    labelledBar(
                        icon: "figure.walk",
                        value: metrics.stepsFraction,
                        trailing: metrics.stepsTrailing,
                        tint: .green
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
        } else {
            emptySystem()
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
                VStack(spacing: 8) {
                    labelledBar(
                        icon: "drop.fill",
                        value: metrics.waterFraction,
                        trailing: metrics.waterTrailing,
                        tint: .cyan
                    )
                    labelledBar(
                        icon: "figure.walk",
                        value: metrics.stepsFraction,
                        trailing: metrics.stepsTrailing,
                        tint: .green
                    )
                }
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
                    labelledBar(
                        icon: "drop.fill",
                        value: metrics.waterFraction,
                        trailing: metrics.waterTrailing,
                        tint: .cyan,
                        style: .expanded
                    )
                    labelledBar(
                        icon: "figure.walk",
                        value: metrics.stepsFraction,
                        trailing: metrics.stepsTrailing,
                        tint: .green,
                        style: .expanded
                    )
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
        Gauge(value: metrics?.waterFraction ?? 0) {
            Image(systemName: "drop.fill")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.cyan)
    }

    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    // One line, unlike every system family: this canvas is a
                    // fixed ~3 text rows tall and the two bars below already
                    // take two of them, so a wrapped name would push the steps
                    // bar off the complication rather than make the name
                    // readable. It scales down instead, which still shows the
                    // whole name - just smaller.
                    metrics.nameText
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(Self.accessoryNameMinimumScale)
                    Spacer(minLength: 0)
                    Text("Widget.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                accessoryBar(icon: "drop.fill", value: metrics.waterFraction, tint: .cyan)
                accessoryBar(icon: "figure.walk", value: metrics.stepsFraction, tint: .green)
            }
        } else {
            emptyLabel
        }
    }

    @ViewBuilder
    private var inline: some View {
        if let metrics {
            Label {
                Text(verbatim: "\(metrics.todayWaterCount)")
            } icon: {
                Image(systemName: "drop.fill")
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
    private struct BarStyle {
        let barHeight: CGFloat
        let iconWidth: CGFloat
        let font: Font
        let spacing: CGFloat

        static let compact = BarStyle(barHeight: 5, iconWidth: 16, font: .caption2, spacing: 6)
        static let expanded = BarStyle(barHeight: 10, iconWidth: 26, font: .body, spacing: 12)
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
        let todayWaterCount: Int
        let waterFraction: Double
        let stepsFraction: Double
        let waterTrailing: String
        let stepsTrailing: String
        let theme: SpeciesTheme
        let isCompleted: Bool
        let variantID: String?
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        let waterSegment = ProgressionBudgets.waterSegment(
            logCount: entry.snapshot.tankWaterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        // Credited: bounded to the tank's steps budget so the trailing label
        // can't read past its own denominator, exactly as the phone's bar does.
        let stepDelta = ProgressionBudgets.creditedStepDelta(
            stepDelta: entry.snapshot.currentLifetimeSteps - tank.tankStartStepsSnapshot,
            tankOrdinal: tank.tankOrdinal
        )
        let stage = tank.companionSpecies.growthStage(
            forWaterSegment: tank.displayedStageIndex(forWaterSegment: waterSegment)
        )
        let waterBudget = ProgressionBudgets.waterLogsBudget(forTankOrdinal: tank.tankOrdinal)
        let stepsBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal)
        return Metrics(
            species: tank.companionSpecies,
            stage: stage,
            nameText: tank.companionName.isEmpty
                ? tank.companionSpecies.displayNameText
                : Text(verbatim: tank.companionName),
            dayNumber: entry.snapshot.dayNumber,
            todayWaterCount: entry.snapshot.todayWaterCount,
            // Continuous, not segment-quantized: the widget's bars are plain
            // progress fills, so every log / step should move them. The segment
            // values above still drive the growth stage.
            waterFraction: ProgressionBudgets.waterFraction(
                logCount: entry.snapshot.tankWaterLogCount,
                tankOrdinal: tank.tankOrdinal
            ),
            stepsFraction: ProgressionBudgets.stepsFraction(
                stepDelta: stepDelta,
                tankOrdinal: tank.tankOrdinal
            ),
            waterTrailing: "\(entry.snapshot.tankWaterLogCount)/\(waterBudget)",
            stepsTrailing: "\(stepDelta.formatted(.number.notation(.compactName)))/\(stepsBudget.formatted(.number.notation(.compactName)))",
            theme: tank.companionSpecies.theme,
            isCompleted: tank.isCompleted,
            variantID: tank.variantID
        )
    }
}
