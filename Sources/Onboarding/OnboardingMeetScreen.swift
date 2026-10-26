import CreatureSimulation
import Models
import SharedUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The tour's fourth page: "Say hi to Pip" over the companion the reader has just chosen and
/// named, at its first growth stage, swimming in its own water, with the tank's steps bar under
/// it to drag. The payoff for naming it, and the bridge into the questions, which from here on
/// plan the walks the two of them take together.
///
/// **The first stage rather than the adult**, because it is what the tank shows on day one;
/// the carousel and the naming page have already shown what it grows into. Several first
/// stages are eggs, larvae or polyps, which the page's "starts out small" covers.
///
/// **The bar makes "it grows up as you walk" something the reader does**, where a picture
/// alone gets about a second. Dragging the tank's own bar (`OnboardingMeetGrowthBar`) through
/// a first tank's steps grows the companion a stage at a time, each with the tank's stage-up,
/// and dragging it back swaps the earlier stage straight back (`OnboardingFeature.MeetGrowth`).
/// It is optional, and nothing is kept: Let's go is enabled throughout, and the tank the
/// purchase starts still starts at no steps.
///
/// **Its picture is a pitch page's.** The creature floats in the page's water with no frame
/// behind it, on the tank's own swim, and answers a tap and a double tap with the tank's own
/// reactions (`CreatureShowcaseView`), which count as `onboarding_creature_tapped` with this
/// page's step, as the rating page's do. It grows with a screen taller than any phone's
/// (`OnboardingPitchArt.Metrics.pictureScale`), is decorative to VoiceOver, draws at rest in
/// snapshots, and is dropped at accessibility text sizes, the bar with it.
///
/// **Laid out like one, too**: the picture, the bar under it, then a centred headline and the
/// line under that (`OnboardingMeetLayout`), the creature centred above the bar and the copy
/// centred below it. The creature gives way to the rest first. Unlike a pitch
/// page it scrolls where it must: its copy carries a name of up to 32 characters, twice.
///
/// **Its Let's go is the shell's**, in the pinned bar (`OnboardingStepControls`).
struct OnboardingMeetScreen: View {

    /// The companion the tour kept. `nil` only for a page opened without one, which the tour
    /// never does: it draws no creature and no bar.
    let companion: Species?
    /// The name the tour kept, or `nil` for the page's no-name copy.
    let name: String?
    /// Where the companion is in growing up under the bar, and whether the reader has
    /// dragged it yet: the reducer's (`OnboardingFeature.MeetGrowth`).
    let growth: OnboardingFeature.MeetGrowth
    let reduceMotion: Bool
    /// The height of the screen the tour gets, its safe areas left out, which grows the
    /// picture on an iPad as it grows a pitch page's.
    let screenHeight: CGFloat
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    /// A drag on the bar began.
    let onGrowthDragBegan: () -> Void
    /// The growth segment under the reader's finger changed, to the one handed in.
    let onGrowthSegmentReached: (Int) -> Void
    /// VoiceOver swiped the bar a stage up or down.
    let onGrowthAdjusted: (OnboardingFeature.MeetGrowth.Adjustment) -> Void
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding

    /// Not `private`, as on the pitch pages: a private stored property can make the
    /// memberwise initializer private too, out of reach of the shell that builds the page.
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    /// A visual preview only: automatic growth never changes the reducer's interaction state
    /// or emits its drag and grown-up events. A real drag always takes precedence.
    @State var demonstrationStage: Int? = nil

