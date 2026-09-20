import SharedUI
import SwiftUI

/// Quick-stat pills in the top-right of the tank screens: a row of glass capsules,
/// each an icon and - on the Reminders pill - a count beside it.
///
/// **There are no captions.** Every pill carried a word beneath it until the row
/// grew to five, at which point the labels stopped fitting: a caption's width
/// budget is its capsule plus one gap, which is 54 pt under a circle, and
/// "Reminders" measures 55.5 pt in English, 62.7 in Japanese, 69.8 in German and
/// 73.2 in Spanish (11 pt `.caption2`, measured), while Portuguese "Compartilhar"
/// (68.0) was already wrapping under Share. **No spacing fits every locale**, so
/// the captions went instead of being fought for, and they stayed gone when the
/// row shrank again: the words that did real work labelled *numbers* (which count
/// of days, which count of water) and both numbers are gone from the row - the
/// days count moved into the Stats screen, and the water count went with water
/// logging. The icons - bell, chart, speaker, share - never needed a word.
///
/// **Every pill therefore carries an explicit accessibility label**, since there is
/// no visible text for VoiceOver to fall back on.
///
/// **A pill's width is exactly its capsule's width**, pinned rather than derived,
/// so the row is a plain `HStack` and the gap between two pills is the gap between
/// two capsules. Two shapes: a count-bearing capsule (Reminders) is a wide pill; a
/// count-less one (Stats, Sound, Share, Premium) is a circle - a `Capsule` at equal
/// width and height.
///
/// **The active row is four pills for a subscriber and five for everybody else**,
/// the fifth being the Premium crown. See `Layout` and `splitIndex` for what each
/// costs.
///
/// **The row is no longer alone on its line.** The active tank puts the creature's
/// name beside it, which is why `pillWidth` and `pillSpacing` are tighter than the
/// caption experiment above left them - each of those constants carries the
/// arithmetic. The pills still report one fixed width whatever they are offered;
/// what changed is the width, not the rule.
///
/// Letting a capsule size itself was a real defect once: a two-digit count made
/// one capsule wider than the rest, and once each is centred in an equal slot
/// that difference reappears as slack in the gaps - one side of some, both sides of
/// others. **A count still widens its capsule**, which is safe now only because the
/// row is a plain `HStack` rather than the equal-slot custom `Layout` it used to be,
/// so two capsules sit one gap apart whatever their widths.
struct QuickStatPillsView: View {

    /// How the pills are arranged. The tank's top row picks this through a
    /// `ViewThatFits`: one row while the block fits inside half the row, two when it
    /// does not - see `HalvedPillRow`, which is what states that half.
    ///
    /// Two rows is not a smaller version of one row - it is a taller, narrower block,
    /// which is the whole point: it hands the text column the width the pills give
    /// up, and the height it costs is height the text column then gets for free, since
    /// a day-counter line that wraps still fits inside the 84 pt the pills occupy.
    ///
    /// **What it resolves to on the active tank.** The single row is 196 pt for a
    /// subscriber (Reminders' 52 plus three 38 pt circles and three gaps) and 244 with
    /// the Premium crown. The grid breaks where the top row first covers the bottom:
    /// after two pills for a subscriber (Reminders and Stats over Sound and Share,
    /// 100 pt wide) and after three with the crown (148 pt wide, the crown joining the
    /// bottom row). On the narrowest phone still in the field (375 pt, a 335 pt row)
    /// that leaves the text column 225 pt and 177 pt respectively.
    ///
    /// **So subscribing now does move text in the grid**, which it did not while the
    /// Water pill was here: the old five- and six-pill rows happened to break at the
    /// same pill and share one width. That coincidence went with the Water pill. It is
    /// accepted rather than engineered back - the wider column is the better one, and
    /// the free tier is the one with the extra control to fit.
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
    ///
    /// Optional, though it is present on both tank screens. The empty state passes
    /// `nil`: it is reached before a first tank exists, so every card on the screen
    /// this opens is a zero, and a row whose one job there is to carry the crown
    /// should not also offer a trip to an empty chart.
    var onStatsTap: (() -> Void)? = nil

