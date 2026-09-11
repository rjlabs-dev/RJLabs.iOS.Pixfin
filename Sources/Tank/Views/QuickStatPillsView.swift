import SharedUI
import SwiftUI

/// Quick-stat pills in the top-right of the tank screens: a row of glass capsules,
/// each an icon and - on the two that report a number - a count beside it.
///
/// **There are no captions.** Every pill carried a word beneath it until the row
/// grew to five, at which point the labels stopped fitting: a caption's width
/// budget is its capsule plus one gap, which is 54 pt under a circle, and
/// "Reminders" measures 55.5 pt in English, 62.7 in Japanese, 69.8 in German and
/// 73.2 in Spanish (11 pt `.caption2`, measured). Widening the gap does not rescue
/// it - the widest gap a 375 pt iPhone can absorb leaves the row at 334 pt of 335
/// available and buys 62 pt, enough for English and for none of the other three;
/// Portuguese "Compartilhar" (68.0) was already wrapping under Share. **No spacing
/// fits every locale**, so the captions went instead of being fought for.
///
/// What that costs is smaller than it looks, because the two captions doing real
/// work are gone for a different reason. `Today` and `Days active` labelled their
/// *numbers* rather than their icons - which number of water, which count of days
/// - and both numbers have since been resolved at the source: the water pill's
/// count is the only bare number in the top row (the tank-cumulative one lives on
/// the bar below, under its own "Water" label), and the days count was dropped
/// from the Stats pill entirely, since the screen it opens leads with that figure.
/// The remaining three icons - bell, speaker, share - never needed a word.
///
/// **Every pill therefore carries an explicit accessibility label**, since there is
/// no visible text for VoiceOver to fall back on.
///
/// **A pill's width is exactly its capsule's width**, pinned rather than derived,
/// so the row is a plain `HStack` and the gap between two pills is the gap between
/// two capsules. Two shapes: a count-bearing capsule (Water, Reminders) is a wide
/// pill; a count-less one (Stats, Sound, Share, Premium) is a circle - a `Capsule`
/// at equal width and height.
///
/// **The row is five pills for a subscriber and six for everybody else**, the sixth
/// being the Premium crown. That asymmetry is deliberate and it is the *free* row
/// that pays for it - see `Layout` for what the extra circle costs the creature's
/// name, and why the cost lands almost entirely on names that free users cannot
/// have.
///
/// **The row is no longer alone on its line.** The active tank puts the creature's
/// name beside it, which is why `pillWidth` and `pillSpacing` are tighter than the
/// caption experiment above left them - each of those constants carries the
/// arithmetic. The pills still report one fixed width whatever they are offered;
/// what changed is the width, not the rule.
///
/// Letting a capsule size itself was a real defect once: the two-digit day count
/// made one capsule wider than the rest, and once each is centred in an equal slot
/// that difference reappears as slack in the gaps - one side of some, both sides of
/// others. **A count still widens its capsule**, which is safe now only because the
/// row is a plain `HStack` rather than the equal-slot custom `Layout` it used to be,
/// so two capsules sit one gap apart whatever their widths.
struct QuickStatPillsView: View {

    /// How the pills are arranged. The tank's top row picks this through a
    /// `ViewThatFits`: one row while the creature's name fits beside it, two when it
    /// does not.
    ///
    /// Two rows is not a smaller version of one row - it is a taller, narrower block
    /// (134 pt wide and 84 tall, against 258 and 38), which is the whole point. On the
    /// narrowest phone that hands the text column 191 pt instead of 67, and the height
    /// it costs is height the text column then gets for free: a day-counter line that
    /// wraps at 191 pt still fits inside the 84 pt the pills already occupy.
    ///
    /// **With the Premium pill those numbers are 182 and 84, against 306 and 38**, so
    /// a free user's text column is 143 pt rather than 191 and the single-row branch
    /// is reachable only on an iPad or a wide phone with a short name. The block gets
    /// no taller - a fourth circle joins the action row rather than starting a third -
    /// so the whole cost is the 48 pt of width.
    ///
    /// **That cost lands where it does least damage, and not by luck.** 143 pt is
    /// about 15 characters of `.headline`, and the pill is shown only to users
    /// without premium - who can only have raised a Freshwater species, so the
    /// default names it has to hold are `Goldfish`, `Betta` and `Guppy`. The names
    /// that truncate at 143 pt (`Peacock mantis shrimp`, `Japanese giant salamander`)
    /// belong to paid species, whose owners never see this pill. The exceptions are
    /// real but bounded: a lapsed subscriber finishing a premium tank, and anyone who
    /// types a long name themselves. Both truncate; neither breaks.
    enum Layout {
        case singleRow
        case twoRows
    }

    var layout: Layout = .singleRow

