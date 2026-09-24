import CreatureCarousel
import Models
import SharedUI
import SwiftUI

/// The tour's third page: "Name your companion" over the creature the reader just chose,
/// in its tank, and the field its name goes in. A creature the reader has named is theirs,
/// and from here on every page can say its name.
///
/// **The field is the new-tank flow's** (`CompanionNameField`): prefilled with the species'
/// name, capped at 32 characters with the counter under it, wrapping rather than
/// scrolling, and Return reading Done and taking the keyboard down. The reducer does the
/// rest (`OnboardingFeature.enforceNameLimit`, `committedCompanionName`).
///
/// **The tank is the carousel's** (`CreatureCarouselTank`): the creature's adult sprite in
/// the water its carousel tank was drawn in, which is also the water behind the page. It is
/// the carousel's size where the page has room, and gives way as the keyboard rises -
/// `OnboardingNamingLayout` has how.
///
/// **Laid out like a question page**: the title at the top leading edge and the line under
/// it (`OnboardingPageHeader`), then the tank and the field as one block, centred in the
/// room left. Its Continue is the shell's, in the pinned bar, which rides above the
/// keyboard. The keyboard itself is raised by the shell a beat after the page arrives, and
/// taken down when it leaves (`OnboardingScreenContent`), since the focus it moves is the
/// shell's.
struct OnboardingNamingScreen: View {

    @Binding var name: String
    /// The creature the reader chose, drawn in its tank. `nil` only for a page opened
    /// without one, which the tour never does: it draws no tank.
    let companion: Species?
    let reduceMotion: Bool
    /// The height of the whole screen the tour fills, safe areas included. The tank is
    /// never larger than the carousel's, which is a third of it.
    let screenHeight: CGFloat
    let isNameFocused: FocusState<Bool>.Binding
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// What the tank's side is rounded to - see `OnboardingNamingLayout.tankSide`.
    ///
    /// Not `private`, as on the pitch pages: a private stored property can make the
    /// memberwise initializer private too, out of reach of the shell that builds the page.
    @Environment(\.displayScale) var displayScale

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                OnboardingNamingLayout(
                    pageHeight: viewport.size.height,
                    maxTankSide: companion == nil
                        ? 0
                        : CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale),
                    displayScale: displayScale
                ) {
                    OnboardingPageHeader(
                        title: Text("Onboarding.Naming.Title", bundle: .module),
                        subtitle: Text("Onboarding.Naming.Subtitle", bundle: .module),
                        step: .naming,
                        focusedStep: focusedStep
                    )

                    // Always a view, never an empty one: the layout places its three
                    // children by position, and an `EmptyView` would give it two.
                    if let companion {
                        CreatureCarouselTank(species: companion, reduceMotion: reduceMotion)
                    } else {
                        Color.clear
                    }

                    CompanionNameField(
                        name: $name,
                        placeholder: Text("Onboarding.Naming.Placeholder", bundle: .module),
                        focus: isNameFocused,
                        fieldAccessibilityID: AccessibilityID.Onboarding.namingField,
                        counterAccessibilityID: AccessibilityID.Onboarding.namingCounter
                    )
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            // Where the page is taller than its viewport - a large text size, or a small
            // phone with the keyboard up - the keyboard rising keeps the page's bottom in
            // view, which is where the field is, rather than its top.
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
        }
    }
}

/// The naming page's layout: the header at the top, and under it the tank and the field as
/// one block, centred in the room left - a question page's arrangement, with the tank where
/// the options go.
///
/// **The tank takes whatever room the header and the field leave it**, up to the carousel's
/// own size. So on arrival it is the tank the reader just tapped, at the same size, and as
/// the keyboard rises a beat later it shrinks rather than pushing the field under the
/// keyboard. Where too little room is left for a tank worth drawing - a small phone with
/// the keyboard up - it gives its room up altogether, and the field and the title keep
/// theirs.
///
/// **A layout of its own because of the order the room is worked out in.** The tank's size
/// depends on how tall the header and the field turn out at this width and text size, and
/// the page is a scroll view, whose content is offered no height to share out. So it is
/// handed the viewport's height, measures the header and the field, and gives the tank the
/// rest.
struct OnboardingNamingLayout: Layout {

    /// The height of the page's viewport, which the keyboard shrinks.
    let pageHeight: CGFloat
    /// The largest the tank may be: the carousel's tank. Zero draws none.
    let maxTankSide: CGFloat
    let displayScale: CGFloat