    /// Number of *enabled* water reminders, on the optional leading Reminders pill;
    /// tapping it opens the reminders schedule. Enabled rather than total, because a
    /// switched-off reminder does not remind you - and zero is shown rather than
    /// hidden, since "you have none" is the state this pill most needs to report.
    ///
    /// It leads the row because it is the one pill that carries a count, so the row
    /// reads count-then-actions. It is also the only door to the reminders schedule.
    ///
    /// Active screen only - a completed tank is a trophy, and nothing on it is worth
    /// a reminder.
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
    // intrinsic heights at the same font ("chart.bar.fill" against "bell.fill"), so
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

    // BASE width of a capsule that carries a count (Reminders) - a floor, not a cap.
    // Anything longer widens the capsule rather than shrinking to fit, because counts
    // are open-ended and "132" rendered as "1…" is worse than a wider pill.
    //
    // It was 62 - a two-digit count - until the creature's name joined this row, and
    // that extra digit of headroom was the cheapest 20 pt on the screen: the pills are
    // a fixed block, so every point they hold is a point the name cannot have. The
    // cost is that the pill widens by 10 pt at ten reminders, which almost nobody
    // schedules. `max(...)` below does the widening, so nothing truncates.
    @ScaledMetric(relativeTo: .subheadline) private var pillWidth: CGFloat = 52

