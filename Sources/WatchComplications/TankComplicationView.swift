import Models
import Progression
import SharedUI
import SwiftUI
import WidgetKit

/// Renders the tank complication for whichever accessory family the watch face
/// asks for. Complications are system-tinted (a full-colour creature sprite
/// would desaturate to a silhouette), so this leans on text + gauges, which
/// read well under the tint.
///
/// The three families are SharedUI's `TankAccessory` views, which the Lock
/// Screen's widgets draw too, so the wrist and the phone say today's walk one
/// way: the ring is today's walk, the rectangular family adds it under the
/// tank's bar, and the inline line says today's count.
struct TankComplicationView: View {

    @Environment(\.widgetFamily) private var family

    let entry: TankComplicationEntry

    var body: some View {
        content(for: family)
    }

    /// Family-specific content, taking the family explicitly so snapshot tests
    /// can render a given accessory family directly — the `\.widgetFamily`
    /// environment value is read-only, so it can't be injected via
    /// `.environment(_:_:)`.
    @ViewBuilder
    func content(for family: WidgetFamily) -> some View {
        switch family {
        case .accessoryCircular:    circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:      inline
        default:                    circular
        }
    }

    // MARK: Families

    /// Today's walk while the tank has one to draw, a check once the goal is met,
    /// and the tank's steps otherwise - an empty ring with no tank at all.
    private var circular: some View {
        TankAccessory.Ring(walk: metrics?.walk, tankFraction: metrics?.stepsFraction ?? 0)
    }

    /// The name and the day, the tank's bar, and today's walk under it.
    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            TankAccessory.Rectangular(
                name: metrics.nameText,
                day: Text("Complication.Day \(metrics.dayNumber)", bundle: .module),
                tankFraction: metrics.stepsFraction,
                walk: metrics.walk
            )
        } else {
            emptyLabel
        }
    }

    /// Today's count against the goal, or how far the tank has been walked
    /// without a walk to draw.
    @ViewBuilder
    private var inline: some View {
        if let metrics {
            TankAccessory.Inline(tankFraction: metrics.stepsFraction, walk: metrics.walk)
        } else {
            emptyLabel
        }
    }

    private var emptyLabel: some View {
        Label {
            Text("Complication.Empty", bundle: .module)
        } icon: {
            Image(systemName: "fish")
        }
    }

    // MARK: Derived metrics

    private struct Metrics {
        /// A `Text`, not a `String`: an unnamed creature falls back to its
        /// species name, and resolving that eagerly reads the process language
        /// instead of the environment locale.
        let nameText: Text
        let dayNumber: Int
        let stepsFraction: Double
        /// Today's walk, or `nil` for a family to draw exactly what it drew before
        /// there was one: a completed tank, and a running one whose phone has not
        /// read a walk (no step access, or a fresh install before its first read).
        let walk: DailyWalk?
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        return Metrics(
            nameText: tank.companionName.isEmpty
                ? tank.companionSpecies.displayNameText
                : Text(verbatim: tank.companionName),
            dayNumber: entry.snapshot.dayNumber,
            // A continuous fill - the gauge and bar move on every walk instead
            // of only at whole-segment milestones.
            stepsFraction: ProgressionBudgets.stepsFraction(
                stepDelta: entry.snapshot.tankStepDelta,
                tankOrdinal: tank.tankOrdinal
            ),
            // Already carried onto this entry's day by the provider, so drawn as
            // it is, as the day counter is.
            walk: entry.snapshot.dailyWalk
        )
    }
}