    /// Opens the Stats screen. Count-less: the "Days active" number it used to show
    /// moved into that screen, which leads with it - a figure printed twice, once
    /// with room to say what it is and once without, is worth keeping only in the
    /// place that can explain it. It also sat two inches from the day-counter line
    /// ("Day 1 · Fry") showing the same digit on day one, which is exactly the
    /// wrong thing for two different facts to do.
    let onStatsTap: () -> Void

    /// Today's water-log count for the optional leading Water pill; tapping it opens
    /// the water-log sheet. `nil` on the completed screen (no hydration logging
    /// there), which is the gate that keeps both water pills off it.
    var hydrationCount: Int? = nil
    var onHydrationTap: (() -> Void)? = nil

    /// Number of *enabled* water reminders, on the optional Reminders pill; tapping
    /// it opens the reminders schedule. Enabled rather than total, because a
    /// switched-off reminder does not remind you - and zero is shown rather than
    /// hidden, since "you have none" is the state this pill most needs to report.
    ///
    /// It sits beside Water, which is both semantically right (the bell belongs to
    /// the drop, not to the speaker) and now free: carrying a count makes it a wide
    /// capsule, so the row keeps its two-wide-then-circles rhythm instead of
    /// trading it for the adjacency.
    ///
    /// Active screen only, on the same gate as Water - a completed tank takes no
    /// more logs, so nothing on it is worth a reminder.
    var reminderCount: Int? = nil
    var onRemindersTap: (() -> Void)? = nil

    /// Optional Sound toggle - mutes / unmutes the ambient soundscape. Its icon
    /// (speaker wave vs slash) and tint flip with state, and since the pills carry
    /// no captions the VoiceOver label is the only place that state is spelled out.
    /// Declared before `onShareTap` so both screens' call-site argument order is valid.
    var soundEnabled: Bool? = nil
    var onSoundTap: (() -> Void)? = nil

    /// Optional trailing Share action - shares the day-N progress card on the active
    /// screen and the matured-creature portrait on the completed one.
    var onShareTap: (() -> Void)? = nil

    /// Optional trailing Premium pill - a crown circle opening the paywall.
    /// Free users only; passing `nil` is how a subscriber gets today's row exactly.
    ///
    /// **Trailing, after Share**, which is the one position that costs nothing to
    /// anybody. The row already reads counts-then-actions, and a purchase is the
    /// outward-most action there is - but the deciding reason is the transition:
    /// inserted mid-row, the pills visibly reshuffle the moment somebody
    /// subscribes, where at the end subscribing just drops the last one and every
    /// other pill stays where that user last saw it.
    var onPremiumTap: (() -> Void)? = nil

    /// Accessibility id for the Share pill. Defaults to the completion id; the active
    /// screen passes its own so a UI test can tell the two share surfaces apart.
    var shareAccessibilityID: String = AccessibilityID.Tank.shareCompletion

    // Pins the capsules to one content height. The icons render at different
    // intrinsic heights at the same font ("chart.bar.fill" against "drop.fill"), so
    // without this the capsules come out unequal - and an unequal capsule is not
    // just untidy here, it is a circle that isn't round: a count-less pill takes
    // this height as its width too. `.frame(height:)` never clips, so a glyph taller
    // than this draws symmetrically into the padding. Scales with Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var pillContentHeight: CGFloat = 22

    // Vertical inset around the capsule's content. Also half of what separates the
    // capsule height from the content height, which is what makes the count-less
    // pills come out round - see `pillHeight`.
    private let pillVerticalPadding: CGFloat = 8

    // Horizontal inset around the capsule's content, and the icon-to-count gap.
    // Named rather than inline because `capsuleWidth` computes against them - an
    // inline literal here and a different one there is how the count ends up
    // clipped by a few points.
    private let pillHorizontalPadding: CGFloat = 8
    private let pillIconSpacing: CGFloat = 6

    // Every capsule is exactly this tall, and a count-less one is exactly this
    // *wide* too - a `Capsule` at equal width and height is a circle, which is what
    // the Stats, Sound and Share pills are.
    private var pillHeight: CGFloat { pillContentHeight + 2 * pillVerticalPadding }

