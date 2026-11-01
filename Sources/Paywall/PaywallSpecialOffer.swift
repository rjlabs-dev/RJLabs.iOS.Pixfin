import AppDependencies
import ComposableArchitecture
import CreatureCarousel
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground

// MARK: - What the offer says

/// The numbers the special offer draws: StoreKit's prices for the reader's storefront - the
/// discounted yearly plan's price, that price a month, the monthly plan's price struck beside
/// it - and the saving the card claims against the monthly plan.
///
/// **The saving is measured against the monthly plan, and the struck price is the monthly
/// plan's, so the two describe one comparison.** $22.99 a year is $1.92 a month against
/// Monthly's $9.99: 80.8% less. Against the $44.99 yearly plan the same price is only 49% less,
/// so "80% off" beside a struck $44.99 would be the mismatch both of the offers this one was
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
    /// That price over twelve months - "$1.92" - by the product's own format style
    /// (`PaywallFeature.monthlyEquivalent(of:)`).
    let perMonth: String
    /// The monthly plan's price - "$9.99" - struck beside `perMonth`.
    let monthlyPrice: String
    /// Whether this Apple ID can start the offer's free days. An introductory offer is spent
    /// once per subscription group, and the offer shares its group with the yearly plan, so a
    /// reader who has had the free week, or the offer's three days, has none left.
    let isTrialAvailable: Bool

    init(offer: SubscriptionProductInfo, monthly: SubscriptionProductInfo) {
        self.yearlyPrice = offer.displayPrice
        self.perMonth = PaywallFeature.monthlyEquivalent(of: offer)
        self.monthlyPrice = monthly.displayPrice
        self.isTrialAvailable = offer.isTrialAvailable
    }
}

// MARK: - The screen

/// **The special offer**: the yearly plan at its discounted price, over the whole paywall, after
/// every cancel at Apple's payment sheet, from either plan (`PaywallFeature.opensSpecialOffer`).
/// Brainrot's exit offer, made Pixfin's.
///
/// - **"SPECIAL OFFER"** where Brainrot says "ONE TIME OFFER", and nothing saying the offer
///   goes away once closed: it comes back on the next cancel, so neither would be true.
/// - **A white card, "80% OFF" over "FOREVER"**, the saving against the monthly plan
///   (`PaywallSpecialOffer`). Forever because the discounted plan is a product of its own and
///   renews at its own price, not a first year's discount.
/// - **The monthly plan's price struck beside the offer's price a month**, the same comparison
///   the percentage makes.
/// - **The plan, Brainrot's card with "Lowest price ever" across its top** - true: the yearly
///   plan launched at $29.99 - and no check, since there is nothing to choose between.
/// - **One button**, the accent-tinted capsule every control that moves the paywall forward
///   takes, the companion's disc on it as on the prices page's. Brainrot's second button, "I'd
///   rather pay full price", is the one thing deliberately not copied: the way back is the close
///   button at the top trailing corner, which says nothing about the reader.
/// - **The terms under it**: the three free days and the year's price, or how it renews for an
///   Apple ID with no free trial left, with Terms and Privacy - then "Cancel anytime", where an
///   error takes its place.
///
/// **Over the water of `firefly-dusk`**, Satoyama's summer dusk: purple, as Brainrot's offer is,
/// with fireflies rising through it where Brainrot draws sparkles, and plainly a different place
/// from the reef the prices are drawn over, so the change of screen registers. Its words are
/// white in both appearances; the water is darkened at the top, where its light Light-mode stops
/// would otherwise leave white type thin.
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
            .background {
                PaywallSpecialOfferBackdrop(reduceMotion: reduceMotion)
            }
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
                    .disabled(store.isLoading)
                    .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferClose)
                }
            }
            // The bar's own controls white over the purple, in both appearances.
            .toolbarColorScheme(.dark, for: .navigationBar)
            // Terms and Privacy push here, on the offer's own stack, where they can be seen:
            // the paywall's stack is under the offer (`State.offerLegalDocument`).
            .navigationDestination(item: $store.offerLegalDocument) { document in
                LegalDocumentView(document: document)
            }
        }
        // The water is dark enough for white in both appearances, so the glass button's label
        // is white over it too.
        .sceneOverlayBackdrop(journeyID: PaywallSpecialOfferBackdrop.journeyID)
        // A modal screen, so VoiceOver stays inside it.
        .accessibilityAddTraits(.isModal)
    }
}

