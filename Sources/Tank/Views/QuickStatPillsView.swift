import SwiftUI

/// Three quick-stat pills surfaced in the top-right of the home tab. Each tap
/// dispatches a distinct action so analytics + navigation routing live in
/// `TankFeature`. The decor and days pills currently route to TODO no-ops or
/// the local DecorStore stub — full destinations land later.
struct QuickStatPillsView: View {

    let creaturesRaised: Int
    let decorUnlocked: Int   // -1 for "—" (DecorStore catalog not built yet)
    let daysActive: Int
    let onCreaturesTap: () -> Void
    let onDecorTap: () -> Void
    let onDaysTap: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            pill(
                count: creaturesRaised.formatted(),
                labelKey: "Tank.Pill.CreaturesRaised",
                icon: "fish.fill",
                tint: .accentColor,
                onTap: onCreaturesTap
            )
            pill(
                count: decorUnlocked >= 0 ? decorUnlocked.formatted() : "—",
                labelKey: "Tank.Pill.DecorUnlocked",
                icon: "square.grid.3x1.below.line.grid.1x2",
                tint: .purple,
                onTap: onDecorTap
            )
            pill(
                count: daysActive.formatted(),
                labelKey: "Tank.Pill.DaysActive",
                icon: "calendar",
                tint: .orange,
                onTap: onDaysTap
            )
        }
    }

    private func pill(
        count: String,
        labelKey: LocalizedStringKey,
        icon: String,
        tint: Color,
        onTap: @escaping () -> Void
    ) -> some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 0) {
                    Text(count)
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(labelKey, bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                Capsule(style: .continuous)
                    .fill(.regularMaterial)
            }
        }
        .buttonStyle(.plain)
    }
}
