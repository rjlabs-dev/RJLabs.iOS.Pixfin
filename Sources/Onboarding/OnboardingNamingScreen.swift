import CreatureCarousel
import CreatureSimulation
import Models
import SharedUI
import SwiftUI

/// The tour's third page: "Name your companion" over the creature the reader just chose,
/// swimming in its own water, and the field its name goes in. A creature the reader has named
/// is theirs, and from here on every page can say its name.
///
/// **The field is the new-tank flow's** (`CompanionNameField`), opening with the creature's
/// suggested name in it ("Pip" for a guppy), ready to keep or type over, capped at 32
/// characters with the counter under it, and wrapping rather than scrolling. The keyboard
/// stays up while the page is on screen: Return reads Continue and is the page's Continue,
/// and a drag does not take it down. Continue waits while the field is blank, as the
/// question pages wait for an answer. The reducer does the rest (`OnboardingFeature.enforceNameLimit`,
/// `committedCompanionName`).
///
/// **The creature is out of its tank.** It is the adult the carousel drew, at the size the
/// carousel drew it at, floating in the page's water - the water its carousel tank was drawn
/// in - on the tank's own swim, and it answers a tap and a double tap with the tank's own
/// reactions (`CreatureShowcaseView`), which count as `onboarding_creature_tapped` with this
/// page's step, as the meet page's do. The page drew the carousel's tank here first,
/// a rounded square with the still creature in it, which read as a picture of the creature
/// rather than the creature. It gives way as the keyboard rises - `OnboardingNamingLayout` has
/// how - is decorative to VoiceOver, and draws at rest in snapshots.
///
/// **Laid out like a question page**: the title at the top leading edge and the line under
/// it (`OnboardingPageHeader`), then the creature and the field as one block, centred in the
/// room left, and the creature centred between the header and the field. Its Continue is the shell's, in the pinned bar, which rides above the
/// keyboard. The keyboard itself is raised by the shell a beat after the page arrives, and
/// taken down when it leaves (`OnboardingScreenContent`), since the focus it moves is the
/// shell's.
///
/// **The words are drawn above the creature's scene**, which reaches well past the creature
/// (`OnboardingMeetLayout.motionRoom`): the field takes its own taps with the scene under it,
/// and bubbles rise behind the title rather than over it, as they pass behind the tank's chrome.
///
/// **A scroll view that clips only while it scrolls.** The page scrolls where its words outgrow
/// it - a large text size, or a small phone with the keyboard up - and there the clip keeps the
/// words from sliding under the top band and the pinned bar. Anywhere else it would cut the
/// creature's bubbles off at the top band, where the meet page's float on into the water. The
/// page never scrolls with the creature drawn, since the creature gives its room up first.
struct OnboardingNamingScreen: View {

    @Binding var name: String
    /// The creature the reader chose, drawn grown up. `nil` only for a page opened without
    /// one, which the tour never does: it draws no creature.
    let companion: Species?
    let reduceMotion: Bool
    /// The height of the whole screen the tour fills, safe areas included, which the keyboard
    /// does not change. The carousel's tanks are a third of it, and the creature is drawn at the
    /// size it had in one.
    let screenHeight: CGFloat
    let isNameFocused: FocusState<Bool>.Binding
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    /// The keyboard's Return: the page's Continue, so the key moves the reader on and the
    /// keyboard is never taken down while the page is on screen.
    let onReturn: @MainActor () -> Void
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// What the carousel's tank side is rounded to (`CreatureCarouselGeometry.side`), so the
    /// creature comes out at exactly the carousel's size.
    @Environment(\.displayScale) private var displayScale

    /// How tall the page's content is, measured: the page's own height, or more where its words
    /// outgrow it, which is when it scrolls and clips.
    @State private var contentHeight: CGFloat = 0

