import SwiftUI

/// Three quick-stat pills surfaced in the top-right of the home tab. Each
/// pill is icon + count only — the inline label was dropped because three
/// label-bearing pills next to the mood label overflowed the row on
/// standard-iPhone widths and SwiftUI compressed each pill's text into a
/// single-character-per-line vertical strip. The descriptive label (e.g.
/// "Creatures raised") remains as the button's accessibility label so
/// VoiceOver still announces what each count represents.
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
                accessibilityKey: "Tank.Pill.CreaturesRaised",
                icon: "fish.fill",
                tint: .accentColor,
                onTap: onCreaturesTap
            )
            pill(
                count: decorUnlocked >= 0 ? decorUnlocked.formatted() : "—",
                accessibilityKey: "Tank.Pill.DecorUnlocked",
                icon: "square.grid.3x1.below.line.grid.1x2",
                tint: .purple,
                onTap: onDecorTap
            )
            pill(
                count: daysActive.formatted(),
                accessibilityKey: "Tank.Pill.DaysActive",
                icon: "calendar",
                tint: .orange,
                onTap: onDaysTap
            )
        }
    }

    private func pill(
        count: String,
        accessibilityKey: LocalizedStringKey,
        icon: String,
        tint: Color,
        onTap: @escaping () -> Void
    ) -> some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(count)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                Capsule(style: .continuous)
                    .fill(.regularMaterial)
            }
        }
        .buttonStyle(.plain)
        // Lock each pill to its natural width — without this the parent
        // HStack can compress pills when its row is tight, which collapses
        // the count Text into a single-character-per-line vertical strip.
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilityKey, bundle: .module))
        .accessibilityValue(Text(verbatim: count))
    }
}