    // BASE width of a capsule that carries a count (Water, Reminders) - a floor, not
    // a cap. Anything longer widens the capsule rather than shrinking to fit, because
    // these counts are open-ended and "132" rendered as "1…" is worse than a wider pill.
    //
    // It was 62 - a two-digit count - until the creature's name joined this row, and
    // that extra digit of headroom was the cheapest 20 pt on the screen. The pills are
    // a fixed block, so every point they hold is a point the name cannot have: on the
    // 375 pt reference iPhone the row has 335 pt after the chrome's insets, and at 62
    // with a 16 pt gap the five pills took 302 of them, leaving the name 21 pt - about
    // two characters. At 52 with a 10 pt gap they take 258 and the name gets ~67 pt,
    // which is a readable name plus its disclosure chevron.
    //
    // The cost is that the Water pill now visibly widens by 10 pt when today's count
    // crosses from 9 to 10, where before it did not move until 100. That is a rare,
    // one-off jump on a number most users never reach (the day's progression cap is 4),
    // and it buys the row's new primary element a usable width. `max(...)` below still
    // does the widening, so nothing truncates.
    @ScaledMetric(relativeTo: .subheadline) private var pillWidth: CGFloat = 52

    // Pinned width for the capsule's icon, so the count's share of the capsule
    // doesn't depend on which symbol sits beside it. Without it the pill's geometry
    // leaked from the symbol - `calendar` measures 20pt against `drop.fill`'s 14pt at
    // this size, so one pill silently gave its count 6pt less than the other and
    // truncated first. 20pt is the widest icon the row uses; `.frame` centres rather
    // than clips, so a wider glyph on some future pill just draws into the padding.
    @ScaledMetric(relativeTo: .subheadline) private var pillIconWidth: CGFloat = 20

    // Advance of one digit in the count's font. The count is monospacedDigit, so its
    // width is exactly predictable from its length - which is what lets the capsule
    // size itself up front, in the same pinned-width style as everything else here,
    // instead of negotiating with the layout system at render time.
    @ScaledMetric(relativeTo: .subheadline) private var pillDigitWidth: CGFloat = 10

    // Vertical gap between the two rows in `.twoRows`. Smaller than the horizontal
    // gap on purpose: rows read as grouped when they sit closer than the items within
    // them are spaced apart, and this block has to stay legible as one object in the
    // corner rather than two stray rows.
    private let pillRowSpacing: CGFloat = 8

    // Gap between neighbouring pills. Constant - the row still never trades it away at
    // layout time to squeeze something in; what fits beside the row is the caller's
    // problem, which the tank's top row solves by giving the day-counter line its own
    // full-width line beneath.
    //
    // The constant itself moved 16 -> 10 when the creature's name took the pill line,
    // for the reason spelled out on `pillWidth`. That is a deliberate design value, not
    // the row negotiating: it is the same on every screen, in every locale, at every
    // count.
    private let pillSpacing: CGFloat = 10

    var body: some View {
        // Group the pills' glass in one container so the system samples and renders
        // them together (the recommended pattern for several nearby Liquid Glass
        // shapes). No `spacing:` argument - that keeps the pills as distinct capsules
        // rather than letting them morph into one blob.
        GlassEffectContainer {
            switch layout {
            case .singleRow:
                // A plain row is enough because each pill is exactly as wide as its own
                // capsule, so the spacing between two pills *is* the spacing between two
                // capsules. An earlier version equalized the widths here instead, in a
                // custom Layout, which equalized the cells but not the capsules inside
                // them - and it's the capsules a reader measures the gaps between.
                HStack(spacing: pillSpacing) {
                    countPills
                    actionPills
                }
            case .twoRows:
                // Wrapped at the boundary the row already had. The flat row is two wide
                // count pills followed by three circles, so breaking there turns an
                // incidental grouping into the layout rather than inventing a new one -
                // and it is also the split that makes the block narrowest, since the
                // widest row governs: 2 counts is 114 pt against 3 circles' 134, where
                // a 3/2 split would be 162.
                //
                // Trailing-aligned, because the block lives in the top-right corner and
                // the ragged edge belongs on the inside. Leading-aligned would push the
                // shorter row away from the corner it is anchored to.
                VStack(alignment: .trailing, spacing: pillRowSpacing) {
                    HStack(spacing: pillSpacing) { countPills }
                    HStack(spacing: pillSpacing) { actionPills }
                }
            }
        }
    }

    /// The two count-bearing pills - Water and Reminders. Active screen only; both are
    /// `nil` on the completed screen, where the group renders as nothing.
    @ViewBuilder
    private var countPills: some View {
        if let hydrationCount, let onHydrationTap {
            pill(
                count: hydrationCount.formatted(),
                accessibilityLabelKey: "Tank.Pill.WaterAccessibility",
                accessibilityID: AccessibilityID.Tank.todaysHydration,
                icon: "drop.fill",
                tint: .blue,
                onTap: onHydrationTap
            )
        }
        if let reminderCount, let onRemindersTap {
            pill(
                count: reminderCount.formatted(),
                accessibilityLabelKey: "Tank.Pill.RemindersAccessibility",
                accessibilityID: AccessibilityID.Tank.remindersPill,
                icon: "bell.fill",
                tint: .teal,
                onTap: onRemindersTap
            )
        }
    }