    /// Spelled out because the private state and environment above would otherwise make the
    /// memberwise initializer private, out of reach of the shell that builds the page.
    init(
        name: Binding<String>,
        companion: Species?,
        reduceMotion: Bool,
        screenHeight: CGFloat,
        isNameFocused: FocusState<Bool>.Binding,
        onCreatureGesture: @escaping @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void,
        onReturn: @escaping @MainActor () -> Void,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    ) {
        self._name = name
        self.companion = companion
        self.reduceMotion = reduceMotion
        self.screenHeight = screenHeight
        self.isNameFocused = isNameFocused
        self.onCreatureGesture = onCreatureGesture
        self.onReturn = onReturn
        self.focusedStep = focusedStep
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                OnboardingNamingLayout(pageHeight: viewport.size.height, creature: creatureSize) {
                    OnboardingPageHeader(
                        title: Text("Onboarding.Naming.Title", bundle: .module),
                        subtitle: Text("Onboarding.Naming.Subtitle", bundle: .module),
                        step: .naming,
                        focusedStep: focusedStep
                    )
                    .zIndex(1)

                    // Always a view, never an empty one: the layout places its three children
                    // by position, and gives this one no room where there is no creature.
                    picture

                    CompanionNameField(
                        name: $name,
                        label: Text("Onboarding.Naming.Placeholder", bundle: .module),
                        prompt: companion?.suggestedNameText
                            ?? Text("Onboarding.Naming.Placeholder", bundle: .module),
                        focus: isNameFocused,
                        fieldAccessibilityID: AccessibilityID.Onboarding.namingField,
                        counterAccessibilityID: AccessibilityID.Onboarding.namingCounter,
                        onReturn: onReturn
                    )
                    .zIndex(1)
                }
                .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // The keyboard stays up for as long as the page is on screen: a drag on a page
            // that scrolls does not take it down, and Return is Continue.
            .scrollDismissesKeyboard(.never)
            // Where the page is taller than its viewport - a large text size, or a small
            // phone with the keyboard up - the keyboard rising keeps the page's bottom in
            // view, which is where the field is, rather than its top.
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollClipDisabled(
                !OnboardingNamingLayout.scrolls(contentHeight: contentHeight, pageHeight: viewport.size.height)
            )
        }
    }

    // MARK: The creature

    /// The creature the page draws, or `nil` for none: no companion.
    private var creature: CreatureShowcaseView.Creature? {
        guard let companion else { return nil }
        return OnboardingShowcase.namingCreature(for: companion)
    }

    /// The creature at the size the carousel drew it at, before the page's room is counted, or
    /// `.zero` for none - a sprite that has not shipped included.
    private var creatureSize: CGSize {
        guard
            let creature,
            let sprite = CreatureSpriteAtlas.spriteImage(for: creature.species, stage: creature.stage)
        else { return .zero }
        return OnboardingNamingLayout.creatureSize(
            forSprite: sprite.size,
            carouselTankSide: CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale)
        )
    }

    /// The creature in the page's water, its canvas exactly the size the layout gives it, and
    /// its scene reaching past that by the room its reactions need, as the meet page's does.
    ///
    /// **Drawn only once the layout gives it a size.** The layout's zero is a creature that
    /// has given its room up, and a scene around a canvas of nothing would still be a scene.
    private var picture: some View {
        GeometryReader { proxy in
            if let creature, proxy.size.width > 0, proxy.size.height > 0 {
                OnboardingCreatureCanvas(
                    creatures: [creature],
                    room: OnboardingMeetLayout.motionRoom(forCreature: proxy.size),
                    reduceMotion: reduceMotion,
                    onGesture: onCreatureGesture
                )
            }
        }
        // Decorative to VoiceOver, as the meet page's picture is: a touch plays a reaction as a
        // delight, and the title and the field say what the page is for.
        .accessibilityHidden(true)
    }
}

/// The naming page's layout: the header at the top, and under it the creature and the field
/// as one block, centred in the room left - a question page's arrangement, with the creature
/// where the options go.
///
/// **The creature takes whatever room the header and the field leave it**, up to the size the
/// carousel drew it at. So on arrival it is the creature the reader just tapped, at the same
/// size, and as the keyboard rises a beat later it shrinks rather than pushing the field under
/// the keyboard, keeping its proportions. Where too little room is left for a creature worth
/// drawing - a small phone with the keyboard up - it gives its room up altogether, and the
/// field and the title keep theirs.
///
/// **The block places the field; the creature is centred above it.** The creature and the
/// field are centred as one block to decide where the field goes, and the creature is then
/// drawn midway between the header and the field, so the water above it matches the water
/// below. Centring the block alone left the creature sitting on its field with the page's
/// spare room all above it, which on an iPad was most of the screen.
///
/// **A layout of its own because of the order the room is worked out in.** The creature's size
/// depends on how tall the header and the field turn out at this width and text size, and
/// the page is a scroll view, whose content is offered no height to share out. So it is
/// handed the viewport's height, measures the header and the field, and gives the creature the
/// rest.
struct OnboardingNamingLayout: Layout {

    /// The height of the page's viewport, which the keyboard shrinks.
    let pageHeight: CGFloat
    /// The creature at its full size (`creatureSize(forSprite:carouselTankSide:)`), or `.zero`
    /// for none.
    let creature: CGSize

    enum Metrics {
        /// Under the shell's top band, which already keeps the chrome clear.
        static let topPadding = OnboardingQuestionMetrics.topPadding
        /// The least room between the header and the creature. Smaller than a question page's,
        /// because it is only ever reached with the keyboard up, where every point goes to
        /// the creature; with the keyboard down the block is centred well clear of it.
        static let headerGap: CGFloat = 16
        /// Between the creature and the field.
        static let creatureGap: CGFloat = 16
        /// The least room between the field and the pinned bar, reached only with the
        /// keyboard up, like `headerGap`.
        static let bottomGap: CGFloat = 12
        /// The smallest creature worth drawing, by its longest edge. Much smaller, it reads as
        /// an icon rather than as the reader's companion.
        static let minimumLongestEdge: CGFloat = 64
    }