    var body: some View {
        GeometryReader { viewport in
            // The first of three pages that fits. The creature over the bar it grows on, which
            // is the page at every text size short of the accessibility ones on every phone,
            // bar a name near the cap on the smallest. The creature alone over its copy where
            // the two do not fit, which is the page as it was before the bar. And that page
            // scrolling, where the copy alone outgrows it.
            //
            // **Pages rather than a bar the layout drops**, because a layout cannot take away
            // what it places: a bar given no room would still draw, and still take a drag.
            // `ViewThatFits` builds only the page it chooses, and the page with the bar reports
            // more than the room it has wherever its creature would come out too small
            // (`OnboardingMeetLayout.plan`), which is what passes it over. The bar is never
            // drawn without the creature it grows.
            //
            // **A scroll view only for the last**, because a scroll view clips its content to
            // its bounds, and the creature's scene draws well past its own: bubbles rise above
            // it and a flip sweeps around it (`motionRoom`). Unclipped, they float on into the
            // water under the shell's top band, as page one's do. By the time the page has to
            // scroll, the creature has given its room up. Nor would a drag sit well in one.
            ViewThatFits(in: .vertical) {
                if let ladder {
                    growingPage(height: viewport.size.height, species: ladder.species, box: ladder.box)
                }
                page(height: viewport.size.height)
                ScrollView {
                    page(height: viewport.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    /// The creature over its bar and its copy. The creature's canvas holds every stage of its
    /// ladder (`ladder`), so it does not change size as the companion grows, and nothing on
    /// the page moves under the finger dragging the bar.
    private func growingPage(height: CGFloat, species: Species, box: CGSize) -> some View {
        OnboardingMeetLayout(pageHeight: height, creature: box, pictureScale: pictureScale) {
            picture
            OnboardingMeetGrowthBar(
                species: species,
                name: name,
                growth: growth,
                reduceMotion: reduceMotion,
                onDragBegan: onGrowthDragBegan,
                onSegmentReached: onGrowthSegmentReached,
                onAdjusted: onGrowthAdjusted,
                onDemonstrationStageChanged: { demonstrationStage = $0 }
            )
            // Above the creature's scene, which reaches down past the creature over the bar
            // (`motionRoom`): the bar takes a drag on it, and the scene only a touch on the
            // creature.
            .zIndex(1)
            copy
        }
    }

    /// The creature alone over its copy, hugging the stage it is drawn at: the page without
    /// the bar, and with no creature at all at an accessibility text size.
    private func page(height: CGFloat) -> some View {
        OnboardingMeetLayout(
            pageHeight: height,
            creature: creatureSize,
            pictureScale: pictureScale
        ) {
            picture
            copy
        }
    }

    /// What the screen's height asks the picture to grow by: 1 on every phone.
    private var pictureScale: CGFloat {
        OnboardingPitchArt.Metrics.pictureScale(forPageHeight: screenHeight)
    }

    // MARK: The creature

    /// The creature the page draws, at the stage the bar has grown it to, or `nil` for none:
    /// no companion, or an accessibility text size, where the page needs every point for its
    /// copy.
    private var creature: CreatureShowcaseView.Creature? {
        guard !dynamicTypeSize.isAccessibilitySize, let companion else { return nil }
        let stage = growth.hasDragged ? growth.drawnStage : (demonstrationStage ?? growth.drawnStage)
        return OnboardingShowcase.meetCreature(for: companion, atStage: stage)
    }

    /// The creature's size on a phone at the stage it is drawn at, before the page's room is
    /// counted, or `.zero` for none - a sprite that has not shipped included.
    private var creatureSize: CGSize {
        guard
            let creature,
            let sprite = CreatureSpriteAtlas.spriteImage(for: creature.species, stage: creature.stage)
        else { return .zero }
        return OnboardingMeetLayout.creatureSize(forSprite: sprite.size)
    }

    /// The companion and the box every stage of its ladder fits into on a phone, for the page
    /// with the bar: `nil` where there is no creature to draw, or no sprite of it has shipped.
    private var ladder: (species: Species, box: CGSize)? {
        guard creature != nil, let companion else { return nil }
        let box = OnboardingMeetLayout.creatureSize(forSprites: companion.growthStages.compactMap {
            CreatureSpriteAtlas.spriteImage(for: companion, stage: $0)?.size
        })
        guard box.width > 0, box.height > 0 else { return nil }
        return (companion, box)
    }

    /// The creature in the page's water, its canvas exactly the size the layout gives it, and
    /// its scene reaching past that by the room its reactions need. The creature is drawn
    /// aspect-fit into the whole canvas: on the page with the bar that is the box its whole
    /// ladder fits, where each stage comes out at its own size.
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
        // Decorative to VoiceOver, as a pitch page's picture is: a touch plays a reaction as a
        // delight, and the copy says in words who this is. The bar says how grown it is.
        .accessibilityHidden(true)
    }

    // MARK: The copy

    /// The headline and the line under it, centred: a pitch page's copy.
    private var copy: some View {
        VStack(spacing: 12) {
            title
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, OnboardingMeetLayout.Metrics.horizontalMargin)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focusedStep, equals: .meet)

            subtitle
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, OnboardingMeetLayout.Metrics.subtitleMargin)
        }
        .frame(maxWidth: .infinity)
    }

    /// "Say hi to Pip", or to "your companion" with no name kept. The name is the reader's own
    /// text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.Meet.Title.NoName", bundle: .module) }
        return Text("Onboarding.Meet.Title \(name)", bundle: .module)
    }

