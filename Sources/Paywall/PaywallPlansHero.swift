import CreatureCarousel
import Models
import Progression
import SharedUI
import SwiftUI

/// The top of the prices page: the reader's companion in its tank, beside a headline that
/// names it and the plan it will walk - "Start your free week with Pip", then "Your plan:
/// 4,800 steps a day" and "Pip grows up in about 8 days".
///
/// **The hero the sheet dropped, brought back with its cost solved.** A `largeTitle`
/// headline and a two-line subhead used to take the top of the prices, pushing the plan rows
/// below the fold, and went for that reason. This one is a band: the tank beside the words
/// rather than above them, so it costs about the tank's height - 100 pt on a 375 pt phone -
/// and all three plan rows stay above the pinned purchase bar on an SE-sized phone in
/// English. A reader who has named a companion meets it again right above the price, which
/// is what the tour's naming was for.
///
/// **A pet's name needs no article, which is what lets the headline say it.** "Continue with
/// the jellyfish" was ruled out because a species name is a common noun, gendered in five of
/// the nine languages (`ChosenCreatureLabel`); a name the reader typed is not. Without one -
/// a reader who chose on the new-tank gate's carousel, or whose tour chose nobody - the
/// headline drops it: "Start your free week". An Apple ID that has used its free week is
/// offered none, so its headline is "Walk with Pip", or "Walk with your companion"
/// (`PaywallFeature.PlansHeadline`).
///
/// **The tank is the one the reader chose, as the carousel draws it**: the creature grown up,
/// still, in its own water (`CreatureCarouselTank`). The same creature the purchase button's
/// disc carries (`ChosenCreatureLabel`), so the top of the page and the button under it cannot
/// show two different stages of one animal. With nobody chosen it is page one's betta, the
/// trial offer's rule (`State.drawnCompanion`).
///
/// **The plan is two lines, not one joined by a dot.** "4,800 steps a day · Pip grows up in
/// about 8 days" was the first idea; beside the tank the words have 219 to 264 pt, and there
/// the joined line broke the name from its verb in every European language. The plan leads
/// with the words onboarding's plan page and the tank use for it, "Your plan: 4,800 steps a
/// day", and what it buys follows on a line of its own. Past two weeks the second line is
/// "Every walk counts" rather than a number that would tell someone who walks little to give
/// up - `StepPace`'s rule. Without a week of steps there are no plan lines at all.
///
/// **Nothing here leaves the device.** The plan is a HealthKit-derived measurement of the
/// reader and the name is their own text; neither rides an analytics event.
struct PaywallPlansHero: View {

    /// The creature in the tank, or `nil` to draw none.
    let species: Species?
    let headline: PaywallFeature.PlansHeadline
    /// The reader's week, or `nil` for no plan lines.
    let pace: StepPace?
    /// The name the tour gave the companion, for the line saying when it grows up.
    let name: String?
    let reduceMotion: Bool
    /// The guided flow's focus, which the headline takes when the prices page arrives. `nil`
    /// on the standard sheet, which has no pages.
    let focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding?

    /// What the tank's side is rounded to - see `PaywallPlansHeroLayout.tankSide`.
    @Environment(\.displayScale) private var displayScale
    /// The tank gives its room up at the accessibility text sizes, where the words need all of
    /// it - the pitch pages' rule for their pictures.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Spelled out because the private environment values would otherwise make the memberwise
    /// initializer private, out of reach of the prices page in another file.
    init(
        species: Species?,
        headline: PaywallFeature.PlansHeadline,
        pace: StepPace?,
        name: String?,
        reduceMotion: Bool,
        focusedStep: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding? = nil
    ) {
        self.species = species
        self.headline = headline
        self.pace = pace
        self.name = name
        self.reduceMotion = reduceMotion
        self.focusedStep = focusedStep
    }

    var body: some View {
        PaywallPlansHeroLayout(showsTank: showsTank, displayScale: displayScale) {
            tank
            copy
        }
        // A container of its own, so the band's id stays on it: an identifier on a plain stack
        // is handed down to every element inside and replaces theirs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.Paywall.plansHero)
    }

    private var showsTank: Bool {
        species != nil && !dynamicTypeSize.isAccessibilitySize
    }

    // MARK: The tank

    /// The companion in its water. Always a view, never an empty one: the layout places its two
    /// children by position. Decorative to VoiceOver - the headline names the companion.
    @ViewBuilder
    private var tank: some View {
        if let species {
            CreatureCarouselTank(species: species, reduceMotion: reduceMotion)
        } else {
            Color.clear
        }
    }

    // MARK: The words

