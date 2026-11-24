import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import Diver
import Foundation
import Models
import SharedUI
import SwiftUI

// MARK: - What the offer says

/// The numbers the special offer draws: StoreKit's prices for the reader's storefront - the
/// discounted yearly plan's price, and twelve months of the monthly plan struck beside it - and
/// the saving the card claims against the monthly plan.
///
/// **The saving is measured against the monthly plan, and the struck price is twelve months of
/// it, so the two describe one comparison.** $22.99 a year against Monthly's $9.99 × 12 =
/// $119.88: 80.8% less. Against the $44.99 yearly plan the same price is only 49% less, so
/// "80% off" beside a struck $44.99 would be the mismatch both of the offers this one was
/// modelled on make - a percentage off one price beside another price struck through.
///
/// **Always 80%, by product call, never worked out from the prices.** It was worked out and
/// rounded down, which read 79 on a test phone whose StoreKit prices arrived without their
/// cents, and could land a point either side of 80 in a storefront whose two prices Apple sets
/// separately. Fixed, the claim is true only while the offer costs at most a fifth of twelve
/// months of Monthly, so each storefront's prices have to keep it there.
struct PaywallSpecialOffer: Equatable {

    /// The saving the card claims: 0.8, drawn as "80%" in the reader's language. A storefront
    /// whose prices make the saving less has its prices changed, never this.
    static let discount: Decimal = 0.8

    /// The discounted yearly plan's price - "$22.99" - billed once a year.
    let yearlyPrice: String
    /// Twelve months of the monthly plan - "$119.88", "€119,88" - struck beside `yearlyPrice`:
    /// StoreKit's monthly price times twelve, formatted by that product's own style, so it is in
    /// the storefront's currency and the storefront's way of writing it. Never parsed back out
    /// of `displayPrice`.
    let monthlyForAYear: String
    /// The trial duration for an eligible Apple ID, as reported by StoreKit.
    let freeTrialDuration: DateComponents?

    init(offer: SubscriptionProductInfo, monthly: SubscriptionProductInfo) {
        self.yearlyPrice = offer.displayPrice
        self.monthlyForAYear = (monthly.price * 12).formatted(monthly.priceFormatStyle)
        self.freeTrialDuration = offer.freeTrialDuration
    }
}

// MARK: - The screen

