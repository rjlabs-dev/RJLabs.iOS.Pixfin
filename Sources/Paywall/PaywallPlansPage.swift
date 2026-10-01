import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The prices: Brainrot's main paywall page, the guided flow's last and the standard sheet's
/// only one. A wall of every creature from just below the status bar, under the navigation bar,
/// Brainrot's headline as "Choose your Pixfin Plan" and its two plan cards under the wall,
/// "Cancel anytime" and the purchase button on the page's floor, clear of the home indicator,
/// and the timeline where Brainrot quotes a review midway between the two. Terms, Privacy and a
/// code are on the walk page before it (`PaywallSmallPrint`). Restore is at the navigation bar's
/// trailing end, over the wall's first row, and there is no way back from here
/// (`State.previousGuidedStep`).
///
/// **It fits on the screen without scrolling, down to an iPhone SE**, because the wall is the
/// part that gives way (`PaywallPlansLayout`): the headline and the plans hang under the wall's
/// rows, the rest stands on the page's floor, each at its own height, and the rows take what is
/// left above them. Their tiles are Brainrot's size - about 78 pt tall on a 12 mini and 92 on a
/// Pro Max - with free water either side of the timeline on the taller phones, smaller where
/// three of that size do not fit, about 54 pt on an SE, and fewer rows only as the text grows.
/// Only at the accessibility text sizes, where the words alone outgrow the screen, does the page
/// scroll, without the wall: a no-scroll page there would clip its own words.
///
/// **Drawn larger on an iPad** (`pageScale`), as the walk page before it is: the headline, the
/// plan cards, the timeline, "Cancel anytime" and the button, with the gaps between them, up to
/// half as large again, and the wall's tiles with them rather than with the screen
/// (`CreatureWallLayout.scale`). A 13-inch iPad drew the words at a phone's size under three rows
/// of tiles 215 pt tall, 2.9 of them across its width: half the screen of creatures over words
/// that looked lost under them.
///
/// **The plan cards are Brainrot's, copied on purpose**, since those were A/B tested at length:
/// "Most popular" across the top of the preselected yearly card, the plan's name over
/// "12mo • $44.99", and a big price a month - "$3.75/month" beside the monthly card's
/// "$9.99/month" - with the selected card in the accent and the other in grey. See
/// `State.yearlyPerMonthPrice` for the one App Review risk that carries.
///
/// **Where Brainrot quotes a review, a timeline** (`PaywallPlansTimeline`): the listing had no
/// review to quote, and the README allows nothing but a real one. Its free-week stops keep the
/// promise the trial reminder page used to make, in one row; after a cancel at Apple's sheet the
/// Monthly offer takes the same slot.
struct PaywallPlansPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// Where the status bar ends, measured down from the page's top: where the wall's first row
    /// starts, so the tiles run under Restore and stop at the status bar, as Brainrot's do.
    /// Negative when the page itself starts lower, under the navigation bar, and the wall reaches
    /// up past it (`PaywallGuidedContent.statusBarBottom`).
    let statusBarBottom: CGFloat
    /// How much of the home indicator's strip the page runs over at its bottom
    /// (`PaywallGuidedContent.homeIndicatorOverlap`): the purchase button, the last thing on the
    /// page, stands at least that far up from the page's bottom edge, as Brainrot's does.
    let homeIndicatorOverlap: CGFloat

    /// The wall rounds its tiles to whole device pixels, and the layout finds where its rows end
    /// the same way. Not `private`: a private stored property can make the memberwise initializer
    /// private too, out of reach of the flow that builds the page.
    @Environment(\.displayScale) var displayScale

    /// The body style's size at the reader's text size, against its 17 pt at the default size:
    /// how much larger their text already is, which the iPad's enlargement allows for
    /// (`pageScale`). Not `private`, for the reason `displayScale` is not.
    @ScaledMetric(relativeTo: .body) var bodySize: CGFloat = 17

    /// Every size here is the page's at its phone size. An iPad draws each of them larger, with
    /// the rest of the page (`pageScale`).
    enum Metrics {
        static let horizontalMargin: CGFloat = 20
        /// The column's widest, on an iPad: two plan cards stretched across a 13-inch page would
        /// put their prices a hand's width from their names.
        static let maxContentWidth: CGFloat = 520
        /// Between the wall's rows and the headline where the page has the room: Brainrot's,
        /// whose headline's capitals sit about 44 pt under its tiles.
        static let wallGap: CGFloat = 36
        /// The least between the wall's rows and the headline, where the page has no room to
        /// spare: an iPhone SE's, or larger text.
        static let minWallGap: CGFloat = 16
        /// The least either side of the timeline: between the plans and it, and between it and
        /// "Cancel anytime". It sits midway between the two, so the room the wall's tiles leave on
        /// a taller phone - where Brainrot has its review - opens up evenly above and below it.
        static let timelineGap: CGFloat = 15
        /// The least under the last thing on the page, where no home indicator's strip keeps it
        /// off the screen's edge: an iPhone SE's.
        static let bottomPadding: CGFloat = 16
        /// The room under the status bar the page wants at its phone size, on an iPad's width:
        /// three rows of tiles at their largest, about 290 pt, and its words with the least gaps
        /// around them, about 500, at the default text size in English. Against it the page's
        /// scale is the walk page's on an upright iPad, where the width decides both, and within a
        /// few hundredths of it on one on its side - the walk page wants less room, but above a
        /// pinned bar this page does not have - so the words do not jump in size from one page to
        /// the next.
        static let scaleReferenceHeight: CGFloat = 800
    }

    var body: some View {
        GeometryReader { proxy in
            let pageScale = Self.pageScale(
                width: proxy.size.width,
                room: proxy.size.height - statusBarBottom,
                textGrowth: bodySize / 17
            )
            ViewThatFits(in: .vertical) {
                PaywallPlansLayout(
                    wallTop: statusBarBottom,
                    wallGap: Metrics.wallGap * pageScale,
                    minWallGap: Metrics.minWallGap * pageScale,
                    timelineGap: Metrics.timelineGap * pageScale,
                    displayScale: displayScale,
                    pageScale: pageScale
                ) {
                    CreatureWall(
                        featuredSpeciesID: store.chosenSpecies?.id,
                        reduceMotion: reduceMotion,
                        scale: pageScale
                    )
                    upperContent(pageScale: pageScale)
                    timelineContent(pageScale: pageScale)
                    lowerContent(pageScale: pageScale)
                }

                // The accessibility text sizes: the words alone are taller than the screen, so the
                // page scrolls and the wall gives its room up entirely.
                ScrollView {
                    VStack(spacing: Metrics.timelineGap * pageScale) {
                        upperContent(pageScale: pageScale)
                        timelineContent(pageScale: pageScale)
                        lowerContent(pageScale: pageScale)
                    }
                    .padding(.top, Metrics.minWallGap * pageScale)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            // Every view on the page draws its own sizes at the page's scale.
            .environment(\.paywallPageScale, pageScale)
            // A container of its own, so the page's root id stays on it: an identifier on a plain
            // stack would be handed down to every element inside and replace the button's.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.Paywall.plans)
        }
    }

    /// How much larger than its phone size the page is drawn, in a page `width` wide with `room`
    /// under the status bar, for a reader whose text is `textGrowth` times its default size: the
    /// paywall's rule (`PaywallPageScale`), against the room this page wants
    /// (`Metrics.scaleReferenceHeight`).
    ///
    /// **1 on every phone**, which draws the page exactly as it was. **On an iPad, as large as
    /// both its width and its height allow**: half as large again on a 13-inch iPad, about 1.4
    /// times on an 11-inch one, and 1.25 on a 13-inch one on its side, where the height runs out
    /// first. Less for a reader whose text is already larger, and at the larger accessibility
    /// sizes not at all.
    static func pageScale(width: CGFloat, room: CGFloat, textGrowth: CGFloat) -> CGFloat {
        PaywallPageScale.scale(
            width: width,
            room: room,
            referenceRoom: Metrics.scaleReferenceHeight,
            textGrowth: textGrowth
        )
    }

    /// The headline and the plans, which hang under the wall as Brainrot's do.
    private func upperContent(pageScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            headline

            plans(pageScale: pageScale)
                .padding(.top, 14 * pageScale)
        }
        .modifier(PaywallPlansColumn())
    }

    /// The timeline, or the recovery offer in its place, midway between the plans and "Cancel
    /// anytime".
    private func timelineContent(pageScale: CGFloat) -> some View {
        middleSlot(pageScale: pageScale)
            .modifier(PaywallPlansColumn())
    }

    /// "Cancel anytime" and the purchase button, on the page's floor, the button clear of the
    /// home indicator.
    ///
    /// **No small print under the button**, as Brainrot has none: Terms, Privacy and a code are
    /// on the walk page, which every gate passes on its way here (`PaywallSmallPrint`). Only the
    /// standard sheet, which draws the prices alone, carries them under the button.
    private func lowerContent(pageScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            reassurance(pageScale: pageScale)

            purchaseButton(pageScale: pageScale)
                .padding(.top, 16 * pageScale)

            if store.presentation == .standard {
                PaywallSmallPrint(
                    store: store,
                    redeemAccessibilityIdentifier: AccessibilityID.Paywall.redeemCode
                )
                .padding(.top, 12 * pageScale)
            }
        }
        .modifier(PaywallPlansColumn())
        .padding(.bottom, max(Metrics.bottomPadding * pageScale, homeIndicatorOverlap))
    }

    // MARK: The headline

    /// Brainrot's "Choose your Brainrot Plan", as "Choose your" over "Pixfin Plan", the second
    /// line in the accent as Brainrot colours its own. The same for every reader: the free week
    /// is the timeline's to offer, and the companion rides the button.
    /// The page's title, so it takes VoiceOver's focus when the page arrives.
    private var headline: some View {
        let plan = Text("Paywall.Plans.Hero.PixfinPlan", bundle: .module).foregroundStyle(.tint)
        return Text("Paywall.Plans.Hero.Choose \(plan)", bundle: .module)
            .paywallFont(.title, weight: .bold)
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focusedStep, equals: .plans)
            .accessibilityIdentifier(AccessibilityID.Paywall.plansHeadline)
    }

    // MARK: The plans

    private func plans(pageScale: CGFloat) -> some View {
        VStack(spacing: 10 * pageScale) {
            ForEach(PaywallFeature.offeredPlans, id: \.self) { plan in
                PaywallPlanCard(
                    plan: plan,
                    perMonth: bigFigure(for: plan),
                    billedYearly: plan == .yearly ? store.productInfos[.yearly]?.displayPrice : nil,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }

            priceLoadRetry
        }
    }

    /// Each card's big figure: the yearly plan's price over twelve months, and the monthly plan's
    /// own price. `nil` until StoreKit has answered, which draws the skeleton.
    private func bigFigure(for plan: SubscriptionPlan) -> String? {
        switch plan {
        case .yearly:   store.yearlyPerMonthPrice
        case .monthly:  store.productInfos[.monthly]?.displayPrice
        case .lifetime: nil
        }
    }

    /// Only while the price fetch has failed: a fetch that never lands would otherwise strand the
    /// cards on their skeletons until relaunch. It costs the wall a little height in that case
    /// alone.
    @ViewBuilder
    private var priceLoadRetry: some View {
        if store.priceLoadState == .failed {
            Button {
                store.send(.retryProductsTapped)
            } label: {
                Label {
                    Text("Paywall.Price.LoadFailed", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .paywallFont(.footnote)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier(AccessibilityID.Paywall.retryPrices)
        }
    }

    // MARK: The timeline, or the recovery offer

    @ViewBuilder
    private func middleSlot(pageScale: CGFloat) -> some View {
        if store.showsRecovery {
            recovery(pageScale: pageScale)
        } else {
            ZStack(alignment: .top) {
                // Every offered plan's timeline, laid out and hidden, so the slot keeps the
                // tallest one's height: a line that wraps in one plan's timeline and not the
                // other's would otherwise resize the wall above whenever a card is tapped.
                ForEach(PaywallFeature.offeredPlans, id: \.self) { plan in
                    PaywallPlansTimeline(stops: timelineStops(for: store.state.plansTimeline(for: plan)))
                        .hidden()
                        .accessibilityHidden(true)
                }

                PaywallPlansTimeline(stops: timelineStops(for: store.plansTimeline))
                    .accessibilityIdentifier(AccessibilityID.Paywall.plansTimeline)
            }
        }
    }

    /// A timeline's three stops (`State.plansTimeline`).
    private func timelineStops(for timeline: PaywallFeature.PlansTimeline) -> [PaywallPlansTimeline.Stop] {
        let today = Text("Paywall.Plans.Timeline.Today", bundle: .module)
        let fullAccess = Text("Paywall.Plans.Timeline.FullAccess", bundle: .module)
        switch timeline {
        case let .freeWeek(remindsYou):
            let start = PaywallPlansTimeline.Stop(id: "today", symbol: "lock.open.fill", label: today, line: fullAccess)
            let middle = remindsYou
                ? PaywallPlansTimeline.Stop(
                    id: "reminder",
                    symbol: "bell.fill",
                    label: Text("Paywall.Plans.Timeline.Reminder", bundle: .module),
                    line: Text("Paywall.Plans.Timeline.RemindsYou", bundle: .module)
                )
                : PaywallPlansTimeline.Stop(
                    id: "deadline",
                    symbol: "calendar",
                    label: Text("Paywall.Plans.Timeline.Deadline", bundle: .module),
                    line: Text("Paywall.Plans.Timeline.CancelFreeUntilThen", bundle: .module)
                )
            let end = PaywallPlansTimeline.Stop(
                id: "end",
                symbol: "crown.fill",
                label: Text("Paywall.Plans.Timeline.End", bundle: .module),
                line: perYear(store.productInfos[.yearly]?.displayPrice)
                    ?? Text("Paywall.Plans.Timeline.BillingStarts", bundle: .module)
            )
            return [start, middle, end]
        case let .renewing(period):
            let price = period == .month
                ? perMonth(store.productInfos[.monthly]?.displayPrice)
                : perYear(store.productInfos[.yearly]?.displayPrice)
            let start = PaywallPlansTimeline.Stop(id: "today", symbol: "lock.open.fill", label: today, line: price ?? fullAccess)
            let renews = PaywallPlansTimeline.Stop(
                id: "renews",
                symbol: "arrow.triangle.2.circlepath",
                label: period == .month
                    ? Text("Paywall.Plans.Timeline.EveryMonth", bundle: .module)
                    : Text("Paywall.Plans.Timeline.EveryYear", bundle: .module),
                line: Text("Paywall.Plans.Timeline.Renews", bundle: .module)
            )
            let cancel = PaywallPlansTimeline.Stop(
                id: "cancel",
                symbol: "xmark",
                label: Text("Paywall.Plans.Timeline.AnyTime", bundle: .module),
                line: Text("Paywall.Plans.Timeline.CancelInSettings", bundle: .module)
            )
            return [start, renews, cancel]
        }
    }

    /// "$44.99/year", or `nil` while StoreKit has not answered - the stop then says what happens
    /// without the figure, rather than a skeleton in a line of words. VoiceOver hears "per year",
    /// where it would read the slash.
    private func perYear(_ price: String?) -> Text? {
        price.map {
            Text("Paywall.Plan.PerYear \($0)", bundle: .module)
                .accessibilityLabel(Text("Paywall.Plan.PerYear.Accessibility \($0)", bundle: .module))
        }
    }

    /// "$9.99/month", or `nil` while StoreKit has not answered.
    private func perMonth(_ price: String?) -> Text? {
        price.map {
            Text("Paywall.Plan.PerMonth \($0)", bundle: .module)
                .accessibilityLabel(Text("Paywall.Plan.PerMonth.Accessibility \($0)", bundle: .module))
        }
    }

    /// The transaction-abandonment offer, in the timeline's place: shown once, after a cancel at
    /// Apple's sheet from the yearly plan. It offers the monthly plan at its own price and nothing
    /// else - no discount, no countdown.
    private func recovery(pageScale: CGFloat) -> some View {
        VStack(spacing: 8 * pageScale) {
            // The visibility anchor sits on the title rather than on the stack around it: an
            // identifier on a bare container is handed down and overwrites every descendant's
            // own, the accept button's included.
            Text("Paywall.Recovery.Title", bundle: .module)
                .paywallFont(.headline)
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.Paywall.recovery)

            // Outlined rather than filled, under the filled purchase button: two filled blue
            // capsules one above the other read as a wall of blue with no hierarchy between
            // them. The white wash turns the capsule the right way round, brighter than what is
            // behind it, so it reads as raised rather than disabled.
            Button {
                store.send(.recoveryAccepted)
            } label: {
                recoveryCTA
                    .paywallButtonLabel()
            }
            .glassButtonStyle(
                tint: Color("Paywall.RecoveryWash", bundle: .module),
                outline: .accentColor
            )
            .disabled(store.isLoading || store.isRestoring)
            .accessibilityIdentifier(AccessibilityID.Paywall.recoveryAccept)
        }
    }

    /// "Switch to monthly · $9.99 / month", or the plain switch when the fetch failed (purchase
    /// re-reads the product on its own, and Apple's sheet states the price).
    private var recoveryCTA: Text {
        if let price = store.productInfos[.monthly]?.displayPrice {
            return Text("Paywall.Recovery.CTA \(price)", bundle: .module)
        }
        return Text("Paywall.Recovery.CTA.NoPrice", bundle: .module)
    }

    // MARK: Cancel anytime

    /// Brainrot's "🧠 Cancel anytime", with Pixfin's fish where Brainrot puts its brain - or,
    /// when the last action has something to say, that instead, in the same place: the message
    /// lands where the reader just tapped, and the page does not grow under them.
    @ViewBuilder
    private func reassurance(pageScale: CGFloat) -> some View {
        if let errorMessage = store.errorMessage {
            Text(errorMessage.textKey, bundle: .module)
                .paywallFont(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.Paywall.errorMessage)
        } else if let restoreMessage = store.restoreMessage {
            Text(restoreMessage.textKey, bundle: .module)
                .paywallFont(.footnote)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 6 * pageScale) {
                // An emoji, as Brainrot's brain is: the app's own creature, in colour, where a
                // plain tick would read as one more line of terms.
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Text("Paywall.Plans.CancelAnytime", bundle: .module)
                    .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Paywall.cancelAnytime)
        }
    }

    // MARK: The purchase button

    /// **Brainrot's "Continue"**, whichever plan is picked, as the pages before it say: the plan
    /// cards and the timeline above say what the tap costs and when, and Apple's sheet confirms
    /// it. The companion rides it as a picture (`ChosenCreatureLabel`). It does not pulse.
    ///
    /// **It grows with the page on an iPad**, its words, its height and the disc with them
    /// (`paywallButtonLabel`), so it keeps the weight it has beside the cards on a phone. The walk
    /// page's Continue, pinned in a bar under that page, keeps its phone size.
    private func purchaseButton(pageScale: CGFloat) -> some View {
        Button {
            store.send(.subscribeTapped)
        } label: {
            ChosenCreatureLabel(
                species: store.chosenSpecies,
                title: Text("Paywall.Guided.Continue", bundle: .module),
                reduceMotion: reduceMotion,
                scale: pageScale
            )
            .paywallButtonLabel()
        }
        .glassButtonStyle(tint: .accentColor)
        .disabled(store.isLoading || store.isRestoring)
        // The creature the button carries, in words, for VoiceOver: the disc is decorative.
        // Empty, and so silent, when nothing was chosen.
        .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
        .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)
    }
}