    /// Who is on screen, that it grows as the reader walks, and what the questions ahead are
    /// for.
    private var subtitle: Text {
        guard let name else { return Text("Onboarding.Meet.Subtitle.NoName", bundle: .module) }
        return Text("Onboarding.Meet.Subtitle \(name)", bundle: .module)
    }
}

// MARK: - The layout

/// The meet page's layout: the creature, the steps bar under it when the page draws one, and
/// the copy, one block centred in the page, which is where a pitch page's two spacers put its
/// picture and its copy. The rating page lays itself out the same way, with no bar.
///
/// **The creature takes the room the rest leaves it**, up to its size on this page. At the
/// default text size that is its full size, bar the longest names on the smallest phones,
/// and a larger text size shrinks it rather than pushing the copy under the shell's bars.
/// The bar and the copy keep their heights: the creature gives way first. Where too little
/// room is left for a creature worth drawing, it gives its room up and the copy keeps the
/// page; where the copy alone outgrows the page, the page grows to hold it, and scrolls.
///
/// **With the bar, the creature and bar stay together** (`barPlan`): a fixed gap connects the
/// creature to the control that grows it. The spare room sits above that group, between it and
/// the copy, and under the copy. The bar stays as wide as Let's go under it.
///
/// **With the bar, the creature never gives its room up here.** A bar with nothing above it
/// to grow would be a control for nothing, and a layout cannot take away a view it places.
/// So below the smallest creature worth drawing it is drawn at that size and the page reports
/// the room that takes, which is more than it has: the page with the bar does not fit, and the
/// meet page falls back to its page without one (`OnboardingMeetScreen`).
///
/// **The block hugs the creature.** First stages run from the giant squid's paralarva, four
/// times as tall as it is wide, to the viperfish's hatchling, ten times as wide as it is
/// tall, and a picture as tall as the tallest of them would leave a thin larva floating far
/// above its own name. So the picture is exactly the creature's size, and every creature
/// sits the same distance above what is under it. With the bar the creature grows through its
/// ladder, so the picture is the box the whole ladder fits (`creatureSize(forSprites:)`),
/// which keeps the page still under a finger dragging the bar.
///
/// **A layout of its own for the order the room is worked out in**, the naming page's reason:
/// the creature's size depends on how tall the copy and the bar turn out at this width and
/// text size, which only a layout can measure before it places anything.
///
/// Two subviews, the picture and the copy, or three, with the bar between them.
struct OnboardingMeetLayout: Layout {

    /// The height of the page, between the shell's top band and its pinned bar.
    let pageHeight: CGFloat
    /// The creature at its size on a phone (`creatureSize(forSprite:)`, or with the bar
    /// `creatureSize(forSprites:)`), or `.zero` for none.
    let creature: CGSize
    /// What the screen's height asks the creature to grow by
    /// (`OnboardingPitchArt.Metrics.pictureScale`): 1 on every phone.
    let pictureScale: CGFloat