    /// The count-less circles - Stats, Sound, Share. Stats is unconditional; the other
    /// two are optional so the completed screen can drop them.
    @ViewBuilder
    private var actionPills: some View {
        // A chart rather than the calendar this pill used to carry. The
        // calendar named the number it showed; with that number gone it named
        // nothing, and sat next to a bell - the other schedule-shaped glyph in
        // the row - while opening a screen of graphs. The chart names the
        // destination, which is all a count-less pill can do.
        pill(
            count: nil,
            accessibilityLabelKey: "Tank.Pill.Stats",
            accessibilityID: AccessibilityID.Tank.daysPill,
            icon: "chart.bar.fill",
            tint: .orange,
            onTap: onStatsTap
        )
        if let soundEnabled, let onSoundTap {
            pill(
                count: nil,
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
                accessibilityLabelKey: "Tank.Completion.CTA.Share",
                accessibilityID: shareAccessibilityID,
                icon: "square.and.arrow.up",
                tint: .accentColor,
                onTap: onShareTap
            )
        }
        if let onPremiumTap {
            // The same `crown.fill` the Settings premium card wears, so the app's
            // two standing premium surfaces are one thing seen twice rather than
            // two controls that happen to sell the same subscription.
            //
            // Yellow rather than the accent, and it is the only pill here that is
            // not a semantic tint: every other glyph takes the colour of what it
            // reports (water blue, reminders teal, stats orange), and a crown
            // reports nothing - it has to be *found*. Accent-blue would sit it
            // beside Share in the one place the row cannot afford two identical
            // circles, since these two are now neighbours.
            pill(
                count: nil,
                accessibilityLabelKey: "Tank.Pill.Premium",
                accessibilityID: AccessibilityID.Tank.premiumPill,
                icon: "crown.fill",
                tint: .yellow,
                onTap: onPremiumTap
            )
        }
    }

    /// - Parameter accessibilityLabelKey: the pill's whole spoken identity. Required
    ///   rather than optional: the pills carry no visible text, so there is nothing
    ///   for VoiceOver to read off the screen and no default to fall back to.
    private func pill(
        count: String?,
        accessibilityLabelKey: LocalizedStringKey,
        accessibilityID: String,
        icon: String,
        tint: Color,
        onTap: @escaping () -> Void
    ) -> some View {
        // A count-bearing capsule is a wide pill; a count-less one is a circle. The
        // pill takes its capsule's width exactly, which is what keeps the row's
        // spacing honest: pills sit `pillSpacing` apart, so their *capsules* do too,
        // whichever shape each one is.
        // Grouping separators are narrower than digits in a monospaced face, so
        // measuring every character at a digit's advance errs wide - which is the
        // right direction to err.
        let countWidth = CGFloat(count?.count ?? 0) * pillDigitWidth
        let contentWidth = 2 * pillHorizontalPadding + pillIconWidth + pillIconSpacing + countWidth
        let capsuleWidth = count == nil ? pillHeight : max(pillWidth, contentWidth)

        return Button(action: onTap) {
            HStack(spacing: pillIconSpacing) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    // Pinned so the count's budget is the same on every pill,
                    // whatever symbol this is.
                    .frame(width: pillIconWidth)
                if let count {
                    Text(count)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        // White over the live glass/water, adaptive over the opaque
                        // fallback (Reduce Transparency / snapshots).
                        .sceneOverlayForegroundStyle()
                        .lineLimit(1)
                        // Backstop only - the capsule is sized to fit this count
                        // exactly, so this should never engage. It stays because a
                        // wrong-by-a-few-points estimate degrading to slightly small
                        // text beats it degrading to "1…".
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(height: pillContentHeight)
            .padding(.horizontal, pillHorizontalPadding)
            .padding(.vertical, pillVerticalPadding)
            // An exact width, never a floor. A floor looks equivalent and isn't: a
            // count outgrows it, so that capsule ends up wider than its neighbours,
            // and if the row then centres each capsule in an equal slot the
            // difference comes back as slack in the gaps.
            .frame(width: capsuleWidth)
            // Clear Liquid Glass capsule (iOS 26) - high transparency so the tank
            // water reads through it, matching the water FAB; the top scrim keeps the
            // count legible. `.interactive()` gives each pill the press-reactive glass
            // response since it's a Button.
            .glassSurface(in: Capsule(), interactive: true, clear: true)
            // The glass capsule provides no hit region, so without this only the
            // icon / count glyphs registered taps, leaving dead zones in the padding.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilityLabelKey, bundle: .module))
        // Count-less action pills expose no value - label only.
        .accessibilityValue(Text(verbatim: count ?? ""))
        .accessibilityIdentifier(accessibilityID)
    }
}
