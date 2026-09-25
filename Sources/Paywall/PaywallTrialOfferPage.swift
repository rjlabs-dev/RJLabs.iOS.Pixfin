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
/// check row and button (`PaywallTrialOfferLayout`), as the tour's meet page centres its
/// creature and copy. The check row sits directly over the button, where the reference app
/// puts its own "No Payment Due Now".
struct PaywallTrialOfferPage: View {

    @Bindable var store: StoreOf<PaywallFeature>
    var focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding
    let reduceMotion: Bool
    /// The height of the screen the paywall fills, measured outside the pager. The tank is
    /// never larger than the carousel's, which is a third of it.
    let screenHeight: CGFloat

    /// What the tank's side is rounded to - see `PaywallTrialOfferLayout.tankSide`.
    ///
    /// Not `private`: a private stored property can make the memberwise initializer private
    /// too, out of reach of the pager that builds the page.
    @Environment(\.displayScale) var displayScale

    /// Page one's betta, drawn when nobody has been chosen: the tour's own creature, and so the
    /// companion a reader who never chose one has already met. Read through the carousel, so it
    /// comes with the water its carousel tank is drawn in.
    static let standInSpeciesID: Species.ID = "betta"

    /// Where the creature rests in its tank: the water the carousel leaves around its own
    /// creature, so the first stage is drawn at the size the carousel draws the grown-up one -
    /// the tank's own rule, that a creature changes form and never size. The scene fills the
    /// whole tank, so a swim or a dart has the rest to move in.
    static var creatureFrame: CGRect {
        let inset = CreatureCarouselRoster.creatureInsetFraction
        return CGRect(x: inset, y: inset, width: 1 - 2 * inset, height: 1 - 2 * inset)
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                // A scroll view for the largest text sizes, where the copy alone outgrows
                // the page; everywhere else the layout reports exactly the page's height and
                // nothing scrolls. The tank's scene stays inside its tank, so the scroll
                // view's clipping costs it nothing.
                ScrollView {
                    PaywallTrialOfferLayout(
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
    /// carousel before this page - or page one's betta. `nil` only for a catalog that has lost
    /// both, which draws no tank.
    private var creature: Species? {
        store.chosenSpecies ?? CreatureCarouselRoster.species(id: Self.standInSpeciesID)
    }

    /// The companion at its first growth stage, swimming in its tank. Always a view, never an
    /// empty one: the layout places its two children by position.
    @ViewBuilder
    private var tank: some View {
        if let creature, let stage = creature.growthStages.first {
            CreatureCarouselTank(species: creature, reduceMotion: reduceMotion) {
                CreatureShowcaseView(
                    creatures: [
                        CreatureShowcaseView.Creature(species: creature, stage: stage, frame: Self.creatureFrame),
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
                .padding(.horizontal, PaywallTrialOfferLayout.Metrics.horizontalMargin)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .trialOffer)

            line
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PaywallTrialOfferLayout.Metrics.lineMargin)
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
        .padding(.horizontal, PaywallTrialOfferLayout.Metrics.horizontalMargin)
        .padding(.top, 12)
        // The pager draws its dots over the bottom of every page, and neither trial page is
        // ever the only one - the prices always follow them - so each pays the room the
        // carousel's button pays.
        .padding(.bottom, 56)
    }
}

// MARK: - The layout

/// The trial offer's layout: the tank above the copy, one block centred in the page above the
/// pinned bar.
///
/// **The tank takes the room the copy leaves it, up to the carousel's own size**, so a reader
/// who tapped a tank on the carousel meets it here at the size they tapped it. A larger text
/// size or a name at the 32-character cap shrinks it rather than pushing the copy off the page;
/// below `Metrics.minTankSide` it gives its room up, and where the copy alone outgrows the page
/// the page grows to hold it, and scrolls.
///
/// **A layout of its own because of the order the room is worked out in**, the tour's naming
/// page's reason: the tank's size depends on how tall the copy turns out at this width and text
/// size, and the page is a scroll view, whose content is offered no height to share out. So it
/// is handed the viewport's height, measures the copy, and gives the tank the rest.
struct PaywallTrialOfferLayout: Layout {

    /// The height of the page above the pinned bar.
    let pageHeight: CGFloat
    /// The largest the tank may be: the carousel's tank. Zero draws none.
    let maxTankSide: CGFloat
    let displayScale: CGFloat

    enum Metrics {
        /// Between the tank and the copy, and the least room above the block and below it.
        static let spacing: CGFloat = 24
        /// The tank's and the headline's clearance from the page's edges: the button's margin.
        static let horizontalMargin: CGFloat = 24
        /// The line under the headline keeps further in, as the carousel's hint does.
        static let lineMargin: CGFloat = 32
        /// The smallest tank worth drawing, the size the tour's meet page gives its creature
        /// up at: smaller, it reads as an icon rather than as the reader's companion.
        static let minTankSide: CGFloat = 120
    }

    /// Where each child goes, and how tall the page is.
    struct Plan: Equatable {
        var tankSide: CGFloat
        var copyHeight: CGFloat
        /// Where the block starts, from the top of the page.
        var blockTop: CGFloat
        /// The page's height: the page's own, or more where the copy needs more, and then it
        /// scrolls.
        var height: CGFloat
    }

    /// The tank's side: the room the copy leaves it, no larger than `maxSide` or the page's
    /// width inside its margins, and zero where that is less than `Metrics.minTankSide`.
    ///
    /// **A whole number of device pixels**, the carousel's own rule
    /// (`CreatureCarouselGeometry.side`). The tank's water is a particle field, and a particle
    /// layer that moves - here, with the pager's slide - has to keep a whole-pixel size, or its
    /// edges round differently frame to frame and the field is re-simulated each time.
    static func tankSide(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        let room = pageHeight - copyHeight - 3 * Metrics.spacing
        let side = min(room, maxSide, width - 2 * Metrics.horizontalMargin)
        guard side >= Metrics.minTankSide else { return 0 }
        let scale = max(1, displayScale)
        return (side * scale).rounded(.down) / scale
    }

    /// The whole page, from the measured height of its copy.
    static func plan(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> Plan {
        let side = tankSide(
            pageHeight: pageHeight,
            copyHeight: copyHeight,
            width: width,
            maxSide: maxSide,
            displayScale: displayScale
        )
        let block = side + (side > 0 ? Metrics.spacing : 0) + copyHeight
        let height = max(pageHeight, block + 2 * Metrics.spacing)
        return Plan(
            tankSide: side,
            copyHeight: copyHeight,
            blockTop: (height - block) / 2,
            height: height
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width ?? subviews[1].sizeThatFits(.unspecified).width
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let page = plan(width: bounds.width, subviews: subviews)
        let (tank, copy) = (subviews[0], subviews[1])

        var y = bounds.minY + page.blockTop
        tank.place(
            at: CGPoint(x: bounds.midX, y: y),
            anchor: .top,
            proposal: ProposedViewSize(width: page.tankSide, height: page.tankSide)
        )
        if page.tankSide > 0 {
            y += page.tankSide + Metrics.spacing
        }

        copy.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.copyHeight)
        )
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        Self.plan(
            pageHeight: pageHeight,
            copyHeight: subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height,
            width: width,
            maxSide: maxTankSide,
            displayScale: displayScale
        )
    }
}
