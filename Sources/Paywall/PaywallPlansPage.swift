import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The prices: Brainrot's main paywall page, the guided flow's last and the standard sheet's
/// only one. A photograph of a hand holding an iPhone on a park path from the screen's top edge,
/// the reader's companion swimming on its screen (`PaywallParkScene`), Brainrot's headline as
/// "Choose your Pixfin Plan" and its two plan cards under it, and "Cancel anytime" and the
/// purchase button on the page's floor, clear of the home indicator, with what the tap costs
/// under it and Terms, Privacy and a code under that (`PaywallSmallPrint`). Restore is at the
/// navigation bar's
/// trailing end, over the photograph, and the back arrow at its leading end returns to the walk
/// page (`State.previousGuidedStep`).
///
/// **It fits on the screen without scrolling, down to an iPhone SE**, because the photograph is
/// the part that gives way (`PaywallPlansLayout`): the headline and the plans hang under it, the
/// rest stands on the page's floor, and the photograph takes what is left above them. Only at
/// the accessibility text sizes, where the words alone outgrow the screen, does the page scroll,
/// without the photograph: a no-scroll page there would clip its own words.
///
/// **It stood under a wall of every creature until 3.1.1**, which sold the catalog where the
/// photograph sells the walk; and a timeline sat midway between the plans and "Cancel anytime"
/// - today full access, in 5 days a reminder, in 7 days the price - where Brainrot quotes a
/// review. Both went to give the photograph the room.
///
/// **Drawn larger on an iPad** (`pageScale`), as the walk page before it is: the headline, the
/// plan cards, "Cancel anytime" and the button, with the gaps between them, up to half as large
/// again.
///
/// **The plan cards are Brainrot's, copied on purpose**, since those were A/B tested at length:
/// "Most popular" across the top of the preselected yearly card, the plan's name over
/// "12mo • $44.99", and a big price a month - "$3.75/month" beside the monthly card's
/// "$9.99/month" - with the selected card in the accent and the other in grey. See
/// `State.yearlyPerMonthPrice` for the one App Review risk that carries. A cancel at Apple's
/// sheet opens the special offer over the whole page (`PaywallSpecialOfferScreen`) rather than
/// changing anything on it.
struct PaywallPlansPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// Where the screen's top edge is, measured down from the page's top: where the photograph
    /// starts. 0 where the page is laid out from the screen's top edge, as the guided flow lays
    /// it out (`PaywallGuidedContent`).
    let screenTop: CGFloat
    /// Where the status bar ends, measured down from the page's top: the headline never runs up
    /// under it, with or without the photograph (`PaywallGuidedContent.statusBarBottom`).
    let statusBarBottom: CGFloat
    /// How much of the home indicator's strip the page runs over at its bottom
    /// (`PaywallGuidedContent.homeIndicatorOverlap`): the purchase button, the last thing on the
    /// page, stands at least that far up from the page's bottom edge, as Brainrot's does.
    let homeIndicatorOverlap: CGFloat

    /// The body style's size at the reader's text size, against its 17 pt at the default size:
    /// how much larger their text already is, which the iPad's enlargement allows for
    /// (`pageScale`). Not `private`: a private stored property can make the memberwise
    /// initializer private too, out of reach of the flow that builds the page.
    @ScaledMetric(relativeTo: .body) var bodySize: CGFloat = 17

    /// Every size here is the page's at its phone size. An iPad draws each of them larger, with
    /// the rest of the page (`pageScale`).
    enum Metrics {
        static let horizontalMargin: CGFloat = 20
        /// The column's widest, on an iPad: two plan cards stretched across a 13-inch page would
        /// put their prices a hand's width from their names.
        static let maxContentWidth: CGFloat = 520
        /// The least between the plans and "Cancel anytime".
        static let plansGap: CGFloat = 24
        /// The least between the status bar and the headline, where there is no photograph.
        static let minTopGap: CGFloat = 16
        /// The least of the photograph that shows under the status bar: less than this is a strip
        /// of foliage with no phone in it, so the page draws none, and the headline moves up.
        static let minPhotoHeight: CGFloat = 140
        /// The tallest the photograph is drawn, against its width: the tallest photograph's own
        /// shape (`PaywallParkPhoto.tall`). Past it the room goes between the plans and "Cancel
        /// anytime" instead, rather than cropping the park off the photograph's sides.
        static let maxPhotoHeightToWidth: CGFloat = 1402.0 / 1122.0
        /// The least under the last thing on the page, where no home indicator's strip keeps it
        /// off the screen's edge: an iPhone SE's.
        static let bottomPadding: CGFloat = 16
        /// The room under the status bar the page wants at its phone size, on an iPad's width.
        /// Against it the page's scale is the walk page's on an upright iPad, where the width
        /// decides both, and within a few hundredths of it on one on its side, so the words do
        /// not jump in size from one page to the next.
        static let scaleReferenceHeight: CGFloat = 800
    }

    var body: some View {
        GeometryReader { proxy in
            let pageScale = Self.pageScale(
                width: proxy.size.width,
                room: proxy.size.height - statusBarBottom,
                textGrowth: bodySize / 17
            )
            // **One layout in one scroll view, never a `ViewThatFits` of the page and a
            // scrolling copy.** That pair crashed onboarding's building page (Sentry PIXFIN-A):
            // SwiftUI measured the scrolling copy on a background thread while the page was
            // animating, built its views there, and Swift 6's main-actor check stopped the app.
            // The layout is at least the screen's height, so wherever the words fit it is the
            // page it always was and does not scroll; at the accessibility text sizes, where
            // they do not, it is as tall as they need (`leastHeight`), the photograph has no
            // room left, and the page scrolls.
            ScrollView {
                PaywallPlansLayout(
                    photoTop: screenTop,
                    statusBarBottom: statusBarBottom,
                    plansGap: Metrics.plansGap * pageScale,
                    minTopGap: Metrics.minTopGap * pageScale,
                    minPhotoHeight: Metrics.minPhotoHeight * pageScale
                ) {
                    PaywallParkScene(
                        companion: store.drawnCompanion,
                        journeyID: store.drawnCompanionJourneyID,
                        name: store.chosenSpecies == nil ? "" : store.chosenName ?? "",
                        reduceMotion: reduceMotion
                    )
                    upperContent(pageScale: pageScale)
                    lowerContent(pageScale: pageScale)
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            // No soft edge under the navigation bar: it blurred the photograph's top into a
            // smear, and the page only scrolls at the largest text sizes, where the photograph is
            // gone anyway.
            .scrollEdgeEffectHidden(true, for: .top)
            // The photograph reaches up past the layout's top when the page starts under the
            // navigation bar: a scroll view's clipping would cut it.
            .scrollClipDisabled()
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

    /// The headline and the plans, which hang under the photograph.
    private func upperContent(pageScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            headline

            plans(pageScale: pageScale)
                .padding(.top, 14 * pageScale)
        }
        .modifier(PaywallPlansColumn())
    }

    /// "Cancel anytime" and the purchase button, on the page's floor, the button clear of the
    /// home indicator; under it what the tap costs - "7 days free, then $44.99 a year. Cancel
    /// anytime." - and under that the small print, Terms · Privacy · Redeem a code.
    ///
    /// **The terms are where Brainrot has nothing**, and that is the one place this page parts
    /// from it: App Store Guideline 3.1.2 and California's automatic renewal law both want what a
    /// subscription costs, and the legal links, beside the button that buys it. They cost the
    /// photograph two or three lines of height.
    private func lowerContent(pageScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            reassurance(pageScale: pageScale)

            purchaseButton(pageScale: pageScale)
                .padding(.top, 16 * pageScale)

            renewalTerms
                .padding(.top, 10 * pageScale)

            PaywallSmallPrint(
                store: store,
                redeemAccessibilityIdentifier: AccessibilityID.Paywall.redeemCode
            )
            .padding(.top, 6 * pageScale)
        }
        .modifier(PaywallPlansColumn())
        .padding(.bottom, max(Metrics.bottomPadding * pageScale, homeIndicatorOverlap))
    }

    // MARK: The headline

    /// Brainrot's "Choose your Brainrot Plan", as "Choose your" over "Pixfin Plan", the second
    /// line in the accent as Brainrot colours its own. The same for every reader: the companion
    /// rides the button, and swims on the photograph's phone.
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
        case .yearly:                     store.yearlyPerMonthPrice
        case .monthly:                    store.productInfos[.monthly]?.displayPrice
        case .lifetime, .yearlyDiscount:  nil
        }
    }

    /// Only while the price fetch has failed: a fetch that never lands would otherwise strand the
    /// cards on their skeletons until relaunch. It costs the photograph a little height in that
    /// case alone.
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

    // MARK: Cancel anytime

    /// Brainrot's "🧠 Cancel anytime", with Pixfin's fish where Brainrot puts its brain, saying
    /// "No payments due now" while the yearly plan's free week can be started - the line under
    /// the button already says the subscription can be cancelled. Anywhere else a payment is due
    /// on the tap, so it says "Cancel anytime" there, and before StoreKit has answered. When the
    /// last action has something to say, that takes its place instead: the message lands where
    /// the reader just tapped, and the page does not grow under them.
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
                Text(isPaymentDueNow ? "Paywall.Plans.CancelAnytime" : "Paywall.Plans.NoPaymentDue", bundle: .module)
                    .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Paywall.cancelAnytime)
        }
    }

    // MARK: The terms

    /// What the tap costs for the plan picked (`State.renewalTerms`), on a line of its own over
    /// the small print. Nothing until StoreKit has priced the plan.
    @ViewBuilder
    private var renewalTerms: some View {
        if let terms = store.renewalTerms {
            terms.text
                .paywallFont(.footnote)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Paywall.renewalTerms)
        }
    }

    /// Whether the tap charges today: anything but the yearly plan with its free week, and while
    /// StoreKit has not said, since "No payments due now" must never be guessed.
    private var isPaymentDueNow: Bool {
        if case .yearlyTrial = store.renewalTerms { return false }
        return true
    }

    // MARK: The purchase button

    /// **Brainrot's "Continue"**, whichever plan is picked, as the pages before it say: the plan
    /// cards above say what the tap costs, and Apple's sheet confirms it and the free week. The companion rides it as a picture (`ChosenCreatureLabel`). It does not pulse.
    ///
    /// **It grows with the page on an iPad**, its words, its height and the creature with them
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
        // The creature the button carries, in words, for VoiceOver: the sprite is decorative.
        // Empty, and so silent, when nothing was chosen.
        .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
        .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)
    }
}

