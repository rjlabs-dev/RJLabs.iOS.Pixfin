import ComposableArchitecture
import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The prices: Brainrot's main paywall page, the guided flow's last and the standard sheet's
/// only one. A photograph of a hand holding an iPhone on a park path from the screen's top edge,
/// the reader's companion swimming on its screen (`PaywallParkScene`), the headline "Unlock
/// Pixfin to reach your step goal" and the two plan cards under it, and "Cancel anytime" and the
/// purchase button on the page's floor, clear of the home indicator, with what the tap costs
/// under it and Terms, Privacy and Restore under that (`PaywallSmallPrint`). The photograph's
/// right side carries a walking-motivation caption, and the back arrow in the navigation bar
/// returns to the walk page (`State.previousGuidedStep`).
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
/// **The plan cards are radio rows** (`PaywallPlanCard`): a radio, the plan's name over a line
/// on what it costs, and the billed price over its period, with an orange badge on the
/// preselected yearly card's top edge. A cancel at Apple's sheet opens the special offer over
/// the whole page (`PaywallSpecialOfferScreen`) rather than changing anything on it.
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
                        reduceMotion: reduceMotion,
                        captionTopInset: max(0, statusBarBottom - screenTop)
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
    /// anytime." - and under that the small print, Terms · Privacy · Restore.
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

            PaywallSmallPrint(store: store)
            .padding(.top, 6 * pageScale)
        }
        .modifier(PaywallPlansColumn())
        .padding(.bottom, max(Metrics.bottomPadding * pageScale, homeIndicatorOverlap))
    }

    // MARK: The headline

    /// "Unlock Pixfin" over "to reach your step goal", after Cal AI's "Unlock Cal AI to reach
    /// your goals faster", the first line in the accent. No "faster": nothing on the page backs
    /// it. The same for every reader: the companion rides the button, and swims on the
    /// photograph's phone.
    /// The page's title, so it takes VoiceOver's focus when the page arrives.
    private var headline: some View {
        let unlock = Text("Paywall.Plans.Hero.UnlockPixfin", bundle: .module).foregroundStyle(.tint)
        return Text("Paywall.Plans.Hero.Unlock \(unlock)", bundle: .module)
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
        VStack(spacing: 12 * pageScale) {
            ForEach(PaywallFeature.offeredPlans, id: \.self) { plan in
                PaywallPlanCard(
                    plan: plan,
                    price: store.productInfos[plan]?.displayPrice,
                    perMonth: plan == .yearly ? store.yearlyPerMonthPrice : nil,
                    isTrialAvailable: plan == .yearly && store.isYearlyTrialAvailable,
                    savingPercent: plan == .yearly ? store.yearlySavingPercent : nil,
                    isSelected: store.selectedPlan == plan,
                    onTap: { store.send(.planSelected(plan)) }
                )
            }

            priceLoadRetry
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
    /// on the tap, so it says "Cancel anytime" for yearly without a trial, and before StoreKit
    /// has answered. Monthly hides this line while preserving its space. When the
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
                Text((store.selectedPlan == .monthly ? !store.isYearlyTrialAvailable : isPaymentDueNow) ? "Paywall.Plans.CancelAnytime" : "Paywall.Plans.NoPaymentDue", bundle: .module)
                    .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Paywall.cancelAnytime)
            // Keep the yearly message's dimensions so the photograph and cards do not move.
            .opacity(store.selectedPlan == .monthly ? 0 : 1)
            .accessibilityHidden(store.selectedPlan == .monthly)
        }
    }

    // MARK: The terms

    /// What the tap costs for the plan picked (`State.renewalTerms`), on a line of its own over
    /// the small print. Nothing until StoreKit has priced the plan.
    @ViewBuilder
    private var renewalTerms: some View {
        if let terms = store.renewalTerms {
            terms.text
                .paywallFont(.footnote, weight: .medium)
                .sceneOverlayForegroundStyle()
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

    /// **"Start my free trial" while the tap charges nothing today** - the yearly plan with its
    /// free week still to start, the same answer that draws "No payments due now" above it - and
    /// **"Continue"** for any other plan or state, since a trial the tap cannot start must never be
    /// promised. The plan cards say what the tap costs, and Apple's sheet confirms it. The
    /// companion rides it as a picture (`ChosenCreatureLabel`). It does not pulse.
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
                title: Text(isPaymentDueNow ? "Paywall.Guided.Continue" : "Paywall.Plans.StartTrial", bundle: .module),
                reduceMotion: reduceMotion,
                scale: pageScale
            )
            .paywallButtonLabel()
        }
        .buttonStyle(PaywallPrimaryButtonStyle())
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

