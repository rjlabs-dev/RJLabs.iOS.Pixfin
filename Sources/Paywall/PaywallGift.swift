import ComposableArchitecture
import CreatureCarousel
import Diver
import SharedUI
import SwiftUI

// MARK: - The screen

/// **The gift**: "We have a gift for you" over the whole paywall, the moment a cancel at Apple's
/// payment sheet lands (`PaywallFeature.opensSpecialOffer`), with the special offer behind it.
/// Brainrot's step before its exit offer, made Pixfin's.
///
/// - **A title, a gift box, Pixfin and one button.** Under the box Pixfin, the buddy the reader
///   knows from the tank and the prices, waves and says it has a special offer just for them.
///   Nothing on it names a price or a saving: what the gift is, is the offer's to say, and it
///   says it the moment the gift is opened.
/// - **"Open my gift"**, the accent-tinted capsule every control that moves the paywall forward
///   takes, the companion's disc on it as on the offer's own button. It swaps the gift for the
///   offer (`giftOpenTapped`), which rises over it.
/// - **The close button at the top trailing corner**, back to the prices, as the offer's is.
///
/// **Over the paywall's own water** (`PaywallBackdrop`, Open Water: pale aqua in Light, deep navy
/// in Dark), so the gift reads as part of the paywall, and the offer's purple dusk is the
/// surprise when it opens - as the reference this is modelled on keeps its gift light and its
/// offer bold. Open Water is bright in Light, so the type and the bar take the over-water ink
/// (`sceneOverlayForegroundStyle`, `sceneOverlayNavigationBarStyle`) rather than a fixed white,
/// and the button the paywall's own deep blue (`PaywallPrimaryButtonStyle`).
///
/// **Laid over the paywall rather than presented from it** (`PaywallView`), for the offer's
/// reason: it goes up the moment a cancel lands, whatever Apple's sheet is still doing.
struct PaywallGiftScreen: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool

    /// The body style's size at the reader's text size (`PaywallSpecialOfferScreen.bodySize`).
    @ScaledMetric(relativeTo: .body) var bodySize: CGFloat = 17

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let pageScale = PaywallPageScale.scale(
                    width: proxy.size.width,
                    room: proxy.size.height,
                    referenceRoom: PaywallSpecialOfferScreen.Metrics.scaleReferenceHeight,
                    textGrowth: bodySize / 17
                )
                // One scroll view, as on the offer, for the accessibility text sizes: at least
                // the screen's height, so the spacers place the box and the button as they would
                // without it.
                ScrollView {
                    PaywallGiftContent(store: store, reduceMotion: reduceMotion)
                        .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .environment(\.paywallPageScale, pageScale)
            }
            .background(PaywallBackdrop())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        store.send(.giftCloseTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.Paywall.giftClose)
                }
            }
            .sceneOverlayNavigationBarStyle()
        }
        .sceneOverlayBackdrop(brightInLightMode: true)
        // A modal screen, so VoiceOver stays inside it.
        .accessibilityAddTraits(.isModal)
    }
}

/// The gift's column: the title, the box and the button. `internal` so the snapshot suite can
/// draw it at a device's size behind `PaywallBackdrop`.
struct PaywallGiftContent: View {

    @Bindable var store: StoreOf<PaywallFeature>
    let reduceMotion: Bool

    @Environment(\.paywallPageScale) private var pageScale
    @AccessibilityFocusState private var isTitleFocused: Bool

    /// Pixfin's canvas at the phone size: a little smaller than above the prices, where it
    /// shares the page with the box.
    static let diverWidth: CGFloat = 120

    var body: some View {
        VStack(spacing: 0) {
            Text("Paywall.Gift.Title", bundle: .module)
                .paywallFont(.largeTitle, weight: .heavy)
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
                .padding(.top, 24 * pageScale)

            Spacer(minLength: 32 * pageScale)

            GiftBox(reduceMotion: reduceMotion)
                .frame(width: 200 * pageScale, height: 210 * pageScale)
                .accessibilityHidden(true)

            Spacer(minLength: 24 * pageScale)

            // Pixfin says what the box holds, without a price. Its line comes in a word at a
            // time, whole under Reduce Motion (which the snapshot suite passes too).
            DiverWithLine(
                line: .giftOffer,
                pose: .wave,
                expression: .happy,
                reveals: !reduceMotion,
                diverWidth: Self.diverWidth * pageScale
            )

            // A little more room under Pixfin than over the box, so the group sits a touch above
            // the middle, where the eye already is after the title.
            Spacer(minLength: 24 * pageScale)
            Spacer(minLength: 0)

            Button {
                store.send(.giftOpenTapped)
            } label: {
                ChosenCreatureLabel(
                    species: store.chosenSpecies,
                    title: Text("Paywall.Gift.Open", bundle: .module),
                    reduceMotion: reduceMotion,
                    scale: pageScale
                )
                .paywallButtonLabel()
            }
            .buttonStyle(PaywallPrimaryButtonStyle())
            // The creature the button carries, in words, for VoiceOver: the sprite is decorative.
            .accessibilityValue(store.chosenSpecies?.displayNameText ?? Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityID.Paywall.giftOpen)
        }
        .padding(.top, 8 * pageScale)
        .padding(.bottom, 16 * pageScale)
        .frame(maxWidth: PaywallSpecialOfferScreen.Metrics.maxContentWidth * pageScale)
        .padding(.horizontal, PaywallSpecialOfferScreen.Metrics.horizontalMargin * pageScale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.gift)
        .onAppear { isTitleFocused = true }
    }
}