    enum Metrics {
        /// The box a creature is fitted into on a phone, at its own proportions: as wide as
        /// page one drew its betta before its phone replaced it, and about as tall as the
        /// carousel draws the adult in its tank. A wide larva fills the width and a tall one the height, the way the
        /// tank fits any sprite into its own box rather than stretching one to fill it.
        static let creatureBox = CGSize(width: 291, height: 220)
        /// Between the creature and the headline, and the least room above the block and
        /// below it: a pitch page's spacing. The page with the bar shares its room out
        /// differently (`barPlan`).
        static let spacing: CGFloat = OnboardingPitchArt.Metrics.pageSpacing
        /// The fixed gap between the creature and its bar, and the least room in the three
        /// flexible gaps around the creature-and-bar group and the copy.
        static let barPageGap: CGFloat = OnboardingPitchArt.Metrics.pageSpacing
        /// The headline's clearance from the page's edges, and the creature's: the forward
        /// button's margin, as page one's words keep.
        static let horizontalMargin: CGFloat = OnboardingPitchArt.Metrics.horizontalMargin
        /// The line under the headline keeps further in, as on every pitch page.
        static let subtitleMargin: CGFloat = 32
        /// The smallest creature worth drawing, by its longest edge: about half its size on a
        /// phone. Smaller, it reads as an icon rather than as the reader's companion.
        static let minimumLongestEdge: CGFloat = 120
        /// How far a flip lifts the creature as it turns: the hop in
        /// `CreatureReactionAnimation`'s flip.
        static let flipHop: CGFloat = 22
    }

    /// Where each child goes, and how tall the page is.
    struct Plan: Equatable {
        /// The creature as the page draws it; `.zero` once it has given its room up.
        var creature: CGSize
        /// The space between the creature and the bar; nothing without a bar or a creature.
        var barGap: CGFloat
        /// The bar's height as the page places it, and its width; nothing without a bar, or
        /// without a creature for it to grow.
        var barHeight: CGFloat
        var barWidth: CGFloat
        /// The space above the headline: under the bar, or under the creature without one.
        /// Nothing with no creature.
        var gap: CGFloat
        var copyHeight: CGFloat
        /// Where the block starts, from the top of the page.
        var blockTop: CGFloat
        /// The page's height: the page's own, or more where the copy needs more, and then it
        /// scrolls - or, with the bar, where the smallest creature does not fit above it.
        var height: CGFloat
    }

    /// How far past the page the block may reach before the page counts as outgrown: a
    /// rounding error's worth, well short of a device pixel.
    static let overflowTolerance: CGFloat = 0.01

    /// A creature's size on a phone: its sprite fitted into `Metrics.creatureBox` at the
    /// sprite's own proportions. `.zero` for a sprite with no size.
    static func creatureSize(forSprite sprite: CGSize) -> CGSize {
        guard sprite.width > 0, sprite.height > 0 else { return .zero }
        let box = Metrics.creatureBox
        let scale = min(box.width / sprite.width, box.height / sprite.height)
        return CGSize(width: sprite.width * scale, height: sprite.height * scale)
    }

    /// A creature's box on a phone through its whole ladder, from the sprite of each of its
    /// stages: the smallest box holding every stage at its size on this page
    /// (`creatureSize(forSprite:)`). `.zero` for no sprites.
    ///
    /// **Each stage fitted into it comes out exactly that size.** The box is as wide as the
    /// widest stage and as tall as the tallest, and never larger than `Metrics.creatureBox`,
    /// so a stage fitted into it still binds on the side it bound on in the creature box. So
    /// the creature changes form and never size as it grows, the tank's rule, and the page
    /// does not move under the finger dragging it.
    static func creatureSize(forSprites sprites: [CGSize]) -> CGSize {
        sprites.map(creatureSize(forSprite:)).reduce(CGSize.zero) { box, stage in
            CGSize(width: max(box.width, stage.width), height: max(box.height, stage.height))
        }
    }

    /// How wide the bar is on a page `width` points wide: the page less its margins, the room
    /// the pinned bar gives Let's go under it, so the two line up.
    static func barWidth(forPageWidth width: CGFloat) -> CGFloat {
        max(0, width - 2 * Metrics.horizontalMargin)
    }

