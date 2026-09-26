import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Models
import SharedUI
import SwiftUI

/// The trial offer: "Try Pixfin free for 7 days" over the companion swimming in its tank,
/// the line "Pip's tank starts today, with everything unlocked.", a check row saying nothing
/// is due now, and "Try it free", which moves on to the trial reminder page
/// (`PaywallTrialReminderPage`) and then the prices. There is no price on it.
///
/// **Its job is to take the fear out of the price before the price is shown.** Everyone who
/// reaches it can start the free week - the page is on the flow only while the yearly plan's
/// trial is on offer (`State.showsTrial`), the rule every mention of the trial follows - so
/// the prices they meet two pages on are ones they know they will not be charged today.
///
/// **The picture is the tank the purchase starts, on its first day.** The companion is at its
/// first growth stage, as the tank draws it on day one, in the tank the reader tapped on the
/// carousel (`CreatureCarouselTank`), at the carousel's size - where the naming page drew the
/// grown-up animal. It swims, and answers a tap and a double tap, on the tank's own motion and
/// reactions (`CreatureShowcaseView`), as the tour's meet page draws it; the taps report
/// nothing, since they are a delight rather than a step of the funnel. With no companion - a
/// gate's reader who chose nobody on the carousel - it is page one's betta, the tour's own
/// creature.
///
/// **The line says the name the tour gave**, and without one says "your first tank", or "your
/// next tank" for a reader who has started one before: a reader stopped at the launch or
/// new-tank gate usually has, and "first" would be untrue there.
///
/// **"Try it free" buys nothing.** It moves on, as the carousel's Continue does, and the
/// purchase is the prices page's; the button there starts the free week. It carries no
/// chosen-creature disc, unlike the carousel's Continue and the purchase button: the tank
/// above it is that creature, at its largest. The check row and the button are the bar the
/// trial reminder page pins too (`PaywallTrialBar`).
///
/// **Laid out as the tank above the copy, one block centred in the page** above the pinned
/// check row and button (`CreatureCarouselTankLayout`), as the tour's meet page centres its
/// creature and copy. The tour's commit page, just before the paywall, lays out the same tank
/// the same way, so the tank the reader fills there is the one this page opens on, at its size.
/// The check row sits directly over the button, where the reference app puts its own "No
/// Payment Due Now".
struct PaywallTrialOfferPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// The height of the screen the paywall fills, measured outside the pager. The tank is
    /// never larger than the carousel's, which is a third of it.
    let screenHeight: CGFloat

    /// What the tank's side is rounded to - see `CreatureCarouselTankLayout.tankSide`.
    ///
    /// Not `private`: a private stored property can make the memberwise initializer private
    /// too, out of reach of the pager that builds the page.
    @Environment(\.displayScale) var displayScale

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                // A scroll view for the largest text sizes, where the copy alone outgrows
                // the page; everywhere else the layout reports exactly the page's height and
                // nothing scrolls. The tank's scene stays inside its tank, so the scroll
                // view's clipping costs it nothing.
                ScrollView {
                    CreatureCarouselTankLayout(
                        pageHeight: viewport.size.height,
                        maxTankSide: creature == nil
                            ? 0
                            : CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale),
                        displayScale: displayScale
                    ) {
                        tank
                        copy
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            bar
        }
        // A container of its own, so the page's root id stays on it: an identifier on a plain
        // stack would be handed down to every element inside and replace the button's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.trialOffer)
    }

    // MARK: The companion

    /// The creature the tank draws: the one chosen - on the tour's companion page or on the
    /// carousel before this page - or page one's betta (`State.drawnCompanion`, which the prices
    /// page's hero draws too). `nil` only for a catalog that has lost both, which draws no tank.
    private var creature: Species? {
        store.drawnCompanion
    }

    /// The companion at its first growth stage, swimming in its tank, where the carousel rests
    /// its own creature (`CreatureCarouselRoster.creatureFrame`). Always a view, never an empty
    /// one: the layout places its two children by position.
    @ViewBuilder
    private var tank: some View {
        if let creature, let stage = creature.growthStages.first {
            CreatureCarouselTank(species: creature, reduceMotion: reduceMotion) {
                CreatureShowcaseView(
                    creatures: [
                        CreatureShowcaseView.Creature(
                            species: creature,
                            stage: stage,
                            frame: CreatureCarouselRoster.creatureFrame
                        ),
                    ],
                    reduceMotion: reduceMotion
                )
            }
        } else {
            Color.clear
        }
    }

    // MARK: The copy

    /// The headline and the line under it, centred.
    private var copy: some View {
        VStack(spacing: 12) {
            Text("Paywall.TrialOffer.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .trialOffer)

            line
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, CreatureCarouselTankLayout.Metrics.lineMargin)
        }
        .frame(maxWidth: .infinity)
    }

    /// "Pip's tank starts today, with everything unlocked." The name is the reader's own text,
    /// so it goes in as an argument, never as part of a key. Without one, the reader's first
    /// tank or their next (`State.startsFirstTank`).
    private var line: Text {
        if let name = store.chosenName {
            return Text("Paywall.TrialOffer.Line \(name)", bundle: .module)
        }
        return store.startsFirstTank
            ? Text("Paywall.TrialOffer.Line.FirstTank", bundle: .module)
            : Text("Paywall.TrialOffer.Line.NextTank", bundle: .module)
    }

    // MARK: The pinned bar

    /// "No payment due now" over "Try it free", which leads on to the trial reminder page.
    private var bar: some View {
        PaywallTrialBar(
            ctaKey: "Paywall.TrialOffer.CTA",
            accessibilityID: AccessibilityID.Paywall.trialOfferContinue
        ) {
            store.send(.nextTapped)
        }
    }
}

// MARK: - The trial pages' bar

/// "No payment due now" over the page's one button, pinned under both trial pages - the trial
/// offer's "Try it free" and the trial reminder's "Continue for free" - as the prices page pins
/// its purchase bar, so the button is on screen whatever the text size.
///
/// **One view for both, so the pager's slide from one to the other moves nothing in it** but the
/// button's words: the reference app keeps the same line in the same place across the same two
/// screens, and a check row that jumped between them would read as two different promises.
struct PaywallTrialBar: View {

    let ctaKey: LocalizedStringKey
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            // The check is a symbol rather than a colour, in the line's own ink: over the
            // reef backdrop the accent would sink.
            Label {
                Text("Paywall.Trial.NoPaymentDueNow", bundle: .module)
            } icon: {
                Image(systemName: "checkmark")
                    .fontWeight(.bold)
            }
            .font(.headline)
            .sceneOverlayForegroundStyle()
            .multilineTextAlignment(.center)

            // Accent-tinted, like every primary control in the paywall presentation. Neither
            // page's button buys anything: the purchase is the prices page's.
            Button(action: action) {
                Text(ctaKey, bundle: .module)
            }
            .glassButtonStyle(tint: .accentColor)
            .accessibilityIdentifier(accessibilityID)
        }
        .padding(.horizontal, CreatureCarouselTankLayout.Metrics.horizontalMargin)
        .padding(.top, 12)
        // The pager draws its dots over the bottom of every page, and neither trial page is
        // ever the only one - the prices always follow them - so each pays the room the
        // carousel's button pays.
        .padding(.bottom, 56)
    }
}