// MARK: - The box

/// A gift box drawn in code: a white box and lid outlined in near-black, an accent ribbon down
/// the middle, a bow of two loops on the lid and a soft shadow on the ground. Every couple of
/// seconds it gives a little shake, as if something inside wanted out. Still under Reduce
/// Motion, where a repeating shake is exactly the motion the setting asks to leave out.
///
/// Drawn in proportions of its frame, so it scales with the screen.
private struct GiftBox: View {

    let reduceMotion: Bool

    /// One shake: a rest, then a few quick tilts either side that die away.
    private struct Shake {
        var angle: Double = 0
        var lift: Double = 0
    }

    var body: some View {
        if reduceMotion {
            drawing(angle: 0, lift: 0)
        } else {
            KeyframeAnimator(initialValue: Shake(), repeating: true) { shake in
                drawing(angle: shake.angle, lift: shake.lift)
            } keyframes: { _ in
                KeyframeTrack(\.angle) {
                    CubicKeyframe(0, duration: 1.4)
                    CubicKeyframe(-6, duration: 0.12)
                    CubicKeyframe(6, duration: 0.14)
                    CubicKeyframe(-4, duration: 0.14)
                    CubicKeyframe(3, duration: 0.14)
                    CubicKeyframe(0, duration: 0.16)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(0, duration: 1.4)
                    CubicKeyframe(1, duration: 0.2)
                    CubicKeyframe(0, duration: 0.5)
                }
            }
        }
    }

    private func drawing(angle: Double, lift: Double) -> some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let line = max(2, w * 0.018)
            let ink = Color(white: 0.12)
            let ribbon = Color.accentColor
            let boxWidth = w * 0.8
            let lidWidth = w * 0.92
            let lidHeight = h * 0.17
            let boxHeight = h * 0.44
            let ribbonWidth = w * 0.13
            let lidTop = h * 0.30
            let boxTop = lidTop + lidHeight - line
            let liftOffset = -lift * h * 0.04

            ZStack(alignment: .top) {
                // The shadow on the ground, which does not lift.
                Ellipse()
                    .fill(.black.opacity(0.22))
                    .frame(width: w * 0.88, height: h * 0.06)
                    .offset(y: boxTop + boxHeight - h * 0.02)

                ZStack(alignment: .top) {
                    // The box.
                    RoundedRectangle(cornerRadius: w * 0.04, style: .continuous)
                        .fill(.white)
                        .overlay {
                            Rectangle().fill(ribbon).frame(width: ribbonWidth)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: w * 0.04, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: w * 0.04, style: .continuous)
                                .strokeBorder(ink, lineWidth: line)
                        }
                        .overlay {
                            HStack(spacing: ribbonWidth) {
                                Rectangle().fill(ink).frame(width: line)
                                Rectangle().fill(ink).frame(width: line)
                            }
                        }
                        .frame(width: boxWidth, height: boxHeight)
                        .offset(y: boxTop)

                    // The lid and the bow, which lift a little at each shake.
                    ZStack(alignment: .top) {
                        bow(width: w, height: h, ink: ink, ribbon: ribbon, line: line)
                            .offset(y: lidTop - h * 0.155)

                        RoundedRectangle(cornerRadius: w * 0.035, style: .continuous)
                            .fill(.white)
                            .overlay {
                                Rectangle().fill(ribbon).frame(width: ribbonWidth)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: w * 0.035, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: w * 0.035, style: .continuous)
                                    .strokeBorder(ink, lineWidth: line)
                            }
                            .overlay {
                                HStack(spacing: ribbonWidth) {
                                    Rectangle().fill(ink).frame(width: line)
                                    Rectangle().fill(ink).frame(width: line)
                                }
                            }
                            .frame(width: lidWidth, height: lidHeight)
                            .offset(y: lidTop)
                    }
                    .offset(y: liftOffset)
                }
                .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: (boxTop + boxHeight) / h))
            }
            .frame(width: w, height: h, alignment: .top)
        }
    }

    /// Two loops either side of a knot, tilted up and out.
    private func bow(width w: CGFloat, height h: CGFloat, ink: Color, ribbon: Color, line: CGFloat) -> some View {
        let loopWidth = w * 0.26
        let loopHeight = h * 0.16
        return ZStack {
            loop(ink: ink, ribbon: ribbon, line: line)
                .frame(width: loopWidth, height: loopHeight)
                .rotationEffect(.degrees(28))
                .offset(x: -loopWidth * 0.52)
            loop(ink: ink, ribbon: ribbon, line: line)
                .frame(width: loopWidth, height: loopHeight)
                .rotationEffect(.degrees(-28))
                .offset(x: loopWidth * 0.52)
            Capsule()
                .fill(ribbon)
                .overlay { Capsule().strokeBorder(ink, lineWidth: line) }
                .frame(width: w * 0.12, height: h * 0.09)
                .offset(y: h * 0.04)
        }
        .frame(height: loopHeight * 1.3)
    }

    private func loop(ink: Color, ribbon: Color, line: CGFloat) -> some View {
        Ellipse()
            .fill(ribbon)
            .overlay { Ellipse().strokeBorder(ink, lineWidth: line) }
    }
}