// MARK: - The layout

/// The prices page's arrangement, Brainrot's: the wall of creatures from where the status bar
/// ends, the headline and the plans hanging under its rows, "Cancel anytime" and the button
/// standing on the page's floor, and the timeline midway between the plans and "Cancel anytime".
/// The navigation bar sits over the wall's first row.
///
/// **The room goes either side of the timeline.** The wall's tiles stop at Brainrot's size
/// (`CreatureWallLayout`), so on a taller phone its rows leave height over, and the headline
/// follows the rows up rather than staying on the floor with the rest: first the gap under the
/// rows widens to Brainrot's (`wallGap`), and the rest opens between the plans and "Cancel
/// anytime", where Brainrot has its review, with the timeline centred in it. On a phone with no
/// room the parts close up to their least gaps and the wall's tiles shrink to fit three rows.
///
/// **The height asked for is the parts' own**, with the least gaps between them, so a
/// `ViewThatFits` around this reads the page as fitting exactly when the words do, and falls back
/// to scrolling only then.
struct PaywallPlansLayout: Layout {

    /// Where the wall, the first subview, starts, measured down from the layout's top: where the
    /// status bar ends. Negative when the layout starts lower, under the navigation bar, and the
    /// wall reaches up past its top.
    let wallTop: CGFloat
    /// Between the wall's rows and the headline where there is room.
    let wallGap: CGFloat
    /// Between the wall's rows and the headline where there is none.
    let minWallGap: CGFloat
    /// The least either side of the timeline, the third subview: between it and the plans, the
    /// second, and between it and "Cancel anytime", the first of the fourth.
    let timelineGap: CGFloat
    /// The wall's own, which it rounds its tiles with: where its rows end is worked out the way
    /// the wall lays them out.
    let displayScale: CGFloat
    /// How much larger than its phone size the page is drawn (`PaywallPlansPage.pageScale`), which
    /// the wall's tiles grow with, for the same reason. The gaps above come at the page's scale
    /// already.
    let pageScale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 4 else { return .zero }
        // The words at their own heights - the headline and plans, the timeline, the rest - and
        // the least gaps either side of the timeline. Each subview by its own index: `subviews[1...]`
        // picks `LayoutSubviews`' `subscript(indices:)`, which takes the open range as a sequence
        // with no end, reads past the last subview and traps.
        let ownHeight = ProposedViewSize(width: proposal.width, height: nil)
        let words = [subviews[1], subviews[2], subviews[3]].map { $0.sizeThatFits(ownHeight) }
        let height = words.reduce(2 * timelineGap) { $0 + $1.height }
        let width = proposal.width ?? words.map(\.width).max() ?? 0
        guard let proposed = proposal.height, proposed.isFinite else {
            return CGSize(width: width, height: height)
        }
        return CGSize(width: width, height: max(proposed, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let ownHeight = ProposedViewSize(width: bounds.width, height: nil)
        let upper = subviews[1].sizeThatFits(ownHeight)
        let timeline = subviews[2].sizeThatFits(ownHeight)
        let lower = subviews[3].sizeThatFits(ownHeight)
        let parts = arrangement(
            height: bounds.height,
            width: bounds.width,
            upperHeight: upper.height,
            timelineHeight: timeline.height,
            lowerHeight: lower.height
        )
        // Proposed the whole height down to the headline's lowest place, so it lays its rows
        // out exactly as `arrangement` reckoned them; under the rows its frame is empty water.
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + wallTop),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: parts.wallHeight)
        )
        for (subview, top, height) in [
            (subviews[1], parts.upperTop, upper.height),
            (subviews[2], parts.timelineTop, timeline.height),
            (subviews[3], parts.lowerTop, lower.height),
        ] {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + top),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        }
    }

    /// Where the parts go, measured down from the layout's top.
    struct Arrangement: Equatable {
        /// The height the wall is proposed: from its top down to `minWallGap` over the headline
        /// at its lowest. Its rows take what they need of it from the top.
        let wallHeight: CGFloat
        /// Where the headline starts.
        let upperTop: CGFloat
        /// Where the timeline starts, midway between the plans and "Cancel anytime".
        let timelineTop: CGFloat
        /// Where "Cancel anytime" starts, on the floor.
        let lowerTop: CGFloat
    }

    /// The arrangement for a layout `height` tall and `width` wide, around parts of the given
    /// heights.
    func arrangement(
        height: CGFloat,
        width: CGFloat,
        upperHeight: CGFloat,
        timelineHeight: CGFloat,
        lowerHeight: CGFloat
    ) -> Arrangement {
        let lowerTop = height - lowerHeight
        // The lowest the headline can start: the timeline the least gap over "Cancel anytime",
        // and the plans the least gap over the timeline.
        let lowestUpperTop = lowerTop - timelineGap - timelineHeight - timelineGap - upperHeight
        let wallHeight = max(0, lowestUpperTop - minWallGap - wallTop)
        let wall = CreatureWallLayout(height: wallHeight, width: width, displayScale: displayScale, scale: pageScale)
        // No rows to hang from: the headline and the plans stand on the timeline, as all the
        // words did before the wall had room to leave. The room the rows leave otherwise widens
        // the gap under them to Brainrot's first.
        let upperTop: CGFloat
        if wall.rows > 0 {
            let room = wallHeight - wall.blockHeight
            upperTop = wallTop + wall.blockHeight + minWallGap + min(room, max(0, wallGap - minWallGap))
        } else {
            upperTop = lowestUpperTop
        }
        // The rest of the room, split evenly either side of the timeline.
        let plansBottom = upperTop + upperHeight
        return Arrangement(
            wallHeight: wallHeight,
            upperTop: upperTop,
            timelineTop: plansBottom + (lowerTop - plansBottom - timelineHeight) / 2,
            lowerTop: lowerTop
        )
    }
}