/// **The special offer**: the yearly plan at its discounted price, over the whole paywall, after
/// every cancel at Apple's payment sheet, from either plan (`PaywallFeature.opensSpecialOffer`).
/// Brainrot's exit offer, made Pixfin's.
///
/// - **Nothing saying the offer goes away once closed**, where Brainrot says "ONE TIME OFFER":
///   it comes back on the next cancel, so that would not be true.
/// - **No title over it**: the card is the headline. "SPECIAL OFFER" stood over it until
///   2026-11-05.
/// - **A coral card, "80% off"**, with gold sparkles round it, the saving against the monthly plan
///   (`PaywallSpecialOffer`) and nothing else, as Brainrot's "33% off" card reads.
/// - **Twelve months of the monthly plan struck beside the offer's price a year**
///   ("~~€119,88~~ €22,99/year"), and under it "80% less than monthly rate!" - the same
///   comparison the card's percentage makes, said in words.
/// - **Pixfin under the price**, cheering: "My best deal ever: 80% off! Let's keep the journey
///   going with {name}.", the same saving the card claims, and the creature chosen for the next
///   tank ("… going together." with nobody chosen, from the resubscribe banner).
/// - **"🐠 Cancel anytime" over one button, "Claim my 80% off"**, the paywall's deep-blue capsule
///   (`PaywallPrimaryButtonStyle`), the companion's disc on it as on the prices page's; an error
///   or a restore's answer takes the line's place. Brainrot's second button, "I'd rather pay full
///   price", is the one thing deliberately not copied: the way back is the close button at the
///   top trailing corner, which says nothing about the reader.
/// - **The terms under it**: the free trial duration and the year's price, or how it renews for
///   an Apple ID with no free trial left, and under that Terms · Privacy · Restore · Redeem
///   (`PaywallSmallPrint`), as under the prices page's button.
///
/// **Over the paywall's own Open Water** (`PaywallBackdrop`), as the gift in front of it is: pale
/// aqua in Light, deep navy in Dark, with the over-water ink. It was drawn over `firefly-dusk`'s
/// purple until 2026-11-05; the resubscribe banner still is (`PaywallSpecialOfferStyle`).
///
/// **Laid over the paywall rather than presented from it** (`PaywallView`), so it goes up the
/// moment a cancel lands, whatever Apple's sheet is still doing on its way down.
struct PaywallSpecialOfferScreen: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool

    /// The body style's size at the reader's text size, against its 17 pt at the default size,
    /// which the iPad's enlargement allows for (`PaywallPageScale`). Not `private`: a private
    /// stored property with a value of its own makes the memberwise initializer private too,
    /// out of reach of the paywall that lays the offer over itself.
    @ScaledMetric(relativeTo: .body) var bodySize: CGFloat = 17

    /// How long the offer takes to rise over the paywall and to go back down.
    static let moveDuration: Double = 0.35

    enum Metrics {
        static let horizontalMargin: CGFloat = 20
        /// The column's widest, on an iPad, as the prices page's.
        static let maxContentWidth: CGFloat = 520
        /// The room under the navigation bar the screen wants at its phone size: what it is
        /// drawn larger against on an iPad (`PaywallPageScale`).
        static let scaleReferenceHeight: CGFloat = 640
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let pageScale = PaywallPageScale.scale(
                    width: proxy.size.width,
                    room: proxy.size.height,
                    referenceRoom: Metrics.scaleReferenceHeight,
                    textGrowth: bodySize / 17
                )
                // The whole offer on one screen wherever it fits, its button on the floor and
                // its plan centred above that; at the accessibility text sizes, where it does
                // not, it scrolls.
                //
                // **One scroll view, never a `ViewThatFits` of the offer and a scrolling copy.**
                // That pair crashed onboarding's building page (Sentry PIXFIN-A): SwiftUI
                // measured the scrolling copy on a background thread while the page was
                // animating, built its views there, and Swift 6's main-actor check stopped the
                // app. At least the screen's height, the column's spacers place the plan and
                // the button as they did without a scroll view.
                ScrollView {
                    PaywallSpecialOfferContent(store: store, reduceMotion: reduceMotion)
                        .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .environment(\.paywallPageScale, pageScale)
            }
            .background(PaywallBackdrop())
            .overlay {
                if store.isLoading {
                    ProgressView()
                        .controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                } else if store.specialOffer == nil {
                    // Only opened on its own, from the resubscribe banner: over the prices it goes
                    // up once they are in. Until they are, a spinner, and the retry if they fail.
                    PaywallSpecialOfferPriceWait(store: store)
                }
            }
            .toolbar {
                // **At the trailing end**, where a close button is looked for.
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.specialOfferCloseTapped)
                    }
                    .disabled(store.isLoading || store.isPresentingRedeemCode)
                    .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferClose)
                }
            }
            // The bar's controls in the over-water ink, as on the paywall's pages.
            .sceneOverlayNavigationBarStyle()
            // Terms and Privacy push here, on the offer's own stack, where they can be seen:
            // the paywall's stack is under the offer (`State.offerLegalDocument`).
            .navigationDestination(item: $store.offerLegalDocument) { document in
                LegalDocumentView(document: document)
            }
        }
        // Open Water is bright in Light, so the ink over it is dark there and white in Dark.
        .sceneOverlayBackdrop(brightInLightMode: true)
        // A modal screen, so VoiceOver stays inside it.
        .accessibilityAddTraits(.isModal)
    }
}

/// What the offer draws before StoreKit has priced it, when it is opened on its own from the
/// resubscribe banner: a spinner while the fetch is out, and the paywall's own retry once it has
/// failed. In the over-water ink.
private struct PaywallSpecialOfferPriceWait: View {

    @Bindable var store: StoreOf<PaywallFeature>