    // Pinned width for the capsule's icon, so the count's share of the capsule
    // doesn't depend on which symbol sits beside it. Without it the pill's geometry
    // leaked from the symbol - `calendar` measured 20pt against `drop.fill`'s 14pt at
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
            let specs = pills
            switch layout {
            case .singleRow:
                // A plain row is enough because each pill is exactly as wide as its own
                // capsule, so the spacing between two pills *is* the spacing between two
                // capsules. An earlier version equalized the widths here instead, in a
                // custom Layout, which equalized the cells but not the capsules inside
                // them - and it's the capsules a reader measures the gaps between.
                HStack(spacing: pillSpacing) {
                    ForEach(specs) { pill($0) }
                }
            case .twoRows:
                // Trailing-aligned, because the block lives in the top-right corner and
                // the ragged edge belongs on the inside. Leading-aligned would push the
                // shorter row away from the corner it is anchored to.
                let split = splitIndex(specs)
                VStack(alignment: .trailing, spacing: pillRowSpacing) {
                    HStack(spacing: pillSpacing) {
                        ForEach(specs.prefix(split)) { pill($0) }
                    }
                    HStack(spacing: pillSpacing) {
                        ForEach(specs.dropFirst(split)) { pill($0) }
                    }
                }
            }
        }
    }

    /// Where the row breaks: **the first split whose top row is at least as wide as
    /// its bottom one.**
    ///
    /// A short row floating above a long one reads as a mistake rather than as a
    /// block - the same reason a paragraph's last line may be short and its first
    /// may not. Trailing alignment makes it worse, because the ragged edge then
    /// sits on the *inside* where the eye is, so the top row looks indented from
    /// nothing.
    ///
    /// **This supersedes an explicit counts-then-the-circles split**, which turned
    /// the flat row's own grouping into the layout. That was tidy, and it put a short
    /// row over a long one as soon as the Premium crown arrived - ragged at the top
    /// and wider than it had to be. The width rule gives a block with its wide edge
    /// on top for every pill set the tank shows.
    ///
    /// **Taking the first satisfying split rather than any of them is what keeps it
    /// narrow.** Moving the break later only grows the top row and shrinks the
    /// bottom, so once the inequality holds every later split is wider; the first
    /// one therefore also minimises the block.
    ///
    /// Computed from the same `capsuleWidth` the pills render at rather than from a
    /// count, because the two shapes are 52 pt and 38 pt and a count-based split
    /// would only happen to be right. It also means a count growing a capsule - the
    /// Reminders pill at ten - can move the break, which is correct: the widths are
    /// what the rule is about.
    private func splitIndex(_ specs: [PillSpec]) -> Int {
        // A closure literal rather than `map(capsuleWidth(for:))`: a bare method
        // reference is a `@MainActor` function value, and `map`'s parameter is not,
        // so the conversion loses the isolation and Swift 6 rejects it. A literal
        // inherits the enclosing isolation instead.
        Self.splitIndex(widths: specs.map { capsuleWidth(for: $0) }, spacing: pillSpacing)
    }

    /// The rule itself, over bare widths - `internal` and pure so it can be tested
    /// without standing up a view, since it is arithmetic rather than rendering and
    /// the property that matters (row one covers row two) is not one a snapshot
    /// states in words.
    static func splitIndex(widths: [CGFloat], spacing: CGFloat) -> Int {
        guard widths.count > 1 else { return widths.count }
        func rowWidth(_ run: ArraySlice<CGFloat>) -> CGFloat {
            guard !run.isEmpty else { return 0 }
            return run.reduce(0, +) + CGFloat(run.count - 1) * spacing
        }
        return (1..<widths.count).first {
            rowWidth(widths.prefix($0)) >= rowWidth(widths.dropFirst($0))
        } ?? widths.count
    }

    /// A count-bearing capsule is a wide pill; a count-less one is a circle - a
    /// `Capsule` at equal width and height, which is why `pillHeight` is the answer
    /// for one. Exact rather than a floor: a floor looks equivalent and isn't, since
    /// a count outgrows it and the row's spacing would then stop being the spacing
    /// between capsules.
    ///
    /// Grouping separators are narrower than digits in a monospaced face, so
    /// measuring every character at a digit's advance errs wide - the right
    /// direction to err.
    private func capsuleWidth(for spec: PillSpec) -> CGFloat {
        guard let count = spec.count else { return pillHeight }
        let countWidth = CGFloat(count.count) * pillDigitWidth
        let contentWidth = 2 * pillHorizontalPadding + pillIconWidth + pillIconSpacing + countWidth
        return max(pillWidth, contentWidth)
    }

    /// Every pill the caller asked for, in row order.
    ///
    /// An array rather than two `@ViewBuilder` groups, which is what lets the row
    /// break at a measured point instead of at the seam between them - a builder
    /// produces one opaque view, so a layout can only split where the author
    /// happened to put a boundary. See `splitIndex`.
    private var pills: [PillSpec] {
        var specs: [PillSpec] = []

        // The one count-bearing pill. Active screen only; absent on the completed
        // screen.
        if let reminderCount, let onRemindersTap {
            specs.append(PillSpec(
                id: AccessibilityID.Tank.remindersPill,
                count: reminderCount.formatted(),
                accessibilityLabelKey: "Tank.Pill.RemindersAccessibility",
                icon: "bell.fill",
                tint: .teal,
                onTap: onRemindersTap
            ))
        }

        // A chart rather than the calendar this pill used to carry. The calendar
        // named the number it showed; with that number gone it named nothing, and
        // sat next to a bell - the other schedule-shaped glyph in the row - while
        // opening a screen of graphs. The chart names the destination, which is all
        // a count-less pill can do.
        if let onStatsTap {
            specs.append(PillSpec(
                id: AccessibilityID.Tank.daysPill,
                count: nil,
                accessibilityLabelKey: "Tank.Pill.Stats",
                icon: "chart.bar.fill",
                tint: .orange,
                onTap: onStatsTap
            ))
        }
        if let soundEnabled, let onSoundTap {
            specs.append(PillSpec(
                id: AccessibilityID.Tank.soundToggle,
                count: nil,
                accessibilityLabelKey: soundEnabled
                    ? "Tank.Pill.SoundOn"
                    : "Tank.Pill.SoundOff",
                icon: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                tint: soundEnabled ? .indigo : .secondary,
                onTap: onSoundTap
            ))
        }
        if let onShareTap {
            specs.append(PillSpec(
                id: shareAccessibilityID,
                count: nil,
                accessibilityLabelKey: "Tank.Completion.CTA.Share",
                icon: "square.and.arrow.up",
                tint: .accentColor,
                onTap: onShareTap
            ))
        }
        if let onPremiumTap {
            // The same `crown.fill` the Settings premium card wears, so the app's
            // two standing premium surfaces are one thing seen twice rather than
            // two controls that happen to sell the same subscription.
            //
            // Yellow rather than the accent, and it is the only pill here that is
            // not a semantic tint: every other glyph takes the colour of what it
            // reports (reminders teal, stats orange), and a crown
            // reports nothing - it has to be *found*. Accent-blue would sit it
            // beside Share in the one place the row cannot afford two identical
            // circles, since these two are now neighbours.
            specs.append(PillSpec(
                id: AccessibilityID.Tank.premiumPill,
                count: nil,
                accessibilityLabelKey: "Tank.Pill.Premium",
                icon: "crown.fill",
                tint: .yellow,
                onTap: onPremiumTap
            ))
        }
        return specs
    }

    /// One pill's whole definition. `id` is its accessibility identifier, which is
    /// unique per pill by contract and so doubles as the `ForEach` identity - there
    /// is nothing else on a pill that distinguishes two of them.
    private struct PillSpec: Identifiable {
        let id: String
        let count: String?
        let accessibilityLabelKey: LocalizedStringKey
        let icon: String
        let tint: Color
        let onTap: () -> Void
    }

    /// Draws one pill. `spec.accessibilityLabelKey` is its whole spoken identity -
    /// required rather than optional, because the pills carry no visible text, so
    /// there is nothing for VoiceOver to read off the screen and no default to fall
    /// back to.
    ///
    /// The pill takes its capsule's width exactly, which is what keeps the row's
    /// spacing honest: pills sit `pillSpacing` apart, so their *capsules* do too,
    /// whichever shape each one is. `capsuleWidth(for:)` is shared with the split
    /// rule, so the width a pill draws at and the width the layout reasons about
    /// cannot diverge.
    private func pill(_ spec: PillSpec) -> some View {
        Button(action: spec.onTap) {
            HStack(spacing: pillIconSpacing) {
                Image(systemName: spec.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(spec.tint)
                    // Pinned so the count's budget is the same on every pill,
                    // whatever symbol this is.
                    .frame(width: pillIconWidth)
                if let count = spec.count {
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
            .frame(width: capsuleWidth(for: spec))
            // Clear Liquid Glass capsule (iOS 26) - high transparency so the tank
            // water reads through it, matching the morph button; the top scrim keeps
            // the count legible. `.interactive()` gives each pill the press-reactive glass
            // response since it's a Button.
            .glassSurface(in: Capsule(), interactive: true, clear: true)
            // The glass capsule provides no hit region, so without this only the
            // icon / count glyphs registered taps, leaving dead zones in the padding.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(spec.accessibilityLabelKey, bundle: .module))
        // Count-less action pills expose no value - label only.
        .accessibilityValue(Text(verbatim: spec.count ?? ""))
        .accessibilityIdentifier(spec.id)
    }
}

/// The tank's single-row arrangement - the creature's name, then the pills - under
/// one added condition: **the pills must fit inside half the row.**
///
/// It replaces the plain `HStack` that branch was, and the only thing it changes is
/// the width that arrangement *reports*. `ViewThatFits` chooses a branch on its
/// ideal width, so a row claiming twice the pills' own is rejected the moment the
/// block would cross the midpoint. That is the whole mechanism: no measurement, no
/// `@State`, no first-frame flicker while a fraction is computed - and the threshold
/// tracks Dynamic Type for free, because it is taken from the pills' measured width
/// rather than from a constant restated here.
///
/// **Why half, rather than "as much as the name can live with".** The rule used to
/// be the name's: the single row survived while the creature's name still fit beside
/// a fixed pill block, which on a phone left it 67 pt - 29 with the Premium crown. A
/// name at the pills' own size, on the pills' own baseline, in a sliver of width,
/// reads as a label on a toolbar rather than as the screen's title, and the day line
/// beneath it is then an orphan with the whole right half of its line empty. The grid
/// is the better-looking arrangement precisely because it fixes both: the name takes
/// its own line with the day counter under it, and the pills become a block in the
/// corner instead of a band cutting across the top of the water. So the single row is
/// now kept for the canvases where it is the better shape, not merely the ones where
/// it technically fit.
///
/// **What the rule resolves to, which is the part worth knowing before editing it.**
/// The active tank's pills are 196 pt for a subscriber and 244 with the Premium crown;
/// half a phone's row is 168 pt at 375 and 200 at 440. So the free tier gets the grid
/// on every phone and the single row on an iPad, and a subscriber gets the grid on
/// every phone but the 440 pt Pro Max, where 196 clears the half by 4 pt at the
/// default type size. The completed screen's three circles are 134 pt - inside half
/// of even the narrowest row - so it keeps its single row everywhere.
/// None of this is special-cased; it all falls out of the same comparison, which is
/// why the rule is stated over widths rather than as a size-class check.
///
/// **The name can still force the step down**, which is the second term of
/// `idealWidth`. It never binds today - wherever the pills clear the half there are
/// hundreds of points left for the text - but it is what stops a long name being
/// squeezed back into a sliver if the pill set ever shrinks far enough for the first
/// term to stop binding.
///
/// **Two subviews, in order: the text, then the pills.** The first takes what is left
/// after the second has its own width, which is what "the pills fit in half" is a
/// statement about. Reading them as first-and-last rather than by index means a
/// miscount degrades to a drawn row rather than to an empty one.
struct HalvedPillRow: Layout {

    /// Minimum gap between the name and the pills. Passed in rather than defaulted so
    /// it sits beside the grid branch's own `spacing:` at the call site, where the two
    /// arrangements' gaps are visibly the same number.
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) -> CGSize {
        let sizes = idealSizes(subviews)
        let height = max(sizes.text.height, sizes.pills.height)
        // A concrete width is real placement, where this row spans what it was
        // offered like any other full-width chrome. An unspecified one is the fit
        // query - the only moment the doubled figure is wanted, and the only moment
        // it is ever seen.
        if let width = proposal.width, width.isFinite {
            return CGSize(width: width, height: height)
        }
        return CGSize(
            width: Self.idealWidth(
                text: sizes.text.width,
                pills: sizes.pills.width,
                spacing: spacing
            ),
            height: height
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        guard let text = subviews.first, let pillsView = subviews.last else { return }
        // Pills trailing at their own width - they are `.fixedSize` horizontally, so
        // proposing anything else is proposing a width they will refuse.
        let pills = min(idealSizes(subviews).pills.width, bounds.width)
        pillsView.place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(width: pills, height: nil)
        )
        // Whatever is left, which is what the name truncates against.
        text.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(
                width: max(0, bounds.width - pills - spacing),
                height: nil
            )
        )
    }

    /// The rule itself, over bare widths - `static` and pure so it can be tested
    /// without standing up a view, in the same style as `QuickStatPillsView.splitIndex`.
    ///
    /// Two terms, and the first is the one this type exists for: **twice the pills**,
    /// which is the arrangement declining any row it cannot have half of. The second
    /// is the older guard it supersedes - the name's own width beside the block - kept
    /// because it costs nothing and is the only thing standing between a long name and
    /// a sliver if the first term ever stops binding.
    static func idealWidth(text: CGFloat, pills: CGFloat, spacing: CGFloat) -> CGFloat {
        max(2 * pills, text + spacing + pills)
    }

    private func idealSizes(_ subviews: Subviews) -> (text: CGSize, pills: CGSize) {
        guard let text = subviews.first, let pills = subviews.last else {
            return (.zero, .zero)
        }
        return (text.sizeThatFits(.unspecified), pills.sizeThatFits(.unspecified))
    }
}