    private var copy: some View {
        VStack(alignment: .leading, spacing: 6) {
            headlineText
                .font(.title2.bold())
                .sceneOverlayForegroundStyle()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .focusedOnArrival(focusedStep)

            if let pace {
                VStack(alignment: .leading, spacing: 2) {
                    // The words onboarding's plan page leads with, and the formatter of the
                    // language the rest of the sheet is drawn in.
                    Text("Paywall.Plans.Hero.Plan \(pace.dailyGoal, format: .number)", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)

                    companionLine(pace)
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The plan and what it buys are one statement.
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The name is the reader's own text, so it goes in as an argument, never as part of a key.
    private var headlineText: Text {
        switch headline {
        case let .freeWeek(name?):
            Text("Paywall.Plans.Hero.FreeWeek \(name)", bundle: .module)
        case .freeWeek(nil):
            Text("Paywall.Plans.Hero.FreeWeek.NoName", bundle: .module)
        case let .walkWith(name?):
            Text("Paywall.Plans.Hero.WalkWith \(name)", bundle: .module)
        case .walkWith(nil):
            Text("Paywall.Plans.Hero.WalkWith.NoName", bundle: .module)
        }
    }

    /// "Pip grows up in about 8 days", "Your companion grows up in about 8 days", or, past two
    /// weeks, "Every walk counts". The days are a phrase of their own, put into the line, so
    /// its plural follows the number in every language.
    private func companionLine(_ pace: StepPace) -> Text {
        guard let days = pace.daysToGrowUp else {
            return Text("Paywall.Plans.Hero.EveryWalkCounts", bundle: .module)
        }
        let inDays = Text("Paywall.Plans.Hero.Days \(days)", bundle: .module)
        if let name {
            return Text("Paywall.Plans.Hero.GrowsUp \(name) \(inDays)", bundle: .module)
        }
        return Text("Paywall.Plans.Hero.GrowsUp.NoName \(inDays)", bundle: .module)
    }
}

private extension View {

    /// Takes VoiceOver's focus when the guided flow arrives on the prices page, the paywall's
    /// rule for each page's title. Nothing on the standard sheet, which has no pages.
    @ViewBuilder
    func focusedOnArrival(_ focus: AccessibilityFocusState<PaywallFeature.GuidedStep?>.Binding?) -> some View {
        if let focus {
            accessibilityFocused(focus, equals: .plans)
        } else {
            self
        }
    }
}

// MARK: - The layout

/// The hero's layout: the tank on the leading side, the words beside it, both centred on the
/// band's middle, and the band as tall as the taller of the two.
///
/// **The tank's size comes from the width**, which is why this is a layout rather than a stack:
/// the words take what the tank leaves, and only then is their height known. The tank is 30% of
/// the width - 100 pt on a 375 pt phone, 120 on a 440 pt one - and no more than
/// `Metrics.maxTankSide`, which an iPad reaches.
struct PaywallPlansHeroLayout: Layout {

    /// Whether to draw the tank. Off, the words take the whole width.
    let showsTank: Bool
    let displayScale: CGFloat

    enum Metrics {
        /// Between the tank and the words.
        static let spacing: CGFloat = 16
        /// The tank's share of the width.
        static let widthFraction: CGFloat = 0.3
        /// The smallest tank drawn, for the narrowest page there is.
        static let minTankSide: CGFloat = 96
        /// The largest: about the height the band may cost on a phone, reached on an iPad.
        static let maxTankSide: CGFloat = 160
    }

    /// Where each child goes, and how tall the band is.
    struct Plan: Equatable {
        var tankSide: CGFloat
        var copyWidth: CGFloat
        var copyHeight: CGFloat
        var height: CGFloat
    }

    /// The tank's side for a band `width` wide: `Metrics.widthFraction` of it, between the two
    /// bounds, **in a whole number of device pixels**. The tank's water is a particle field, and
    /// a particle layer that moves - here with the page's scroll and the page's push - has to
    /// keep a whole-pixel size, or its edges round differently frame to frame and the field is
    /// simulated afresh each time (`CreatureCarouselGeometry.side`).
    static func tankSide(forWidth width: CGFloat, displayScale: CGFloat) -> CGFloat {
        let side = min(max(width * Metrics.widthFraction, Metrics.minTankSide), Metrics.maxTankSide)
        let scale = max(1, displayScale)
        return (side * scale).rounded(.down) / scale
    }

    /// The whole band for a `width`, given how tall the words turn out at the width left for them.
    static func plan(
        width: CGFloat,
        showsTank: Bool,
        displayScale: CGFloat,
        copyHeight: (_ width: CGFloat) -> CGFloat
    ) -> Plan {
        let side = showsTank ? tankSide(forWidth: width, displayScale: displayScale) : 0
        let copyWidth = max(0, width - (side > 0 ? side + Metrics.spacing : 0))
        let height = copyHeight(copyWidth)
        return Plan(tankSide: side, copyWidth: copyWidth, copyHeight: height, height: max(side, height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width ?? idealWidth(subviews: subviews)
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let band = plan(width: bounds.width, subviews: subviews)
        let (tank, copy) = (subviews[0], subviews[1])

        tank.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: band.tankSide, height: band.tankSide)
        )
        copy.place(
            at: CGPoint(x: bounds.minX + (band.tankSide > 0 ? band.tankSide + Metrics.spacing : 0), y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: band.copyWidth, height: band.copyHeight)
        )
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        Self.plan(width: width, showsTank: showsTank, displayScale: displayScale) { copyWidth in
            subviews[1].sizeThatFits(ProposedViewSize(width: copyWidth, height: nil)).height
        }
    }

    /// The band's width when nothing proposes one: the words on their natural lines, beside the
    /// smallest tank.
    private func idealWidth(subviews: Subviews) -> CGFloat {
        let words = subviews[1].sizeThatFits(.unspecified).width
        return words + (showsTank ? Metrics.minTankSide + Metrics.spacing : 0)
    }
}
