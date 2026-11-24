import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// The final guided page. Pixfin recaps the reader's last tank and introduces the chosen
/// creature above the plans (`PaywallDiverRecap`) while the purchase button and its terms sit at
/// the bottom. A general Pixfin headline introduces the plans for readers who have yet to choose
/// a companion.
struct PaywallPlansPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// Where the status bar ends, measured down from the page's top.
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
        /// The least between the status bar and the heading.
        static let minTopGap: CGFloat = 16
        /// The least under the last thing on the page, where no home indicator's strip keeps it
        /// off the screen's edge: an iPhone SE's.
        static let bottomPadding: CGFloat = 16
        /// The room under the status bar the page wants at its phone size, on an iPad's width.
        static let scaleReferenceHeight: CGFloat = 800
    }

    var body: some View {
        GeometryReader { proxy in
            let pageScale = Self.pageScale(
                width: proxy.size.width,
                room: proxy.size.height - statusBarBottom,
                textGrowth: bodySize / 17
            )
            let companion = store.chosenSpecies
            // **One layout in one scroll view, never a `ViewThatFits` of the page and a
            // scrolling copy.** That pair crashed onboarding's building page (Sentry PIXFIN-A):
            // SwiftUI measured the scrolling copy on a background thread while the page was
            // animating, built its views there, and Swift 6's main-actor check stopped the app.
            // The layout is at least the screen's height, so wherever the words fit it is the
            // page fits without scrolling. Larger text can expand the page as needed.
            ScrollView {
                PaywallPlansLayout(
                    topInset: max(0, statusBarBottom) + Metrics.minTopGap * pageScale,
                    plansGap: Metrics.plansGap * pageScale,
                    showsCompanion: companion != nil
                ) {
                    if let companion {
                        PaywallDiverRecap(
                            companion: companion,
                            companionVariantID: store.chosenVariantID,
                            companionName: store.chosenName ?? companion.defaultCompanionName,
                            recap: store.recap,
                            walkingChange: store.walkingChange,
                            reduceMotion: reduceMotion,
                            pageWidth: proxy.size.width,
                            isVisible: isSceneVisible,
                            focusedStep: focusedStep,
                            playSound: { store.send(.soundCued($0)) }
                        )
                        .id(companion.id)
                    } else {
                        headline.modifier(PaywallPlansColumn())
                    }
                    plans(pageScale: pageScale)
                        .modifier(PaywallPlansColumn())
                        .padding(.top, 14 * pageScale)
                    lowerContent(pageScale: pageScale)
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectHidden(true, for: .top)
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

    private var isSceneVisible: Bool {
        store.step == .plans && !store.isLoading && !store.isRestoring
            && !store.showsGift && !store.showsSpecialOffer
            && store.legalDocument == nil && !store.isPresentingRedeemCode
    }

    /// "Cancel anytime" and the purchase button, on the page's floor, the button clear of the
    /// home indicator; under it what the tap costs - "14 days free, then $44.99 a year. Cancel
    /// anytime." - and under that the small print, Terms · Privacy · Restore · Redeem.
    ///
    /// **The terms are where Brainrot has nothing**, and that is the one place this page parts
    /// from it: App Store Guideline 3.1.2 and California's automatic renewal law both want what a
    /// subscription costs, and the legal links, beside the button that buys it.
    private func lowerContent(pageScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            reassurance(pageScale: pageScale)

            purchaseButton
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
    /// it. The general headline is used when the reader has yet to choose a companion.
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
    /// cards on their skeletons until relaunch.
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
    /// "No payments due now" while the yearly plan's free trial can be started - the line under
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
            // Keep the yearly message's dimensions so the plans do not move.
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

    /// Whether the tap charges today: anything but the yearly plan with its free trial, and while
    /// StoreKit has not said, since "No payments due now" must never be guessed.
    private var isPaymentDueNow: Bool {
        if case .yearlyTrial = store.renewalTerms { return false }
        return true
    }

    // MARK: The purchase button

    /// The button names the action for the selected plan, with the billed price shown below.
    private var purchaseButton: some View {
        Button {
            store.send(.subscribeTapped)
        } label: {
            Text(isPaymentDueNow ? "Subscribe" : "Paywall.Plans.StartTrial", bundle: .module)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .paywallButtonLabel()
        }
        .buttonStyle(PaywallPrimaryButtonStyle())
        .disabled(!store.canStartStoreKitAction)
        .accessibilityIdentifier(AccessibilityID.Paywall.subscribe)
    }
}

// MARK: - The layout

/// The companion scene expands into the space above the plans and footer. With a plain heading,
/// the plans and purchase controls sit together in the middle of the available space.
struct PaywallPlansLayout: Layout {
    let topInset: CGFloat
    let plansGap: CGFloat
    let showsCompanion: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let ownHeight = ProposedViewSize(width: proposal.width, height: nil)
        let sizes = subviews.map { $0.sizeThatFits(ownHeight) }
        let height = leastHeight(
            headerHeight: sizes[0].height,
            plansHeight: sizes[1].height,
            footerHeight: sizes[2].height
        )
        let width = proposal.width ?? sizes.map(\.width).max() ?? 0
        guard let proposed = proposal.height, proposed.isFinite else {
            return CGSize(width: width, height: height)
        }
        return CGSize(width: width, height: max(proposed, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let ownHeight = ProposedViewSize(width: bounds.width, height: nil)
        let sizes = subviews.map { $0.sizeThatFits(ownHeight) }
        let parts = arrangement(
            height: bounds.height,
            headerHeight: sizes[0].height,
            plansHeight: sizes[1].height,
            footerHeight: sizes[2].height
        )
        for (subview, top, height) in [
            (subviews[0], parts.headerTop, parts.headerHeight),
            (subviews[1], parts.plansTop, sizes[1].height),
            (subviews[2], parts.footerTop, sizes[2].height),
        ] {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + top),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
        }
    }

    /// The height the page needs when it scrolls.
    func leastHeight(headerHeight: CGFloat, plansHeight: CGFloat, footerHeight: CGFloat) -> CGFloat {
        topInset + headerHeight + plansHeight + plansGap + footerHeight
    }

    struct Arrangement: Equatable {
        let headerTop: CGFloat
        let headerHeight: CGFloat
        let plansTop: CGFloat
        let footerTop: CGFloat
    }

    func arrangement(
        height: CGFloat,
        headerHeight: CGFloat,
        plansHeight: CGFloat,
        footerHeight: CGFloat
    ) -> Arrangement {
        let required = leastHeight(headerHeight: headerHeight, plansHeight: plansHeight, footerHeight: footerHeight)
        let extra = max(0, height - required)
        let headerTop = topInset + (showsCompanion ? 0 : extra / 2)
        let drawnHeaderHeight = headerHeight + (showsCompanion ? extra : 0)
        let plansTop = headerTop + drawnHeaderHeight
        return Arrangement(
            headerTop: headerTop,
            headerHeight: drawnHeaderHeight,
            plansTop: plansTop,
            footerTop: plansTop + plansHeight + plansGap
        )
    }
}

/// The prices page's column: the screen's width less its margins, and no wider than
/// `Metrics.maxContentWidth` on an iPad, centred at the page's scale.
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
/// an orange badge on its top edge, "14 days free · Save 62%".
///
/// **The billed price is the big figure**, the amount Apple asks to be the most prominent; the
/// yearly plan's price a month rides the line under its name.
///
/// **A solid card with a thicker bottom edge**, the border's own colour, so the card reads as
/// something to press: the selected one in the accent over a pale accent fill, the other in grey
/// over the page's background. The solid fill keeps the radio and text readable over the water.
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
    /// Whether the yearly plan's free trial can be started, which the badge and the line under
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
                    // The monthly plan has no line under its name: its price says it all.
                    if plan != .monthly {
                        subtitle
                    }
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

    /// "14 days free · Save 62%", uppercased by the view so VoiceOver reads the words rather than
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

    /// "Yearly", "Monthly": one word. On one line, shrinking a little before it would wrap, so the
    /// two cards stay one height.
    private var title: some View {
        Text(plan == .monthly ? "Paywall.Plan.Monthly.Name" : "Paywall.Plan.Yearly.Name", bundle: .module)
            .paywallFont(.title3, weight: .bold)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    /// "14 days free, then $3.75/mo" on the yearly card, wrapping onto a second line where it
    /// does not fit beside the price. The monthly card has none.
    private var subtitle: some View {
        Group {
            if let perMonth {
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
