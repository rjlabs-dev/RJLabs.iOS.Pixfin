import SwiftUI

/// Five-segment progress bar shared by both the water and steps bars.
///
/// Segments are independent rounded rectangles; filled segments use the
/// caller's `tint`. Empty segments use a subtle background so the user can
/// always see the total budget. No animation — segment fills update with the
/// underlying state, snap-style.
struct SegmentedBarView: View {

    let filledSegments: Int   // 0...5
    let totalSegments: Int    // 5
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<totalSegments, id: \.self) { index in
                segment(filled: index < filledSegments)
            }
        }
        .frame(height: 14)
    }

    private func segment(filled: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(Color.secondary.opacity(0.18)))
            .frame(maxWidth: .infinity)
    }
}

/// Labelled water bar — icon, count, segmented bar.
struct WaterBarView: View {

    let segment: Int
    let logCount: Int
    let logBudget: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.title3)
                .foregroundStyle(Color.blue)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tank.Bar.Water.Label", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(logCount) / \(logBudget)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                SegmentedBarView(
                    filledSegments: segment,
                    totalSegments: 5,
                    tint: .blue
                )
            }
        }
    }
}

/// Labelled steps bar — icon, delta, segmented bar.
struct StepsBarView: View {

    let segment: Int
    let stepDelta: Int
    let stepBudget: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.title3)
                .foregroundStyle(Color.green)
                .symbolRenderingMode(.hierarchical)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tank.Bar.Steps.Label", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(stepDelta.formatted()) / \(stepBudget.formatted())")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                SegmentedBarView(
                    filledSegments: segment,
                    totalSegments: 5,
                    tint: .green
                )
            }
        }
    }
}