    var body: some View {
        if store.priceLoadState == .failed {
            Button {
                store.send(.retryProductsTapped)
            } label: {
                Label {
                    Text("Paywall.Price.LoadFailed", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            }
            .buttonStyle(.plain)
            .sceneOverlayForegroundStyle()
            .accessibilityIdentifier(AccessibilityID.Paywall.retryPrices)
        } else {
            ProgressView()
                .controlSize(.large)
        }
    }
}

/// The offer's column: everything but the navigation bar and the water. `internal` so the
/// snapshot suite can draw it at a device's size behind `PaywallBackdrop`, the way
/// `PaywallSpecialOfferScreen` does.
struct PaywallSpecialOfferContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool

    @Environment(\.paywallPageScale) private var pageScale
    @Environment(\.locale) private var locale
    @AccessibilityFocusState private var isTitleFocused: Bool

    /// The card's line at the default text size. It grows with the reader's text and shrinks to
    /// fit the card before it would wrap: "80 % Rabatt" is half as long again as "80% off". Not
    /// `private`, for the reason `PaywallSpecialOfferScreen.bodySize` is not: the snapshot suite
    /// builds this column itself.
    @ScaledMetric(relativeTo: .largeTitle) var discountSize: CGFloat = 64

    var body: some View {
        // The reducer only puts the offer up once it is priced, and the prices cannot change
        // under it, since a new fetch only follows a failed one. Nothing is drawn otherwise.
        if let offer = store.specialOffer {
            VStack(spacing: 0) {
                // The screen's title, so VoiceOver's focus lands on it as the offer rises.
                PaywallSpecialOfferDiscountCard(size: discountSize)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                    .padding(.top, 30 * pageScale)
                    .padding(.horizontal, 36 * pageScale)

                price(offer)
                    .padding(.top, 28 * pageScale)

                diver
                    .padding(.top, 20 * pageScale)

                // The room left goes between the price and the button, which stands on the
                // page's floor. In the scrolling fallback it takes only its least.
                Spacer(minLength: 28 * pageScale)

                reassurance
                    .padding(.bottom, 10 * pageScale)

                claimButton

                terms(offer)
                    .padding(.top, 10 * pageScale)

                PaywallSmallPrint(
                    store: store,
                    termsIdentifier: AccessibilityID.Paywall.specialOfferTermsLink,
                    privacyIdentifier: AccessibilityID.Paywall.specialOfferPrivacyLink,
                    restoreIdentifier: AccessibilityID.Paywall.specialOfferRestore,
                    redeemIdentifier: AccessibilityID.Paywall.specialOfferRedeemCode
                )
                .padding(.top, 6 * pageScale)
            }
            .padding(.top, 8 * pageScale)
            .padding(.bottom, 16 * pageScale)
            .frame(maxWidth: PaywallSpecialOfferScreen.Metrics.maxContentWidth * pageScale)
            .padding(.horizontal, PaywallSpecialOfferScreen.Metrics.horizontalMargin * pageScale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // On the column's own container, so the controls inside keep their ids.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.Paywall.specialOffer)
            .onAppear { isTitleFocused = true }
        }
    }

    // MARK: The price

    /// "~~€119,88~~ €22,99/year": twelve months of the monthly plan struck beside the offer's
    /// price a year, and under it "80% less than monthly rate!", the card's saving in words.
    /// The price line is read to VoiceOver as one sentence, since a strikethrough is not read
    /// at all.
    private func price(_ offer: PaywallSpecialOffer) -> some View {
        VStack(spacing: 6 * pageScale) {
            HStack(alignment: .firstTextBaseline, spacing: 8 * pageScale) {
                Text(verbatim: offer.monthlyForAYear)
                    .strikethrough()
                    .paywallFont(.title2, weight: .bold)
                Text("Paywall.SpecialOffer.PerYear \(offer.yearlyPrice)", bundle: .module)
                    .paywallFont(.title2)
            }
            .sceneOverlayForegroundStyle()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Paywall.SpecialOffer.Price.Accessibility \(offer.yearlyPrice) \(offer.monthlyForAYear)", bundle: .module))
            .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferPrice)

            Text("Paywall.SpecialOffer.Saving \(Text(PaywallSpecialOffer.discount, format: .percent.precision(.fractionLength(0))))", bundle: .module)
                .paywallFont(.body, weight: .medium)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferSaving)
        }
    }