    /// Where each child goes, and how tall the page is.
    struct Plan: Equatable {
        var headerHeight: CGFloat
        /// The creature as the page draws it; `.zero` once it has given its room up.
        var creature: CGSize
        var fieldHeight: CGFloat
        /// The room between the header and the creature (or the field, with no creature), were
        /// the two drawn as one block. It decides where the field goes.
        var gapAboveBlock: CGFloat
        /// The room between the header and the creature as drawn: half the room between the
        /// header and the field that the creature leaves, so it is centred between the two.
        var gapAboveCreature: CGFloat
        /// The page's height: the viewport's, or more where its content needs more, and
        /// then it scrolls.
        var height: CGFloat
    }

    /// How far past the page the block may reach before the page counts as outgrown: a
    /// rounding error's worth. A creature shrunk to the room left fills the page exactly, and
    /// rounding can put the block a hair past it, which is not a page that has to scroll.
    static let overflowTolerance: CGFloat = 0.01

    /// The creature at the size the carousel drew it at: `sprite` fitted, at its own
    /// proportions, into the water a carousel tank `side` points square leaves around its
    /// creature (`CreatureCarouselRoster.creatureFrame`). `.zero` for a sprite or a tank with
    /// no size.
    static func creatureSize(forSprite sprite: CGSize, carouselTankSide side: CGFloat) -> CGSize {
        guard sprite.width > 0, sprite.height > 0, side > 0 else { return .zero }
        let frame = CreatureCarouselRoster.creatureFrame
        let scale = min(side * frame.width / sprite.width, side * frame.height / sprite.height)
        return CGSize(width: sprite.width * scale, height: sprite.height * scale)
    }

    /// The creature as the page draws it: `creature` shrunk, at its own proportions, to the
    /// room the header and the field leave it and to the page's width, never grown, and
    /// `.zero` where that leaves its longest edge under `Metrics.minimumLongestEdge`.
    static func drawnCreature(
        pageHeight: CGFloat,
        headerHeight: CGFloat,
        fieldHeight: CGFloat,
        width: CGFloat,
        creature: CGSize
    ) -> CGSize {
        guard creature.width > 0, creature.height > 0 else { return .zero }
        let room = pageHeight
            - Metrics.topPadding - headerHeight - Metrics.headerGap
            - Metrics.creatureGap - fieldHeight - Metrics.bottomGap
        let scale = max(0, min(1, width / creature.width, room / creature.height))
        let drawn = CGSize(width: creature.width * scale, height: creature.height * scale)
        guard max(drawn.width, drawn.height) >= Metrics.minimumLongestEdge else { return .zero }
        return drawn
    }

    /// The whole page, from the measured heights of its header and field.
    static func plan(
        pageHeight: CGFloat,
        headerHeight: CGFloat,
        fieldHeight: CGFloat,
        width: CGFloat,
        creature: CGSize
    ) -> Plan {
        let drawn = drawnCreature(
            pageHeight: pageHeight,
            headerHeight: headerHeight,
            fieldHeight: fieldHeight,
            width: width,
            creature: creature
        )
        let block = drawn.height + (drawn.height > 0 ? Metrics.creatureGap : 0) + fieldHeight
        let content = Metrics.topPadding + headerHeight + Metrics.headerGap + block + Metrics.bottomGap
        let height = content > pageHeight + overflowTolerance ? content : pageHeight
        // The room under the header, shared out above and below the block as a question
        // page's two spacers share theirs: centred, but never nearer the header than
        // `headerGap` or the bar than `bottomGap`. The page is at least `content` tall, bar a
        // rounding error, so the room holds both.
        let room = height - Metrics.topPadding - headerHeight - block
        let above = min(max(room / 2, Metrics.headerGap), room - Metrics.bottomGap)
        // Between the header and the field the creature leaves `above` plus `creatureGap`,
        // shared evenly on either side of it.
        let aboveCreature = drawn.height > 0 ? (above + Metrics.creatureGap) / 2 : above
        return Plan(
            headerHeight: headerHeight,
            creature: drawn,
            fieldHeight: fieldHeight,
            gapAboveBlock: above,
            gapAboveCreature: aboveCreature,
            height: height
        )
    }

    /// Whether a page whose content measures `contentHeight` in a viewport `pageHeight` tall
    /// scrolls: whether its words outgrew it. The layout reports the viewport's own height
    /// whenever the page fits, so anything past it by more than a rounding error is a page
    /// that scrolls.
    static func scrolls(contentHeight: CGFloat, pageHeight: CGFloat) -> Bool {
        contentHeight > pageHeight + 0.5
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let page = plan(width: bounds.width, subviews: subviews)
        let (header, picture, field) = (subviews[0], subviews[1], subviews[2])

        var y = bounds.minY + Metrics.topPadding
        header.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.headerHeight)
        )
        y += page.headerHeight

        picture.place(
            at: CGPoint(x: bounds.midX, y: y + page.gapAboveCreature),
            anchor: .top,
            proposal: ProposedViewSize(page.creature)
        )
        y += page.gapAboveBlock
        if page.creature.height > 0 {
            y += page.creature.height + Metrics.creatureGap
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
            creature: creature
        )
    }
}
