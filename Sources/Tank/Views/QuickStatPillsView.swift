import SharedUI
import SwiftUI

/// Two quick-stat pills surfaced in the top-right of the home tab. Each
/// pill is icon + count only — the inline label was dropped because
/// label-bearing pills next to the mood label overflowed the row on
/// standard-iPhone widths and SwiftUI compressed each pill's text into a
/// single-character-per-line vertical strip. The descriptive label (e.g.
/// "Creatures raised") remains as the button's accessibility label so
/// VoiceOver still announces what each count represents.
struct QuickStatPillsView: View {

    let creaturesRaised: Int
    let daysActive: Int
    let onCreaturesTap: () -> Void
    let onDaysTap: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            pill(
                count: creaturesRaised.formatted(),
                accessibilityKey: "Tank.Pill.CreaturesRaised",
                accessibilityID: AccessibilityID.Tank.creaturesPill,
                icon: "fish.fill",
                tint: .accentColor,
                onTap: onCreaturesTap
            )
            pill(
                count: daysActive.formatted(),
                accessibilityKey: "Tank.Pill.DaysActive",
                accessibilityID: AccessibilityID.Tank.daysPill,
                icon: "calendar",
                tint: .orange,
                onTap: onDaysTap
            )
        }
    }

    private func pill(
        count: String,
        accessibilityKey: LocalizedStringKey,
        accessibilityID: String,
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
        .accessibilityIdentifier(accessibilityID)
    }
}
