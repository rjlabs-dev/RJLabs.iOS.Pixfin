import Models
import SwiftUI

/// Average water logs split by whether a day hit the step goal — the data
/// behind the Steps & water card. Per-group day counts let the view tell
/// "no active days yet" apart from "active days, no water logged".
public struct StepsWaterComparison: Hashable, Sendable {
    public let activeAverage: Double
    public let quietAverage: Double
    public let activeDayCount: Int
    public let quietDayCount: Int

    public init(activeAverage: Double, quietAverage: Double, activeDayCount: Int, quietDayCount: Int) {
        self.activeAverage = activeAverage
        self.quietAverage = quietAverage
        self.activeDayCount = activeDayCount
        self.quietDayCount = quietDayCount
    }

    public static let empty = StepsWaterComparison(
        activeAverage: 0, quietAverage: 0, activeDayCount: 0, quietDayCount: 0
    )

    /// Both groups need at least one day for the comparison to mean anything.
    public var hasComparison: Bool { activeDayCount > 0 && quietDayCount > 0 }
}

/// The premium "Steps & water" card body: a plain-language verdict headline,
/// then the two figures behind it — average water on active days (hit the step
/// goal) vs quieter days. Pure view. Because "active" is a step threshold the
/// card needs step access, so denied steps show the Connect prompt; a missing
/// group (no active *or* no quiet days yet) shows a "need more days" state.
struct StepsWaterView: View {

    let comparison: StepsWaterComparison
    let stepsDenied: Bool
    let onConnectHealth: () -> Void

    var body: some View {
        if stepsDenied {
            ConnectAppleHealthPrompt(onConnect: onConnectHealth)
        } else if !comparison.hasComparison {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 16) {
                verdict
                HStack(spacing: 12) {
                    tile(
                        title: "Stats.StepsWater.ActiveDays",
                        detail: "Stats.StepsWater.ActiveDays.Detail",
                        average: comparison.activeAverage
                    )
                    tile(
                        title: "Stats.StepsWater.QuietDays",
                        detail: "Stats.StepsWater.QuietDays.Detail",
                        average: comparison.quietAverage
                    )
                }
                Text("Stats.StepsWater.LogsCaption", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The takeaway, as the card's headline — the whole point of the card, so
    /// it leads rather than sitting under the numbers.
    private var verdict: some View {
        Text(Self.verdictKey(comparison), bundle: .module)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// One side of the comparison: the group name, the step range that defines
    /// it, and its average water logs.
    ///
    /// Both labels are `fixedSize`d vertically because the two tiles share an
    /// `HStack` at `maxWidth: .infinity`, so each gets half the width and its
    /// height is proposed ambiguously. Left to negotiate, the labels take that
    /// as a single line and tail-truncate rather than wrapping into the room
    /// below them — which is not a hypothetical: it cost German its last
    /// character ("Unter 10.000 Schritt…"), and clipped the *bold* group name
    /// in Spanish, French and Italian ("Giorni più tranq…"). The number below
    /// is short and monospaced, so it is left to size itself.
    private func tile(title: LocalizedStringKey, detail: LocalizedStringKey, average: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title, bundle: .module)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(detail, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(average.formatted(.number.precision(.fractionLength(1))))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.tertiarySystemBackground))
        )
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        Text("Stats.StepsWater.Empty", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 120)
    }

    /// Active vs quiet average → the verdict line. ±20% is the "meaningful"
    /// band; below it reads as steady. Both-zero (no water at all) is steady.
    static func verdictKey(_ comparison: StepsWaterComparison) -> LocalizedStringKey {
        guard comparison.activeAverage > 0 || comparison.quietAverage > 0 else {
            return "Stats.StepsWater.Verdict.Steady"
        }
        if comparison.activeAverage >= comparison.quietAverage * 1.2 {
            return "Stats.StepsWater.Verdict.More"
        }
        if comparison.activeAverage <= comparison.quietAverage * 0.8 {
            return "Stats.StepsWater.Verdict.Less"
        }
        return "Stats.StepsWater.Verdict.Steady"
    }
}
