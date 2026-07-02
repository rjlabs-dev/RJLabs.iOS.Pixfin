import SharedUI
import SwiftUI

/// Two quick-stat pills in the top-right of the home tab. Each is an
/// icon + count capsule with a short caption beneath it ("Creatures raised"
/// / "Days active") so the number's meaning is clear at a glance — an
/// icon + count alone read as ambiguous (a date? a streak?).
///
/// The caption sits *below* the capsule rather than inline: an earlier
/// inline-label version widened the pills enough that a tight parent row
/// compressed the count Text into a single-character-per-line vertical
/// strip on narrow iPhones. A caption on its own line keeps each capsule at
/// its natural narrow width while still labeling it, and the pills already
/// live on their own right-aligned row (above the mood label), so the extra
/// caption width never competes with the mood string. The caption doubles
/// as the button's accessibility label.
struct QuickStatPillsView: View {

    let creaturesRaised: Int
    let daysActive: Int
    let onCreaturesTap: () -> Void
    let onDaysTap: () -> Void

    // Pins both capsules to one content height. The two icons ("fish.fill"
    // vs "calendar") render at different intrinsic heights at the same font,
    // so without this the calendar capsule is taller than the fish one and,
    // because each pill is a VStack of [capsule, caption], the taller capsule
    // pushes its caption down and the two titles no longer share a baseline.
    // Fixing the content height makes the capsules equal-height and lands both
    // captions on the same baseline. `.frame(height:)` never clips, so a glyph
    // taller than this just draws symmetrically into the padding. Scales with
    // Dynamic Type via @ScaledMetric.
    @ScaledMetric(relativeTo: .subheadline) private var pillContentHeight: CGFloat = 22

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            pill(
                count: creaturesRaised.formatted(),
                labelKey: "Tank.Pill.CreaturesRaised",
                accessibilityID: AccessibilityID.Tank.creaturesPill,
                icon: "fish.fill",
                tint: .accentColor,
                onTap: onCreaturesTap
            )
            pill(
                count: daysActive.formatted(),
                labelKey: "Tank.Pill.DaysActive",
                accessibilityID: AccessibilityID.Tank.daysPill,
                icon: "calendar",
                tint: .orange,
                onTap: onDaysTap
            )
        }
    }

    private func pill(
        count: String,
        labelKey: LocalizedStringKey,
        accessibilityID: String,
        icon: String,
        tint: Color,
        onTap: @escaping () -> Void
    ) -> some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    Text(count)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .frame(height: pillContentHeight)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background {
                    Capsule(style: .continuous)
                        .fill(.regularMaterial)
                }
                Text(labelKey, bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        // Lock each pill to its natural width — without this a tight parent
        // row can compress the capsule and collapse the count Text into a
        // single-character-per-line vertical strip.
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(labelKey, bundle: .module))
        .accessibilityValue(Text(verbatim: count))
        .accessibilityIdentifier(accessibilityID)
    }
}