    // MARK: Pixfin

    /// Pixfin's canvas at the phone size, as on the gift in front of the offer.
    static let diverWidth: CGFloat = 120

    /// Pixfin cheering the deal on and naming who it is for. Its line comes in a word at a time,
    /// whole under Reduce Motion (which the snapshot suite passes too).
    private var diver: some View {
        DiverWithLine(
            line: .specialOfferDeal(
                discount: PaywallSpecialOffer.discount,
                name: store.chosenName ?? store.chosenSpecies?.defaultCompanionName
            ),
            pose: .highFive,
            expression: .cheering,
            reveals: !reduceMotion,
            diverWidth: Self.diverWidth * pageScale
        )
    }

    // MARK: The button

    /// The offer's purchase button: Apple's sheet for the discounted yearly plan. The companion rides
    /// it, as it rides the prices page's (`ChosenCreatureLabel`), and it grows with the screen
    /// on an iPad.
    private var claimButton: some View {
        Button {
            store.send(.specialOfferClaimTapped)
        } label: {
            ChosenCreatureLabel(
                species: store.chosenSpecies,
                title: Text("Paywall.SpecialOffer.Claim \(Text(PaywallSpecialOffer.discount, format: .percent.precision(.fractionLength(0))))", bundle: .module),
                reduceMotion: reduceMotion,
                scale: pageScale
            )
            .paywallButtonLabel()
        }
        .buttonStyle(PaywallPrimaryButtonStyle())
        .disabled(!store.canStartStoreKitAction)
        // The creature the button carries, in words, for VoiceOver: the sprite is decorative.
        .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
        .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferClaim)
    }

    // MARK: The terms

    /// "14 days free, then $22.99 a year" for the two-week trial, or the renewal price for
    /// an Apple ID with no trial available.
    private func terms(_ offer: PaywallSpecialOffer) -> some View {
        let text: Text
        if let duration = offer.freeTrialDuration, let formattedDuration = formatTrialDuration(duration) {
            text = Text("Paywall.SpecialOffer.Trial \(formattedDuration) \(offer.yearlyPrice)", bundle: .module)
        } else {
            text = Text("Paywall.SpecialOffer.Renews \(offer.yearlyPrice)", bundle: .module)
        }
        return text
            .paywallFont(.footnote, weight: .medium)
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferTerms)
    }

    private func formatTrialDuration(_ duration: DateComponents) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .month, .year]
        formatter.unitsStyle = .full
        return formatter.string(from: duration)
    }

    // MARK: Cancel anytime

    /// "🐠 Cancel anytime" over the button, as on the prices page, or in its place what the last
    /// tap left: "Purchase canceled." after backing out of Apple's sheet again, in red as on the
    /// prices page, or a restore's answer.
    @ViewBuilder
    private var reassurance: some View {
        if let errorMessage = store.errorMessage {
            Text(errorMessage.textKey, bundle: .module)
                .paywallFont(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.Paywall.errorMessage)
        } else if let restoreMessage = store.restoreMessage {
            Text(restoreMessage.textKey, bundle: .module)
                .paywallFont(.footnote)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(spacing: 6 * pageScale) {
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Text("Paywall.Plans.CancelAnytime", bundle: .module)
                    .sceneOverlayForegroundStyle()
            }
            .paywallFont(.body, weight: .medium)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferCancelAnytime)
        }
    }
}

// MARK: - The saving

/// "80% off" on a coral card with sparkles round it, after Brainrot's "33% off" card: the one
/// number the offer is about, black-heavy and rounded, white on coral. Coral because it is the
/// sale colour that stands off the paywall's blue water in both appearances, where the
/// reference's near-black read heavy on the pale aqua and vanished into the navy, and the
/// accent blue would melt into either; the deep end of the gradient keeps the white line above
/// the 3:1 large-text floor. The sparkles are gold.
///
/// The card carries a deeper bottom edge, the same lip the prices page's plan cards have, so it
/// reads as a solid thing rather than a label. Not a control, so one element for VoiceOver, read
/// as the line it shows - and the screen's heading, now that "Special offer" is gone.
struct PaywallSpecialOfferDiscountCard: View {

