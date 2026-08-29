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
///
/// **A pill's width is exactly its capsule's width**, pinned rather than derived,
/// so the row is a plain `HStack` and the gap between two pills is the gap
/// between two capsules. Two shapes: a count-bearing capsule (Water, Days) is a
/// wide pill of a single fixed width; a count-less one (Sound, Share) is a circle
/// — a `Capsule` at equal width and height.
///
/// Letting anything else set that width was two separate bugs. A **caption**
/// allowed to size its pill put every capsule at a different interval (caption
/// lengths vary by several times across the catalog — "Água" against "Sonido
/// desactivado") and left the day-counter line beside the row too narrow to hold
/// a single word. A **capsule** allowed to size itself did the same thing more
/// subtly: the two-digit day count made one capsule wider than the rest, and once
/// each is centered in an equal slot that difference reappears as slack in the
/// gaps — one side of some, both sides of others.
///
/// So nothing inside a pill changes its width: a caption too wide for its capsule
/// overhangs by up to half a gap on each side, a caption too long for that wraps
/// and then scales down, and a count too wide for its capsule scales down.
struct QuickStatPillsView: View {

    let daysActive: Int
    let onDaysTap: () -> Void

    /// Today's water-log count for the optional leading "Today's hydration"
    /// pill; tapping it opens the water-log sheet. `nil` on the completed
    /// screen (no hydration logging there) so only the Days-active pill shows.
    var hydrationCount: Int? = nil
    var onHydrationTap: (() -> Void)? = nil

    /// Optional "Sound" toggle pill — mutes / unmutes the ambient soundscape.
    /// Count-less; its icon (speaker wave vs slash) and tint flip with state,
    /// while the caption stays the plain "Sound" and only the VoiceOver label
    /// spells the state out. Rightmost on the active screen; second (before
    /// Share) on the completed screen. Declared before `onShareTap` so both
    /// screens' call-site argument order is valid.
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

    // Vertical inset around the capsule's content. Also half of what separates
    // the capsule height from the content height, which is what makes the
    // count-less pills come out round — see `pillHeight`.
    private let pillVerticalPadding: CGFloat = 8

    // Horizontal inset around the capsule's content, and the icon-to-count gap.
    // Named rather than inline because `capsuleWidth` computes against them — an
    // inline literal here and a different one there is how the count ends up
    // clipped by a few points.
    private let pillHorizontalPadding: CGFloat = 8
    private let pillIconSpacing: CGFloat = 6

    // Every capsule is exactly this tall, and a count-less one is exactly this
    // *wide* too — a `Capsule` at equal width and height is a circle, which is
    // what the Sound and Share pills are.
    private var pillHeight: CGFloat { pillContentHeight + 2 * pillVerticalPadding }

    // BASE width of a capsule that carries a count (Water, Days active) — a floor,
    // not a cap. It holds the calendar icon beside a two-digit day count; a longer
    // count widens the capsule rather than shrinking to fit, because a day counter
    // is open-ended and "132" rendered as "1…" is worse than a wider pill.
    //
    // Widening is safe for the row's rhythm even though an earlier version's
    // variable widths were not: that version equalized pills in a custom Layout
    // and centred each capsule in its cell, so a wider capsule came back as slack
    // in the gaps. The row is a plain HStack now (see `body`), so two capsules sit
    // `pillSpacing` apart whatever their widths.
    @ScaledMetric(relativeTo: .subheadline) private var pillWidth: CGFloat = 62

    // Pinned width for the capsule's icon, so the count's share of the capsule
    // doesn't depend on which symbol sits beside it. Without this the pill's own
    // geometry leaked from the symbol: `calendar` measures 20pt against
    // `drop.fill`'s 14pt at this size, so the Days pill silently gave its count
    // 6pt less than the Water pill and truncated first. 20pt is the widest icon
    // used on a count pill; `.frame` centres rather than clips, so a wider glyph
    // on some future pill just draws into the padding.
    @ScaledMetric(relativeTo: .subheadline) private var pillIconWidth: CGFloat = 20