    /// The whole page, from the measured heights of its copy and, when it draws one, its bar.
    ///
    /// **The creature grows on an iPad by `pictureScale`**, and so do the gaps under it, as
    /// a pitch page's does, so it keeps the distance from what is under it it has on a phone,
    /// in proportion. It is narrowed to the page's margins on a page too narrow for it, and
    /// shrunk to the height the rest and the page's spacing leave it - solved with the gaps
    /// under it, which shrink with it back to their phone sizes but no further.
    ///
    /// - Parameter barHeight: The bar's height at `barWidth(forPageWidth:)`, or `nil` for a
    ///   page without one, which `barPlan` lays out instead.
    static func plan(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        creature: CGSize,
        pictureScale: CGFloat,
        barHeight: CGFloat? = nil
    ) -> Plan {
        if let barHeight {
            return barPlan(
                pageHeight: pageHeight,
                copyHeight: copyHeight,
                width: width,
                creature: creature,
                pictureScale: pictureScale,
                barHeight: barHeight
            )
        }
        let spacing = Metrics.spacing
        // The gap above the headline, which grows with the creature past its phone size.
        let gaps = spacing
        var scale: CGFloat = 0
        if creature.width > 0, creature.height > 0 {
            let room = max(0, width - 2 * Metrics.horizontalMargin)
            let byWidth = min(max(1, pictureScale), room / creature.width)
            // Everything but the creature and the gaps that grow with it: the copy, the bar,
            // and the least room above the block and below it.
            let left = pageHeight - copyHeight - (barHeight ?? 0) - 2 * spacing
            // At its phone size or smaller the gaps are their phone sizes; grown past it, they
            // grow with it. The two meet where the creature is exactly its phone size.
            let byHeight = left - gaps <= creature.height
                ? (left - gaps) / creature.height
                : left / (creature.height + gaps)
            scale = max(0, min(byWidth, byHeight))
            let least = Metrics.minimumLongestEdge / max(creature.width, creature.height)
            if scale < least {
                // Alone, it gives its room up.
                scale = 0
            }
        }
        let grown = max(1, scale)
        let drawn = CGSize(width: creature.width * scale, height: creature.height * scale)
        let gap = scale > 0 ? spacing * grown : 0
        let block = drawn.height + gap + copyHeight
        // A creature shrunk to the room left fills the page exactly, and rounding can put the
        // block a hair past it. That is not a page that has to scroll, and reporting it as one
        // would send the page to its scrolling branch, which clips the creature's scene.
        let needed = block + 2 * spacing
        let height = needed > pageHeight + Self.overflowTolerance ? needed : pageHeight
        return Plan(
            creature: drawn,
            barGap: 0,
            barHeight: 0,
            barWidth: 0,
            gap: gap,
            copyHeight: copyHeight,
            blockTop: (height - block) / 2,
            height: height
        )
    }

    /// The page with the bar: the creature and its bar separated by a fixed, small gap. Spare
    /// room is shared above them, between the bar and the copy, and below the copy, so a taller
    /// phone does not push the control away from the creature it grows.
    ///
    /// **The creature takes what the rest leaves it**, up to its size on this page, grown on an
    /// iPad and narrowed to the page's margins, with each gap kept at `Metrics.barPageGap` or
    /// more. Below the smallest creature worth drawing it keeps that size and the page reports
    /// the room that takes, which is more than it has (see the type).
    static func barPlan(
        pageHeight: CGFloat,
        copyHeight: CGFloat,
        width: CGFloat,
        creature: CGSize,
        pictureScale: CGFloat,
        barHeight: CGFloat
    ) -> Plan {
        let least = Metrics.barPageGap
        var scale: CGFloat = 0
        if creature.width > 0, creature.height > 0 {
            let room = max(0, width - 2 * Metrics.horizontalMargin)
            let byWidth = min(max(1, pictureScale), room / creature.width)
            let byHeight = (pageHeight - copyHeight - barHeight - 4 * least) / creature.height
            let smallest = Metrics.minimumLongestEdge / max(creature.width, creature.height)
            scale = max(smallest, min(byWidth, byHeight))
        }
        let drawn = CGSize(width: creature.width * scale, height: creature.height * scale)
        let hasCreature = scale > 0
        // No creature, no bar to grow it: the copy alone, centred.
        let bar = hasCreature ? barHeight : 0
        let barGap = hasCreature ? least : 0
        let gaps: CGFloat = hasCreature ? 3 : 2
        let content = drawn.height + barGap + bar + copyHeight
        let needed = content + gaps * least
        let height = needed > pageHeight + Self.overflowTolerance ? needed : pageHeight
        let gap = (height - content) / gaps
        return Plan(
            creature: drawn,
            barGap: barGap,
            barHeight: bar,
            barWidth: hasCreature ? Self.barWidth(forPageWidth: width) : 0,
            gap: hasCreature ? gap : 0,
            copyHeight: copyHeight,
            blockTop: gap,
            height: height
        )
    }