/// What the offer draws before StoreKit has priced it, when it is opened on its own from the
/// resubscribe banner: a spinner while the fetch is out, and the paywall's own retry once it has
/// failed. White, over the offer's water.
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
            .foregroundStyle(.white)
            .accessibilityIdentifier(AccessibilityID.Paywall.retryPrices)
        } else {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
        }
    }
}

/// The offer's column: everything but the navigation bar and the water. `internal` so the
/// snapshot suite can draw it at a device's size behind `PaywallSpecialOfferBackdrop`, the way
/// `PaywallSpecialOfferScreen` does.
struct PaywallSpecialOfferContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool

    @Environment(\.paywallPageScale) private var pageScale
    @AccessibilityFocusState private var isTitleFocused: Bool

    /// The card's two lines at the default text size. They grow with the reader's text and
    /// shrink to fit the card before they would wrap: "80 % RABATT" is half as long again as
    /// "80% OFF". Not `private`, for the reason `PaywallSpecialOfferScreen.bodySize` is not:
    /// the snapshot suite builds this column itself.
    @ScaledMetric(relativeTo: .largeTitle) var discountSize: CGFloat = 60
    @ScaledMetric(relativeTo: .title) var foreverSize: CGFloat = 30

    var body: some View {
        // The reducer only puts the offer up once it is priced, and the prices cannot change
        // under it, since a new fetch only follows a failed one. Nothing is drawn otherwise.
        if let offer = store.specialOffer {
            VStack(spacing: 0) {
                eyebrow

                card
                    .padding(.top, 14 * pageScale)
                    .padding(.horizontal, 24 * pageScale)

                price(offer)
                    .padding(.top, 20 * pageScale)

                // The plan centred between the price line and the button, by two spacers that
                // share the room between them equally once each has its least. In the scrolling
                // fallback both take only their least.
                Spacer(minLength: 28 * pageScale)

                PaywallSpecialOfferPlanCard(offer: offer)

                Spacer(minLength: 16 * pageScale)

                claimButton

                terms(offer)
                    .padding(.top, 10 * pageScale)

                reassurance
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

    // MARK: The eyebrow

    /// "SPECIAL OFFER", uppercased by the view so VoiceOver reads the words rather than letters.
    /// The screen's title, so VoiceOver's focus lands on it as the offer rises.
    private var eyebrow: some View {
        Text("Paywall.SpecialOffer.Eyebrow", bundle: .module)
            .paywallFont(.subheadline, weight: .semibold)
            .textCase(.uppercase)
            .kerning(1.5 * pageScale)
            .foregroundStyle(.white.opacity(0.9))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isTitleFocused)
    }

    // MARK: The card

    /// "80% OFF" over "FOREVER", black on white as Brainrot's card is. Showcase, not a control,
    /// so it is an opaque card rather than glass, and the same white in both appearances.
    private var card: some View {
        VStack(spacing: 2 * pageScale) {
            Text("Paywall.SpecialOffer.Discount \(Text(PaywallSpecialOffer.discount, format: .percent.precision(.fractionLength(0))))", bundle: .module)
                .font(.system(size: discountSize * pageScale, weight: .black))
            Text("Paywall.SpecialOffer.Forever", bundle: .module)
                .font(.system(size: foreverSize * pageScale, weight: .heavy))
        }
        .textCase(.uppercase)
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .foregroundStyle(.black)
        .padding(.vertical, 22 * pageScale)
        .padding(.horizontal, 16 * pageScale)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 24 * pageScale, style: .continuous)
                .fill(.white)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferDiscount)
    }

    // MARK: The price

    /// "~~$9.99~~ $1.92/month": the monthly plan's price struck beside the offer's own price a
    /// month, the comparison the card's percentage makes. Read to VoiceOver as one sentence,
    /// since a strikethrough is not read at all.
    private func price(_ offer: PaywallSpecialOffer) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8 * pageScale) {
            Text(verbatim: offer.monthlyPrice)
                .strikethrough()
                .paywallFont(.title3, weight: .semibold)
                .foregroundStyle(.white.opacity(0.65))
            Text("Paywall.Plan.PerMonth \(offer.perMonth)", bundle: .module)
                .paywallFont(.title, weight: .bold)
                .foregroundStyle(.white)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Paywall.SpecialOffer.Price.Accessibility \(offer.perMonth) \(offer.monthlyPrice)", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferPrice)
    }

    // MARK: The button

    /// The offer's one button: Apple's sheet for the discounted yearly plan. The companion rides
    /// it, as it rides the prices page's (`ChosenCreatureLabel`), and it grows with the screen
    /// on an iPad.
    private var claimButton: some View {
        Button {
            store.send(.specialOfferClaimTapped)
        } label: {
            ChosenCreatureLabel(
                species: store.chosenSpecies,
                title: Text("Paywall.SpecialOffer.Claim", bundle: .module),
                reduceMotion: reduceMotion,
                scale: pageScale
            )
            .paywallButtonLabel()
        }
        .glassButtonStyle(tint: .accentColor)
        .disabled(store.isLoading || store.isRestoring)
        // The creature the button carries, in words, for VoiceOver: the sprite is decorative.
        .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
        .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferClaim)
    }

    // MARK: The terms

    /// "3 days free, then $22.99 a year", or how the plan renews for an Apple ID whose free trial
    /// is spent - StoreKit's answer, which the offer always has by the time it is up. What the
    /// tap costs and when.
    ///
    /// With Terms and Privacy beside it (`PaywallPurchaseTerms`): the resubscribe banner opens
    /// the offer on its own, so for that reader no other page of the paywall carries them.
    private func terms(_ offer: PaywallSpecialOffer) -> some View {
        PaywallPurchaseTerms(
            store: store,
            sentence: offer.isTrialAvailable
                ? Text("Paywall.SpecialOffer.Trial \(offer.yearlyPrice)", bundle: .module)
                : Text("Paywall.SpecialOffer.Renews \(offer.yearlyPrice)", bundle: .module),
            sentenceIdentifier: AccessibilityID.Paywall.specialOfferTerms,
            termsIdentifier: AccessibilityID.Paywall.specialOfferTermsLink,
            privacyIdentifier: AccessibilityID.Paywall.specialOfferPrivacyLink,
            isOnOfferWater: true
        )
    }

    // MARK: Cancel anytime

    /// "🐠 Cancel anytime", as on the prices page, or the message a purchase of the offer left -
    /// "Purchase canceled." after backing out of Apple's sheet again - in its place. White with a
    /// mark rather than red: system red is thin on purple water, and the new-tank flow's lines
    /// over the water are drawn the same way.
    @ViewBuilder
    private var reassurance: some View {
        if let errorMessage = store.errorMessage {
            Label {
                Text(errorMessage.textKey, bundle: .module)
            } icon: {
                Image(systemName: "exclamationmark.circle.fill")
            }
            .paywallFont(.footnote, weight: .semibold)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(AccessibilityID.Paywall.errorMessage)
        } else {
            HStack(spacing: 6 * pageScale) {
                Text(verbatim: "🐠")
                    .accessibilityHidden(true)
                Text("Paywall.Plans.CancelAnytime", bundle: .module)
                    .foregroundStyle(.white)
            }
            .paywallFont(.subheadline, weight: .medium)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - The plan

/// The offer's plan, Brainrot's card: "LOWEST PRICE EVER" across its top, the plan's name over
/// "12mo • $22.99", and its price a month beside them. **No check**: it is the only plan on the
/// screen, so there is nothing to mark as picked, and it is not a control - the button under it
/// is.
struct PaywallSpecialOfferPlanCard: View {

    let offer: PaywallSpecialOffer

    @Environment(\.paywallPageScale) private var pageScale

    private var radius: CGFloat { 18 * pageScale }

    var body: some View {
        VStack(spacing: 0) {
            Text("Paywall.SpecialOffer.LowestPrice", bundle: .module)
                .paywallFont(.footnote, weight: .bold)
                .textCase(.uppercase)
                .kerning(0.6 * pageScale)
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.vertical, 6 * pageScale)
                .padding(.horizontal, 16 * pageScale)
                .frame(maxWidth: .infinity)
                .background(.white)

            HStack(spacing: 12 * pageScale) {
                VStack(alignment: .leading, spacing: 2 * pageScale) {
                    Text("Paywall.Plan.Yearly.Title", bundle: .module)
                        .paywallFont(.headline, weight: .bold)
                    Text("Paywall.Plan.Yearly.Billed \(offer.yearlyPrice)", bundle: .module)
                        .paywallFont(.subheadline, weight: .light)
                        .opacity(0.8)
                        .accessibilityLabel(Text("Paywall.Plan.Yearly.Billed.Accessibility \(offer.yearlyPrice)", bundle: .module))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("Paywall.Plan.PerMonth \(offer.perMonth)", bundle: .module)
                    .paywallFont(.headline, weight: .bold)
                    .accessibilityLabel(Text("Paywall.Plan.PerMonth.Accessibility \(offer.perMonth)", bundle: .module))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(.white)
            .padding(.horizontal, 16 * pageScale)
            .padding(.vertical, 14 * pageScale)
        }
        .background(.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white, lineWidth: 2 * pageScale)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.Paywall.specialOfferPlan)
    }
}

// MARK: - The water

/// What the tank's resubscribe banner borrows from the offer it opens: the water, so the screen
/// it opens is recognisably the one it promised, and the saving, so the two never claim
/// different numbers.
public enum PaywallSpecialOfferStyle {

    /// The saving the offer's card claims against the monthly plan (`PaywallSpecialOffer.discount`).
    public static var discount: Decimal { PaywallSpecialOffer.discount }

    /// The journey the offer's water is drawn from, `firefly-dusk`.
    ///
    /// Defined here rather than on `PaywallSpecialOfferBackdrop`, which is a view and so
    /// main-actor isolated: a static there could not be read from this nonisolated enum. A
    /// `Journey` is `Sendable`, so the one value serves both.
    public static let journey: Journey = {
        let repository = BundledJourneyRepository()
        return repository.journey(id: journeyID) ?? repository.defaultJourney(for: .satoyama)
    }()

    static let journeyID = "firefly-dusk"

    /// The keyframe's point in the journey the offer draws: the paywall's own and the new-tank
    /// pickers'.
    public static let progress: Double = 0.6
}

/// The offer's water: `firefly-dusk`, Satoyama's summer dusk - purple, with fireflies rising
/// through it - darkened at the top. Its Light-mode stops open on a pale lavender, under the
/// offer's white title, and the shade there keeps that legible; further down the water is dark
/// enough on its own, in both appearances. Decorative, so hidden from VoiceOver.
struct PaywallSpecialOfferBackdrop: View {

    /// The journey the water is drawn from (`PaywallSpecialOfferStyle.journey`).
    static let journeyID = PaywallSpecialOfferStyle.journeyID

    static var journey: Journey { PaywallSpecialOfferStyle.journey }

    let reduceMotion: Bool

    var body: some View {
        // Progress 0.6, the keyframe the paywall's own water and the new-tank pickers draw; the
        // particles are the standard at any progress.
        TankBackgroundView(journey: Self.journey, progress: PaywallSpecialOfferStyle.progress, reduceMotion: reduceMotion)
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0.3), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}
