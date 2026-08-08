import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI
import WidgetKit

/// Renders the home-screen tank widget for whichever family the system asks
/// for. System families (small/medium/large) draw the creature sprite over the
/// theme gradient with progress bars + a "Day N · stage" caption; accessory
/// families (lock-screen) lean on gauges + text, which survive the system
/// monochrome tint (a full-colour sprite would desaturate to a silhouette).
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
        case .accessoryCircular:    circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:      inline
        default:                    small
        }
    }

    /// Full-bleed widget background: the theme gradient behind system families
    /// (a neutral fill when there's no tank), clear behind accessory families
    /// (the lock screen shows through).
    @ViewBuilder
    func widgetBackground(for family: WidgetFamily) -> some View {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge:
            if let metrics {
                LinearGradient(
                    colors: metrics.theme.galleryGradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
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
                    metrics.nameText
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("Widget.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                        .opacity(0.85)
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
            emptySystem
        }
    }

    @ViewBuilder
    private var medium: some View {
        if let metrics {
            HStack(spacing: 14) {
                sprite(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 8) {
                    metrics.nameText
                        .font(.headline)
                        .lineLimit(1)
                    caption(metrics)
                        .font(.caption)
                        .opacity(0.85)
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
            emptySystem
        }
    }

    @ViewBuilder
    private var large: some View {
        if let metrics {
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    metrics.nameText
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                    caption(metrics)
                        .font(.subheadline)
                        .opacity(0.85)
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
            emptySystem
        }
    }

    private var emptySystem: some View {
        VStack(spacing: 10) {
            Image(systemName: "fish")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Widget.Empty", bundle: .module)
                .font(.callout)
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
                    metrics.nameText
                        .font(.headline)
                        .lineLimit(1)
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
    @ViewBuilder
    private func sprite(_ metrics: Metrics) -> some View {
        if let art = metrics.species.image(.stage(metrics.stage)) {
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

    /// Thin unlabelled progress capsule for the small family.
    private func miniBar(_ value: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 5)
    }

    /// Icon + capsule + trailing count, for the medium/large families.
    private func labelledBar(icon: String, value: Double, trailing: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2)
                .frame(width: 16)
            miniBar(value, tint: tint)
            Text(verbatim: trailing)
                .font(.caption2.monospacedDigit())
                .opacity(0.85)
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
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        let waterSegment = ProgressionBudgets.waterSegment(
            logCount: entry.snapshot.tankWaterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        let stepDelta = max(0, entry.snapshot.currentLifetimeSteps - tank.tankStartStepsSnapshot)
        let stage = tank.companionSpecies.growthStage(forWaterSegment: waterSegment)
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
            isCompleted: tank.isCompleted
        )
    }
}