    /// The line's size at the reader's text size, before the page's scale.
    let size: CGFloat

    @Environment(\.paywallPageScale) private var pageScale

    /// The card's corner at the page's phone size.
    static let cornerRadius: CGFloat = 30
    /// How much deeper the card's bottom edge is than the card.
    static let lipDepth: CGFloat = 6

    /// Coral, lighter at the top. The same in both appearances: a sale colour that flipped with
    /// the theme would stop being one.
    static let top = Color(red: 0.98, green: 0.38, blue: 0.30)
    static let bottom = Color(red: 0.90, green: 0.25, blue: 0.22)
    /// The deeper bottom edge, a shade under the card.
    static let lip = Color(red: 0.66, green: 0.14, blue: 0.13)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius * pageScale, style: .continuous)
        Text("Paywall.SpecialOffer.Discount \(Text(PaywallSpecialOffer.discount, format: .percent.precision(.fractionLength(0))))", bundle: .module)
            .font(.system(size: size * pageScale, weight: .black, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(.white)
            .padding(.vertical, 30 * pageScale)
            .padding(.horizontal, 24 * pageScale)
            .frame(maxWidth: .infinity)
            .background {
                shape.fill(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom))
            }
            .background {
                shape.fill(Self.lip).offset(y: Self.lipDepth * pageScale)
            }
            .padding(.bottom, Self.lipDepth * pageScale)
            .shadow(color: Self.lip.opacity(0.3), radius: 18 * pageScale, y: 8 * pageScale)
            .overlay { sparkles }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferDiscount)
    }

    /// Four sparkles round the card's corners and edges: a large one over the top-left corner,
    /// a small one off the left edge, one over the bottom-right corner, and a small one off the
    /// right edge. Gold, the colour of a sparkle and warm beside the coral, with the small right
    /// one a paler gold, where black read as a hole in the water and vanished on the navy.
    /// Decorative.
    private var sparkles: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                sparkle(36).position(x: w * 0.02, y: h * 0.02)
                sparkle(20).position(x: -w * 0.09, y: h * 0.48)
                sparkle(30).position(x: w * 1.0, y: h * 0.92)
                sparkle(22, color: Self.paleGold).position(x: w * 1.07, y: h * 0.25)
            }
        }
        .accessibilityHidden(true)
    }

    /// The sparkles' gold and its paler partner, the same in both appearances.
    static let gold = Color(red: 1.0, green: 0.72, blue: 0.16)
    static let paleGold = Color(red: 1.0, green: 0.84, blue: 0.42)

    private func sparkle(_ pointSize: CGFloat, color: Color = gold) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: pointSize * pageScale, weight: .bold))
            .foregroundStyle(color)
            // A soft glow, so the gold holds its edge against the pale aqua.
            .shadow(color: Self.gold.opacity(0.45), radius: 4 * pageScale)
    }
}

// MARK: - The water

/// What the tank's resubscribe banner borrows from the offer it opens: the water the offer was
/// drawn over until 2026-11-05, which the banner keeps, and the saving, so the two never claim
/// different numbers.
public enum PaywallSpecialOfferStyle {

    /// The saving the offer's card claims against the monthly plan (`PaywallSpecialOffer.discount`).
    public static var discount: Decimal { PaywallSpecialOffer.discount }

    /// The journey the offer's water is drawn from, `firefly-dusk`.
    ///
    /// A `Journey` is `Sendable`, so a nonisolated static serves the banner's view.
    public static let journey: Journey = {
        let repository = BundledJourneyRepository()
        return repository.journey(id: journeyID) ?? repository.defaultJourney(for: .satoyama)
    }()

    static let journeyID = "firefly-dusk"

    /// The keyframe's point in the journey the offer draws: the paywall's own and the new-tank
    /// pickers'.
    public static let progress: Double = 0.6
}