    /// Room around a creature drawn at `size` that its scene draws into but the page does
    /// not lay out: a pitch page's (`OnboardingPitchArt.Metrics.motionRoom`), and more
    /// wherever a reaction needs it.
    ///
    /// **A flip turns the creature a full circle about its centre**, so its corners sweep a
    /// circle as wide as its diagonal, and it hops as it turns. A pitch page's canvas is
    /// taller than its creature and holds most of that sweep itself; this page's canvas is
    /// the creature, so the room holds it instead - more of it the longer the creature, which
    /// is the wide larvae, and on an iPad, where the creature is bigger but a reaction's
    /// distances are not.
    ///
    /// **As much room below the creature as above it.** Its scene is transparent and nothing
    /// under it takes a tap but the bar, which is drawn above the scene - the copy takes none,
    /// and the shell's pinned bar is drawn above the page - and a double tap's plume leaves
    /// downwards from a creature drawn with its rear at the bottom of the frame, as the crab's
    /// hatchling is.
    static func motionRoom(forCreature size: CGSize) -> EdgeInsets {
        let pitch = OnboardingPitchArt.Metrics.motionRoom
        let sweep = (size.width * size.width + size.height * size.height).squareRoot() / 2
        let upAndDown = max(0, sweep - size.height / 2)
        let across = max(0, sweep - size.width / 2)
        return EdgeInsets(
            top: max(pitch.top, upAndDown + Metrics.flipHop),
            leading: max(pitch.leading, across),
            bottom: max(pitch.top, upAndDown),
            trailing: max(pitch.trailing, across)
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let copy = subviews.last, subviews.count == 2 || subviews.count == 3 else { return .zero }
        let width = proposal.width ?? copy.sizeThatFits(.unspecified).width
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let picture = subviews.first, let copy = subviews.last, subviews.count == 2 || subviews.count == 3 else {
            return
        }
        let page = plan(width: bounds.width, subviews: subviews)

        var y = bounds.minY + page.blockTop
        picture.place(
            at: CGPoint(x: bounds.midX, y: y),
            anchor: .top,
            proposal: ProposedViewSize(page.creature)
        )
        y += page.creature.height

        if subviews.count == 3 {
            y += page.barGap
            subviews[1].place(
                at: CGPoint(x: bounds.midX, y: y),
                anchor: .top,
                proposal: ProposedViewSize(width: page.barWidth, height: page.barHeight)
            )
            y += page.barHeight
        }
        y += page.gap

        copy.place(
            at: CGPoint(x: bounds.minX, y: y),
            proposal: ProposedViewSize(width: bounds.width, height: page.copyHeight)
        )
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        let barHeight: CGFloat? = subviews.count == 3
            ? subviews[1].sizeThatFits(ProposedViewSize(
                width: Self.barWidth(forPageWidth: width),
                height: nil
            )).height
            : nil
        return Self.plan(
            pageHeight: pageHeight,
            copyHeight: subviews[subviews.count - 1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height,
            width: width,
            creature: creature,
            pictureScale: pictureScale,
            barHeight: barHeight
        )
    }
}