/// The prices page's column: the screen's width less its margins, and no wider than
/// `Metrics.maxContentWidth` on an iPad, centred - both at the page's scale. The headline and the
/// plans take it under the wall, and the rest takes it on the floor.
private struct PaywallPlansColumn: ViewModifier {

    @Environment(\.paywallPageScale) private var pageScale

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: PaywallPlansPage.Metrics.maxContentWidth * pageScale)
            .padding(.horizontal, PaywallPlansPage.Metrics.horizontalMargin * pageScale)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - A plan card

/// One plan, as Brainrot draws it: the plan's name over what it bills, a big price a month, and a
/// check. The preselected yearly card carries "Most popular" across its top.
///
/// **The selected card in the accent and the other in grey**, border and words alike, as
/// Brainrot's: the eye goes to the plan already picked. The banner keeps the accent either way,
/// since it says what the plan is, not which one is picked.
///
/// **Two columns of equal width before the check**, so the two cards' prices start at the same
/// place and read as a comparison.
///
/// **Every size is the page's scale times its own** (`paywallPageScale`), its type included: 1 on
/// a phone, and up to half as large again on an iPad.
struct PaywallPlanCard: View {

    let plan: SubscriptionPlan
    /// The card's big figure, a month of the plan - "$3.75" on the yearly card - or `nil` while
    /// StoreKit has not answered, which draws a skeleton.
    let perMonth: String?
    /// The yearly card's billed price, under its name - "12mo • $44.99" - or `nil`.
    let billedYearly: String?
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.paywallPageScale) private var pageScale

    /// The card's corner at the page's phone size.
    static let cornerRadius: CGFloat = 18
    /// Width-representative filler for the redacted skeleton - only its width shows.
    static let skeletonPrice = "$00.00"

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                // Holds the banner's room inside the card, so the row sits under it - the
                // banner itself is drawn over the button, below.
                if showsBanner {
                    banner
                        .hidden()
                        .accessibilityHidden(true)
                }

                HStack(spacing: 12 * pageScale) {
                    nameColumn
                        .frame(maxWidth: .infinity, alignment: .leading)

                    price
                        .frame(maxWidth: .infinity, alignment: .leading)

                    check
                }
                .padding(.horizontal, 16 * pageScale)
                .padding(.vertical, 14 * pageScale)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The selected card takes an accent wash under the glass, where a selection tint
            // belongs; the border below is the cue that survives the opaque fallback.
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.1 : 0))
            }
            .glassSurface(in: RoundedRectangle(cornerRadius: radius, style: .continuous), interactive: true)
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.45), lineWidth: 2 * pageScale)
            }
            // Full-card hit region: a glass fill is not hit-testable across the empty part of
            // the card, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        // On the button itself, before the banner's overlay: an identifier on the two together
        // would be handed down and replace the banner's.
        .accessibilityIdentifier(AccessibilityID.Paywall.plan(plan))
        // Selection as a trait ("…, selected") rather than the decorative check glyph.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        // **Over the button rather than inside it**, so the banner is an element of its own that
        // a test can find by its id. Taps fall through to the button, so the whole card still
        // selects the plan.
        .overlay(alignment: .top) {
            if showsBanner {
                banner
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(AccessibilityID.Paywall.plansBanner)
                    // Read before the card it heads.
                    .accessibilitySortPriority(1)
            }
        }
    }

    private var showsBanner: Bool { plan == .yearly }

    /// The card's corner at the page's scale.
    private var radius: CGFloat { Self.cornerRadius * pageScale }

    /// The words' colour: the ink while picked, grey while not.
    private var ink: HierarchicalShapeStyle { isSelected ? .primary : .secondary }

    /// "MOST POPULAR", uppercased by the view so VoiceOver reads the words rather than letters.
    private var banner: some View {
        Text("Paywall.Plan.Yearly.Popular", bundle: .module)
            .paywallFont(.footnote, weight: .bold)
            .textCase(.uppercase)
            .kerning(0.6 * pageScale)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.vertical, 6 * pageScale)
            .padding(.horizontal, 16 * pageScale)
            .frame(maxWidth: .infinity)
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: radius,
                    topTrailingRadius: radius,
                    style: .continuous
                )
                .fill(Color.accentColor)
            }
    }

    /// The plan's name, over what it bills on the yearly card.
    ///
    /// **Both cards' rows are as tall as the yearly card's**, as Brainrot's are: the monthly card,
    /// which bills nothing under its name, would otherwise be a line shorter. So every card holds
    /// a hidden copy of the yearly card's two lines and draws its own in their height, the
    /// monthly card's name centred in it. A copy rather than a fixed height, so the two rows
    /// match in every language and at every text size.
    private var nameColumn: some View {
        ZStack(alignment: .leading) {
            VStack(alignment: .leading, spacing: 2 * pageScale) {
                title
                Text("Paywall.Plan.Yearly.Billed \(Self.skeletonPrice)", bundle: .module)
                    .paywallFont(.subheadline, weight: .light)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .hidden()
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2 * pageScale) {
                title
                billedLine
            }
        }
    }

    /// On one line, shrinking a little before it would wrap: a name that wrapped in one language
    /// would make that card taller than the other, and take the height from the wall.
    private var title: some View {
        Text(titleKey, bundle: .module)
            .paywallFont(.headline, weight: .bold)
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private var titleKey: LocalizedStringKey {
        plan == .monthly ? "Paywall.Plan.Monthly.Title" : "Paywall.Plan.Yearly.Title"
    }

    /// "12mo • $44.99" under the yearly plan's name, light and grey as Brainrot sets it. One line,
    /// like the name: languages that spell the months out shrink it a little on a small phone.
    @ViewBuilder
    private var billedLine: some View {
        if plan == .yearly {
            if let billedYearly {
                Text("Paywall.Plan.Yearly.Billed \(billedYearly)", bundle: .module)
                    .paywallFont(.subheadline, weight: .light)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(Text("Paywall.Plan.Yearly.Billed.Accessibility \(billedYearly)", bundle: .module))
            } else {
                Text("Paywall.Plan.Yearly.Billed \(Self.skeletonPrice)", bundle: .module)
                    .paywallFont(.subheadline, weight: .light)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .redacted(reason: .placeholder)
                    .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
            }
        }
    }

    /// "$3.75/month": never wrapped or truncated - it shrinks a little instead, in a long
    /// currency on the narrowest phone.
    @ViewBuilder
    private var price: some View {
        if let perMonth {
            Text("Paywall.Plan.PerMonth \(perMonth)", bundle: .module)
                .paywallFont(.headline, weight: .bold)
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityLabel(Text("Paywall.Plan.PerMonth.Accessibility \(perMonth)", bundle: .module))
        } else {
            Text("Paywall.Plan.PerMonth \(Self.skeletonPrice)", bundle: .module)
                .paywallFont(.headline, weight: .bold)
                .foregroundStyle(ink)
                .lineLimit(1)
                .redacted(reason: .placeholder)
                .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
        }
    }

    /// Brainrot's check: a white tick on the accent while picked, an empty ring while not.
    /// Decorative - the selection is a trait on the card.
    @ViewBuilder
    private var check: some View {
        if isSelected {
            Image(systemName: "checkmark.circle.fill")
                .paywallFont(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color.accentColor)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "circle")
                .paywallFont(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - The timeline

/// Three stops on a rail, side by side: a disc with what each stop is, its moment, and a few
/// words - the trial reminder page's timeline, as it was, turned on its side to fit one row.
///
/// **A symbol on every stop, never colour alone**, so the row reads at a glance and to somebody
/// who cannot tell the accent from the ink.
struct PaywallPlansTimeline: View {

    struct Stop: Identifiable {
        let id: String
        let symbol: String
        let label: Text
        let line: Text
    }

    let stops: [Stop]

    /// The discs grow with the text under them, and with the page on an iPad (`discSide`). Not
    /// `private`: a private stored property makes the memberwise initializer private too, out of
    /// reach of the page that builds the timeline.
    @ScaledMetric(relativeTo: .footnote) var disc: CGFloat = 28

    /// Every size is the page's scale times its own, its type included: 1 on a phone.
    @Environment(\.paywallPageScale) private var pageScale

    /// A disc's side at the page's scale.
    private var discSide: CGFloat { disc * pageScale }

    var body: some View {
        HStack(alignment: .top, spacing: 6 * pageScale) {
            ForEach(stops) { stop in
                VStack(spacing: 5 * pageScale) {
                    Image(systemName: stop.symbol)
                        .font(.system(size: discSide * 0.46, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: discSide, height: discSide)
                        .background(Circle().fill(Color.accentColor))
                        .accessibilityHidden(true)

                    stop.label
                        .paywallFont(.footnote, weight: .semibold)
                        .sceneOverlayForegroundStyle()

                    stop.line
                        .paywallFont(.caption)
                        .sceneOverlayForegroundStyle(secondary: true)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                // Each stop one element to VoiceOver, its moment and its words read together, in
                // the order they happen.
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(AccessibilityID.Paywall.plansTimelineStop(stop.id))
            }
        }
        // The rail runs behind the discs, from the first stop's centre to the last one's.
        .background(alignment: .top) {
            GeometryReader { proxy in
                let columns = CGFloat(max(1, stops.count))
                Capsule()
                    .fill(Color.accentColor.opacity(0.35))
                    .frame(width: proxy.size.width * (columns - 1) / columns, height: 3 * pageScale)
                    .position(x: proxy.size.width / 2, y: discSide / 2)
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }
}