/// One plan as a radio row: a radio, the plan's name over a line on what it costs, and the
/// billed price over its period - "$44.99" over "per year". The preselected yearly card carries
/// an orange badge on its top edge, "7 days free · Save 62%".
///
/// **The billed price is the big figure**, the amount Apple asks to be the most prominent; the
/// yearly plan's price a month rides the line under its name.
///
/// **A solid card with a thicker bottom edge**, the border's own colour, so the card reads as
/// something to press: the selected one in the accent over a pale accent fill, the other in grey
/// over the page's background. Solid rather than glass, since the radio and the words want a
/// steady ground over the park photograph's water.
///
/// **Every size is the page's scale times its own** (`paywallPageScale`), its type included: 1 on
/// a phone, and up to half as large again on an iPad.
struct PaywallPlanCard: View {

    let plan: SubscriptionPlan
    /// The plan's billed price - "$44.99", "$9.99" - or `nil` while StoreKit has not answered,
    /// which draws a skeleton.
    let price: String?
    /// The yearly plan's price a month, for the line under its name; `nil` on the monthly card.
    let perMonth: String?
    /// Whether the yearly plan's free week can be started, which the badge and the line under
    /// the name say.
    let isTrialAvailable: Bool
    /// The yearly plan's saving against twelve months of the monthly plan, for the badge.
    let savingPercent: Int?
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.paywallPageScale) private var pageScale

    /// The card's corner at the page's phone size.
    static let cornerRadius: CGFloat = 20
    /// Width-representative filler for the redacted skeleton - only its width shows.
    static let skeletonPrice = "$00.00"
    /// How much deeper the card's bottom edge is than its border.
    static let lipDepth: CGFloat = 5
    /// How far the badge reaches down over the card's top edge.
    static let badgeOverlap: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsBadge {
                badge
                    .padding(.leading, 18 * pageScale)
                    .padding(.bottom, -Self.badgeOverlap * pageScale)
                    // Over the card's top edge; taps on it fall through to the card.
                    .zIndex(1)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(AccessibilityID.Paywall.plansBanner)
            }

            card
        }
    }

    private var card: some View {
        Button(action: onTap) {
            HStack(spacing: 14 * pageScale) {
                radio

                VStack(alignment: .leading, spacing: 3 * pageScale) {
                    title
                    subtitle
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                priceColumn
            }
            .padding(.horizontal, 18 * pageScale)
            // The badge's overlap is added on top, so the row sits under it, not behind it.
            .padding(.top, (16 + (showsBadge ? Self.badgeOverlap : 0)) * pageScale)
            .padding(.bottom, 16 * pageScale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(Color(uiColor: .systemBackground))
                if isSelected {
                    shape.fill(Color.accentColor.opacity(0.08))
                }
            }
            .overlay {
                shape.strokeBorder(edge, lineWidth: 2.5 * pageScale)
            }
            // The thicker bottom edge: the border's colour, showing under the card.
            .background {
                shape.fill(edge).offset(y: Self.lipDepth * pageScale)
            }
            .padding(.bottom, Self.lipDepth * pageScale)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.Paywall.plan(plan))
        // Selection as a trait ("…, selected") rather than the decorative radio.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var showsBadge: Bool { plan == .yearly }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.cornerRadius * pageScale, style: .continuous)
    }

    private var edge: Color {
        isSelected ? .accentColor : Color(uiColor: .systemGray4)
    }

    // MARK: Badge

    /// "7 days free · Save 62%", uppercased by the view so VoiceOver reads the words rather than
    /// letters. The trial or the saving alone where only one is known, and "Most popular" before
    /// StoreKit has answered, so the badge holds its place.
    private var badge: some View {
        badgeText
            .paywallFont(.footnote, weight: .heavy)
            .textCase(.uppercase)
            .kerning(1 * pageScale)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, 6 * pageScale)
            .padding(.horizontal, 14 * pageScale)
            .background(Capsule().fill(Color.orange))
    }

    private var badgeText: Text {
        switch (isTrialAvailable, savingPercent) {
        case let (true, saving?):  Text("Paywall.Plan.Yearly.Badge.TrialSave \(saving)", bundle: .module)
        case let (false, saving?): Text("Paywall.Plan.Yearly.Badge.Save \(saving)", bundle: .module)
        case (true, nil):          Text("Paywall.Plan.Yearly.Badge.Trial", bundle: .module)
        case (false, nil):         Text("Paywall.Plan.Yearly.Popular", bundle: .module)
        }
    }

    // MARK: Row

    /// A filled ring in the accent while picked, an empty grey ring while not. Decorative - the
    /// selection is a trait on the card.
    private var radio: some View {
        let size = 28 * pageScale
        return ZStack {
            Circle()
                .strokeBorder(isSelected ? Color.accentColor : Color(uiColor: .systemGray4), lineWidth: 3 * pageScale)
            if isSelected {
                Circle()
                    .fill(Color.accentColor)
                    .padding(7 * pageScale)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// "Yearly", "Monthly": one word, where the special offer's card keeps "Yearly Plan". On one
    /// line, shrinking a little before it would wrap, so the two cards stay one height.
    private var title: some View {
        Text(plan == .monthly ? "Paywall.Plan.Monthly.Name" : "Paywall.Plan.Yearly.Name", bundle: .module)
            .paywallFont(.title3, weight: .bold)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    /// "7 days free, then $3.75/mo" on the yearly card, "No free trial" on the monthly one,
    /// wrapping onto a second line where it does not fit beside the price.
    private var subtitle: some View {
        Group {
            if plan == .monthly {
                Text("Paywall.Plan.Monthly.Subtitle", bundle: .module)
            } else if let perMonth {
                if isTrialAvailable {
                    Text("Paywall.Plan.Yearly.Subtitle.Trial \(perMonth)", bundle: .module)
                        .accessibilityLabel(Text("Paywall.Plan.Yearly.Subtitle.Trial.Accessibility \(perMonth)", bundle: .module))
                } else {
                    Text("Paywall.Plan.Yearly.Subtitle \(perMonth)", bundle: .module)
                        .accessibilityLabel(Text("Paywall.Plan.Yearly.Subtitle.Accessibility \(perMonth)", bundle: .module))
                }
            } else {
                Text("Paywall.Plan.Yearly.Subtitle \(Self.skeletonPrice)", bundle: .module)
                    .redacted(reason: .placeholder)
                    .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
            }
        }
        .paywallFont(.subheadline)
        .foregroundStyle(.secondary)
        // Wraps rather than truncating: a long language ("7 Tage gratis, danach $3.75/Monat")
        // takes a second line, which makes that card the taller one rather than cutting the
        // price off.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// "$44.99" over "per year": never wrapped - the price shrinks a little instead, in a long
    /// currency on the narrowest phone.
    private var priceColumn: some View {
        VStack(alignment: .trailing, spacing: 1 * pageScale) {
            Group {
                if let price {
                    Text(verbatim: price)
                } else {
                    Text(verbatim: Self.skeletonPrice)
                        .redacted(reason: .placeholder)
                        .accessibilityLabel(Text("Paywall.Price.Loading", bundle: .module))
                }
            }
            .paywallFont(.title2, weight: .heavy)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            Text(plan == .monthly ? "Paywall.Plan.Monthly.Period" : "Paywall.Plan.Yearly.Period", bundle: .module)
                .paywallFont(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}