    // Advance of one digit in the count's font. The count is monospacedDigit, so
    // its width is exactly predictable from its length — which is what lets the
    // capsule size itself up front, in the same pinned-width style as everything
    // else here, instead of negotiating with the layout system at render time.
    @ScaledMetric(relativeTo: .subheadline) private var pillDigitWidth: CGFloat = 10

    // Gap between neighbouring pills. Constant — the row never trades it away
    // for width. Anything that doesn't fit is the caller's problem to solve by
    // giving the row a line of its own, which is what the tank's top row does.
    private let pillSpacing: CGFloat = 16

    var body: some View {
        // Group the pills' glass in one container so the system samples and
        // renders them together (the recommended pattern for several nearby
        // Liquid Glass shapes). No `spacing:` argument — that keeps the pills as
        // distinct capsules rather than letting them morph into one blob.
        GlassEffectContainer {
            // A plain row is enough because each pill is exactly as wide as its
            // own capsule (see `pill`), so the spacing between two pills *is* the
            // spacing between two capsules. An earlier version equalized the
            // widths here instead, in a custom Layout, which equalized the cells
            // but not the capsules inside them — and it's the capsules a reader
            // measures the gaps between.
            HStack(alignment: .top, spacing: pillSpacing) {
                if let hydrationCount, let onHydrationTap {
                    // Caption is "Today", not "Water": this pill counts TODAY's logs while the
                    // bar below it counts the tank's, and labelling both "Water" left two
                    // different water numbers on one screen with the same name. The drop icon
                    // already says water, so the caption is free to say WHICH number.
                    //
                    // VoiceOver gets the fuller string instead, for the same reason the sound
                    // toggle does: the icon carries half the meaning on screen and none of it
                    // aloud, so a spoken "Today, 2" would drop the water entirely.
                    pill(
                        count: hydrationCount.formatted(),
                        labelKey: "Tank.Pill.Water",
                        accessibilityLabelKey: "Tank.Pill.WaterAccessibility",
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
                // Icon and tint flip with state (speaker-wave / vibrant when on,
                // speaker-slash / muted when off); the caption stays the plain
                // "Sound". A state-bearing caption is the longest in the row in
                // every locale ("Sonido desactivado"), and this pill is a circle
                // — the narrowest capsule there is — so the caption overhung far
                // enough to crowd its neighbour. The state isn't lost: the icon
                // and tint carry it visually, and the VoiceOver label below
                // carries it for anyone who can't see them.
                if let soundEnabled, let onSoundTap {
                    pill(
                        count: nil,
                        labelKey: "Tank.Pill.Sound",
                        accessibilityLabelKey: soundEnabled
                            ? "Tank.Pill.SoundOn"
                            : "Tank.Pill.SoundOff",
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

    /// - Parameter accessibilityLabelKey: overrides the visible caption as the
    ///   VoiceOver label. Only the sound pill needs it: its caption is
    ///   state-neutral because the icon and tint show the state, which VoiceOver
    ///   can't read, so its label says the state in words instead.
    private func pill(
        count: String?,
        labelKey: LocalizedStringKey,
        accessibilityLabelKey: LocalizedStringKey? = nil,
        accessibilityID: String,
        icon: String,
        tint: Color,
        onTap: @escaping () -> Void
    ) -> some View {
        // A count-bearing capsule is a wide pill; a count-less one (Sound, Share)
        // is a circle. The pill takes its capsule's width exactly, which is what
        // keeps the row's spacing honest: pills sit `pillSpacing` apart, so their
        // *capsules* do too, whichever shape each one is.
        // Grouping separators are narrower than digits in a monospaced face, so
        // measuring every character at a digit's advance errs wide — which is the
        // right direction to err.
        let countWidth = CGFloat(count?.count ?? 0) * pillDigitWidth
        let contentWidth = 2 * pillHorizontalPadding + pillIconWidth + pillIconSpacing + countWidth
        let capsuleWidth = count == nil ? pillHeight : max(pillWidth, contentWidth)
        // The caption may be wider than the capsule it labels — "Sound off" under
        // a circle — so it gets its own width and overhangs, rather than widening
        // the pill and pushing the capsules apart. Half a gap on each side is the
        // most it can take without reaching into its neighbour.
        let captionWidth = capsuleWidth + pillSpacing

        return Button(action: onTap) {
            VStack(spacing: 4) {
                HStack(spacing: pillIconSpacing) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        // Pinned so the count's budget is the same on every pill,
                        // whatever symbol this is.
                        .frame(width: pillIconWidth)
                    // Stat pills carry a count; the Share action pill is
                    // icon-only (no number), just a glass capsule + caption.
                    if let count {
                        Text(count)
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            // White over the live glass/water, adaptive over the
                            // opaque fallback (Reduce Transparency / snapshots).
                            .sceneOverlayForegroundStyle()
                            .lineLimit(1)
                            // Backstop only — the capsule is now sized to fit this
                            // count exactly, so this should never engage. It stays
                            // because a wrong-by-a-few-points estimate degrading to
                            // slightly small text beats it degrading to "1…".
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(height: pillContentHeight)
                .padding(.horizontal, pillHorizontalPadding)
                .padding(.vertical, pillVerticalPadding)
                // An exact width, never a floor. A floor looks equivalent and
                // isn't: the two-digit day count outgrows it, so that capsule
                // ends up wider than its neighbours, and if the row then centers
                // each capsule in an equal slot the difference comes back as
                // slack in the gaps — one side of some, both sides of others,
                // which is why the Sound-to-Share gap read as visibly wider than
                // the rest. Pinning the width is what makes the gaps equal.
                .frame(width: capsuleWidth)
                // Clear Liquid Glass capsule (iOS 26) — high transparency so the
                // tank water reads through it, matching the water FAB; the top
                // scrim keeps the count legible. `.interactive()` gives each pill
                // the press-reactive glass response since it's a Button.
                .glassSurface(in: Capsule(), interactive: true, clear: true)
                Text(labelKey, bundle: .module)
                    .font(.caption2)
                    .sceneOverlayForegroundStyle(secondary: true)
                    // Bounded, because a caption allowed to size itself sizes its
                    // pill with it, and the captions vary by several times across
                    // the catalog ("Água" against "Sonido desactivado") — that is
                    // what put the capsules at uneven intervals to begin with, and
                    // starved the day-counter line beside the row.
                    .frame(width: captionWidth)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    // Both kinds of caption use that second line: a phrase wraps
                    // on its space, and a single long word with nowhere to break is
                    // hyphenated across it - pt-BR's "Compartilhar" sets as
                    // "Comparti-lhar" under the Share pill, App Store screenshots
                    // included. That break is accepted rather than merely tolerated:
                    // `.lineLimit(1)` would send the word to the scale floor and set
                    // it on one line at about 0.8 instead, which was tried on device
                    // and reads worse under a circle than the break does. So the
                    // floor here is a backstop under both paths, for whatever still
                    // doesn't fit in two lines. Shrinking a caption beats trimming it.
                    .minimumScaleFactor(0.7)
            }
            // The pill reports the capsule's width, not the caption's: a caption
            // wider than its capsule overhangs by up to half a gap on each side
            // instead of pushing the capsules apart.
            .frame(width: capsuleWidth)
            // Whole pill (capsule + caption) is tappable — the glass capsule
            // provides no hit region, so without this only the icon/count/caption
            // glyphs registered taps, leaving dead zones in the capsule padding.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilityLabelKey ?? labelKey, bundle: .module))
        // Count-less action pills (Share) expose no value — label only.
        .accessibilityValue(Text(verbatim: count ?? ""))
        .accessibilityIdentifier(accessibilityID)
    }
}