// MARK: - The layout

/// The prices page's arrangement: the photograph from the screen's top edge, the headline and the
/// plans hanging under it, and "Cancel anytime" and the button standing on the page's floor. The
/// navigation bar and the status bar sit over the photograph's top.
///
/// **The room goes to the photograph.** The words take their own heights and the least gap
/// between the plans and "Cancel anytime", and the photograph takes what is left above them, up to
/// its tallest shape (`maxPhotoHeightToWidth`); past that the gap above "Cancel anytime" widens.
/// Where less than `minPhotoHeight` of it would show under the status bar the page draws none,
/// and the headline stands on the plans' gap as the words did before.
///
/// **The height asked for is the words' own**, with the least gaps between them, so the page
/// reads as fitting exactly when the words do, and scrolls only then.
struct PaywallPlansLayout: Layout {

    /// Where the photograph, the first subview, starts, measured down from the layout's top: the
    /// screen's top edge. Negative when the layout starts lower than the screen's top.
    let photoTop: CGFloat
    /// Where the status bar ends, measured down from the layout's top: the headline never starts
    /// above it, and the photograph counts only what shows below it.
    let statusBarBottom: CGFloat
    /// The least between the plans, the second subview, and "Cancel anytime", the third.
    let plansGap: CGFloat
    /// The least between the status bar and the headline, with no photograph.
    let minTopGap: CGFloat
    /// The least of the photograph that has to show under the status bar for it to be drawn.
    let minPhotoHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        // Each subview by its own index: `subviews[1...]` picks `LayoutSubviews`'
        // `subscript(indices:)`, which takes the open range as a sequence with no end, reads past
        // the last subview and traps.
        let ownHeight = ProposedViewSize(width: proposal.width, height: nil)
        let words = [subviews[1], subviews[2]].map { $0.sizeThatFits(ownHeight) }
        let height = leastHeight(upperHeight: words[0].height, lowerHeight: words[1].height)
        let width = proposal.width ?? words.map(\.width).max() ?? 0
        guard let proposed = proposal.height, proposed.isFinite else {
            return CGSize(width: width, height: height)
        }
        return CGSize(width: width, height: max(proposed, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let ownHeight = ProposedViewSize(width: bounds.width, height: nil)
        let upper = subviews[1].sizeThatFits(ownHeight)
        let lower = subviews[2].sizeThatFits(ownHeight)
        let parts = arrangement(
            height: bounds.height,
            width: bounds.width,
            upperHeight: upper.height,
            lowerHeight: lower.height
        )
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + photoTop),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: parts.photoHeight)
        )
        for (subview, top, height) in [
            (subviews[1], parts.upperTop, upper.height),
            (subviews[2], parts.lowerTop, lower.height),
        ] {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + top),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        }
    }

    /// The least the page can be, around words of the given heights: the headline the least gap
    /// under the status bar, and the least gap between the plans and "Cancel anytime". The page
    /// scrolls past the screen when it needs more than that, and then has no photograph.
    func leastHeight(upperHeight: CGFloat, lowerHeight: CGFloat) -> CGFloat {
        max(0, statusBarBottom) + minTopGap + upperHeight + plansGap + lowerHeight
    }

    /// Where the parts go, measured down from the layout's top.
    struct Arrangement: Equatable {
        /// How tall the photograph is drawn, from `photoTop`: 0 for none.
        let photoHeight: CGFloat
        /// Where the headline starts: where the photograph ends, or, with none, as low as the
        /// least gap over "Cancel anytime" allows.
        let upperTop: CGFloat
        /// Where "Cancel anytime" starts, on the floor.
        let lowerTop: CGFloat
    }

    /// The arrangement for a layout `height` tall and `width` wide, around words of the given
    /// heights.
    func arrangement(
        height: CGFloat,
        width: CGFloat,
        upperHeight: CGFloat,
        lowerHeight: CGFloat
    ) -> Arrangement {
        let lowerTop = height - lowerHeight
        // The lowest the headline can start: the plans the least gap over "Cancel anytime".
        let lowestUpperTop = lowerTop - plansGap - upperHeight
        let photoHeight = min(lowestUpperTop - photoTop, width * PaywallPlansPage.Metrics.maxPhotoHeightToWidth)
        guard photoTop + photoHeight - max(0, statusBarBottom) >= minPhotoHeight else {
            return Arrangement(photoHeight: 0, upperTop: lowestUpperTop, lowerTop: lowerTop)
        }
        // The headline starts where the photograph ends, on its faded foot.
        return Arrangement(photoHeight: photoHeight, upperTop: photoTop + photoHeight, lowerTop: lowerTop)
    }
}

/// The prices page's column: the screen's width less its margins, and no wider than
/// `Metrics.maxContentWidth` on an iPad, centred - both at the page's scale. The headline and the
/// plans take it under the photograph, and the rest takes it on the floor.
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
    /// would make that card taller than the other, and take the height from the photograph.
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