    enum Metrics {
        /// Under the shell's top band, which already keeps the chrome clear.
        static let topPadding = OnboardingQuestionMetrics.topPadding
        /// The least room between the header and the tank. Smaller than a question page's,
        /// because it is only ever reached with the keyboard up, where every point goes to
        /// the tank; with the keyboard down the block is centred well clear of it.
        static let headerGap: CGFloat = 16
        /// Between the tank and the field.
        static let tankGap: CGFloat = 16
        /// The least room between the field and the pinned bar, reached only with the
        /// keyboard up, like `headerGap`.
        static let bottomGap: CGFloat = 12
        /// The smallest tank worth drawing. A creature in a tank much smaller reads as an
        /// icon rather than as the reader's companion.
        static let minTankSide: CGFloat = 64
    }

    /// Where each child goes, and how tall the page is.
    struct Plan: Equatable {
        var headerHeight: CGFloat
        var tankSide: CGFloat
        var fieldHeight: CGFloat
        /// The room between the header and the tank (or the field, with no tank).
        var gapAboveBlock: CGFloat
        /// The page's height: the viewport's, or more where its content needs more, and
        /// then it scrolls.
        var height: CGFloat
    }

    /// The tank's side: the room the rest of the page leaves it, no larger than
    /// `maxSide` or the page is wide, and zero where that is less than `minTankSide`.
    ///
    /// **A whole number of device pixels**, the carousel's own rule
    /// (`CreatureCarouselGeometry.side`). The tank's water is a particle field, and a
    /// particle layer that moves - here, with the push between pages - has to keep a
    /// whole-pixel size, or its edges round differently frame to frame and the field is
    /// re-simulated each time.
    static func tankSide(
        pageHeight: CGFloat,
        headerHeight: CGFloat,
        fieldHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        let room = pageHeight
            - Metrics.topPadding - headerHeight - Metrics.headerGap
            - Metrics.tankGap - fieldHeight - Metrics.bottomGap
        let side = min(room, maxSide, width)
        guard side >= Metrics.minTankSide else { return 0 }
        let scale = max(1, displayScale)
        return (side * scale).rounded(.down) / scale
    }

    /// The whole page, from the measured heights of its header and field.
    static func plan(
        pageHeight: CGFloat,
        headerHeight: CGFloat,
        fieldHeight: CGFloat,
        width: CGFloat,
        maxSide: CGFloat,
        displayScale: CGFloat
    ) -> Plan {
        let side = tankSide(
            pageHeight: pageHeight,
            headerHeight: headerHeight,
            fieldHeight: fieldHeight,
            width: width,
            maxSide: maxSide,
            displayScale: displayScale
        )
        let block = side + (side > 0 ? Metrics.tankGap : 0) + fieldHeight
        let content = Metrics.topPadding + headerHeight + Metrics.headerGap + block + Metrics.bottomGap
        let height = max(pageHeight, content)
        // The room under the header, shared out above and below the block as a question
        // page's two spacers share theirs: centred, but never nearer the header than
        // `headerGap` or the bar than `bottomGap`. The page is at least `content` tall, so
        // the room always holds both.
        let room = height - Metrics.topPadding - headerHeight - block
        let above = min(max(room / 2, Metrics.headerGap), room - Metrics.bottomGap)
        return Plan(
            headerHeight: headerHeight,
            tankSide: side,
            fieldHeight: fieldHeight,
            gapAboveBlock: above,
            height: height
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let page = plan(width: bounds.width, subviews: subviews)
        let (header, tank, field) = (subviews[0], subviews[1], subviews[2])

        var y = bounds.minY + Metrics.topPadding
        header.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.headerHeight)
        )
        y += page.headerHeight + page.gapAboveBlock

        tank.place(
            at: CGPoint(x: bounds.midX, y: y),
            anchor: .top,
            proposal: ProposedViewSize(width: page.tankSide, height: page.tankSide)
        )
        if page.tankSide > 0 {
            y += page.tankSide + Metrics.tankGap
        }

        field.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.fieldHeight)
        )
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        let unbounded = ProposedViewSize(width: width, height: nil)
        return Self.plan(
            pageHeight: pageHeight,
            headerHeight: subviews[0].sizeThatFits(unbounded).height,
            fieldHeight: subviews[2].sizeThatFits(unbounded).height,
            width: width,
            maxSide: maxTankSide,
            displayScale: displayScale
        )
    }
}
