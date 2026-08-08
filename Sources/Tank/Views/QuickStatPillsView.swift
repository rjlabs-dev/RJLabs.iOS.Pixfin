import SharedUI
import SwiftUI

/// Quick-stat pills in the top-right of the tank screens. Each is an
/// icon (+ optional count) capsule with a short caption beneath it
/// ("Today's hydration" / "Days active" / "Share") so its meaning is clear at
/// a glance — an icon alone reads as ambiguous.
///
/// "Days active" is always shown; two pills are optional so one component
/// serves both tank screens: the leading "Today's hydration" pill (today's
/// water-log count — active screen only) and a trailing "Share" action pill
/// (completed screen only; no count, just the share icon + caption). An
/// optional pill renders only when its closure is non-nil.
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

    let daysActive: Int
    let onDaysTap: () -> Void

    /// Today's water-log count for the optional leading "Today's hydration"
    /// pill; tapping it opens the water-log sheet. `nil` on the completed
    /// screen (no hydration logging there) so only the Days-active pill shows.
    var hydrationCount: Int? = nil
    var onHydrationTap: (() -> Void)? = nil

    /// Optional "Sound" toggle pill — mutes / unmutes the ambient soundscape.
    /// Count-less; its icon (speaker wave vs slash), caption ("Sound on" /
    /// "Sound off"), and tint all flip with state. Rightmost on the active
    /// screen; second (before Share) on the completed screen. Declared before
    /// `onShareTap` so both screens' call-site argument order is valid.
    var soundEnabled: Bool? = nil
    var onSoundTap: (() -> Void)? = nil

    /// Optional trailing "Share" action pill — shares the day-N progress card
    /// on the active screen and the matured-creature portrait on the completed
    /// one. Count-less (just the share icon + caption), rendered through the
    /// same pill style as the stat pills so it matches them exactly.
    var onShareTap: (() -> Void)? = nil

    /// Accessibility id for the Share pill. Defaults to the completion id;
    /// the active screen passes its own so a UI test can tell the two share
    /// surfaces apart.
    var shareAccessibilityID: String = AccessibilityID.Tank.shareCompletion

    // Pins the capsules to one content height. The icons ("drop.fill" vs
    // "calendar") render at different intrinsic heights at the same font,
    // so without this the calendar capsule is taller than the drop one and,
    // because each pill is a VStack of [capsule, caption], the taller capsule
    // pushes its caption down and the two titles no longer share a baseline.
    // Fixing the content height makes the capsules equal-height and lands both
    // captions on the same baseline. `.frame(height:)` never clips, so a glyph
    // taller than this just draws symmetrically into the padding. Scales with
    // Dynamic Type via @ScaledMetric.
    @ScaledMetric(relativeTo: .subheadline) private var pillContentHeight: CGFloat = 22

    var body: some View {
        // Group the pills' glass in one container so the system samples and
        // renders them together (the recommended pattern for several nearby
        // Liquid Glass shapes). No `spacing:` argument — that keeps the pills as
        // distinct capsules rather than letting them morph into one blob.
        GlassEffectContainer {
            HStack(alignment: .top, spacing: 14) {
                if let hydrationCount, let onHydrationTap {
                    pill(
                        count: hydrationCount.formatted(),
                        labelKey: "Tank.Pill.Water",
                        accessibilityID: AccessibilityID.Tank.todaysHydration,
                        icon: "drop.fill",
                        tint: .blue,
                        onTap: onHydrationTap
                    )
                }
                pill(
                    count: daysActive.formatted(),
                    labelKey: "Tank.Pill.DaysActive",
                    accessibilityID: AccessibilityID.Tank.daysPill,
                    icon: "calendar",
                    tint: .orange,
                    onTap: onDaysTap
                )
                // Sound toggle — sits before Share on both screens: third on the
                // active row (Water · Days · Sound · Share) and second on the
                // completed one (Days · Sound · Share), which drops Water.
                // Icon + caption + tint all flip with state: speaker-wave /
                // "Sound on" / vibrant when on, speaker-slash / "Sound off" /
                // muted when off.
                if let soundEnabled, let onSoundTap {
                    pill(
                        count: nil,
                        labelKey: soundEnabled ? "Tank.Pill.SoundOn" : "Tank.Pill.SoundOff",
                        accessibilityID: AccessibilityID.Tank.soundToggle,
                        icon: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                        tint: soundEnabled ? .indigo : .secondary,
                        onTap: onSoundTap
                    )
                }
                if let onShareTap {
                    pill(
                        count: nil,
                        labelKey: "Tank.Completion.CTA.Share",
                        accessibilityID: shareAccessibilityID,
                        icon: "square.and.arrow.up",
                        tint: .accentColor,
                        onTap: onShareTap
                    )
                }
            }
        }
    }

    private func pill(
        count: String?,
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
                    // Stat pills carry a count; the Share action pill is
                    // icon-only (no number), just a glass capsule + caption.
                    if let count {
                        Text(count)
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            // White over the live glass/water, adaptive over the
                            // opaque fallback (Reduce Transparency / snapshots).
                            .sceneOverlayForegroundStyle()
                            .lineLimit(1)
                    }
                }
                .frame(height: pillContentHeight)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                // Clear Liquid Glass capsule (iOS 26) — high transparency so the
                // tank water reads through it, matching the water FAB; the top
                // scrim keeps the count legible. `.interactive()` gives each pill
                // the press-reactive glass response since it's a Button.
                .glassSurface(in: Capsule(), interactive: true, clear: true)
                Text(labelKey, bundle: .module)
                    .font(.caption2)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .lineLimit(1)
            }
            // Whole pill (capsule + caption) is tappable — the glass capsule
            // provides no hit region, so without this only the icon/count/caption
            // glyphs registered taps, leaving dead zones in the capsule padding.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Lock each pill to its natural width — without this a tight parent
        // row can compress the capsule and collapse the count Text into a
        // single-character-per-line vertical strip.
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(labelKey, bundle: .module))
        // Count-less action pills (Share) expose no value — label only.
        .accessibilityValue(Text(verbatim: count ?? ""))
        .accessibilityIdentifier(accessibilityID)
    }
}
