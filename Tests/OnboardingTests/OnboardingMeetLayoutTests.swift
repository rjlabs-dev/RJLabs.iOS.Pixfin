import AppDependencies
import CoreGraphics
import Models
import SharedUI
import SwiftUI
import Testing
import UIKit

@testable import Onboarding

/// How the meet page shares out its room (`OnboardingMeetLayout`): the creature, at its own
/// proportions, takes what the copy and the bar under it leave it up to its size on this page,
/// grows on an iPad with the gaps under it, and gives its room up where too little is left for
/// one worth drawing - or, over the bar, keeps its smallest size and reports the page it needs,
/// so the meet page falls back to its page without the bar; the creature, the bar and the copy
/// sit centred in the page as one block; and the page grows to scroll only when the copy alone
/// outgrows it.
///
/// The copy's height is the one the page measures on a 375 pt phone at the default text size,
/// rounded: a two-line title over a three-line subtitle. The bar's is its label row, its track
/// and the one line under it, with the room the thumb needs between them.
struct OnboardingMeetLayoutTests {

    typealias MeetLayout = OnboardingMeetLayout

    private static let copy: CGFloat = 160
    private static let bar: CGFloat = 82
    private static let phoneWidth: CGFloat = 375
    /// The page on that phone's first launch: 812 pt, less its status bar, home indicator,
    /// the shell's top band and its pinned bar.
    private static let phonePage: CGFloat = 596
    private static let spacing = MeetLayout.Metrics.spacing

    /// A wide creature and a tall one at their phone sizes, from the shapes of two real first
    /// stages: the goldfish's hatchling, fitted by the box's width, and the jellyfish's polyp,
    /// fitted by its height.
    private static let wide = MeetLayout.creatureSize(forSprite: CGSize(width: 1554, height: 353))
    private static let tall = MeetLayout.creatureSize(forSprite: CGSize(width: 886, height: 1406))

    private static func plan(
        pageHeight: CGFloat = phonePage,
        copyHeight: CGFloat = copy,
        width: CGFloat = phoneWidth,
        creature: CGSize = tall,
        pictureScale: CGFloat = 1,
        barHeight: CGFloat? = nil
    ) -> MeetLayout.Plan {
        MeetLayout.plan(
            pageHeight: pageHeight,
            copyHeight: copyHeight,
            width: width,
            creature: creature,
            pictureScale: pictureScale,
            barHeight: barHeight
        )
    }

    // MARK: The creature's size

    /// The tank fits any sprite into its box rather than stretching it to fill one, and so does
    /// the page: a wide larva fills the box's width and a tall polyp its height.
    @Test("a creature is fitted into the box at its own proportions: a wide one by the width, a tall one by the height")
    func creatureFitsTheBox() {
        let box = MeetLayout.Metrics.creatureBox
        #expect(abs(Self.wide.width - box.width) < 0.001)
        #expect(abs(Self.wide.width / Self.wide.height - CGFloat(1554) / 353) < 0.001)
        #expect(abs(Self.tall.height - box.height) < 0.001)
        #expect(abs(Self.tall.width / Self.tall.height - CGFloat(886) / 1406) < 0.001)
        #expect(MeetLayout.creatureSize(forSprite: .zero) == .zero)
    }

    /// Every creature the companion page offers has a first stage the meet page can draw: the
    /// stage its tank opens on, whose sprite ships, fitted into the box.
    @Test("every creature has a first stage the meet page can draw, fitted into its box")
    @MainActor
    func everyCreaturesFirstStage() throws {
        let box = MeetLayout.Metrics.creatureBox
        for species in BundledSpeciesRepository().allSpecies() {
            let creature = try #require(OnboardingShowcase.meetCreature(for: species), "\(species.id)")
            #expect(creature.stage == species.growthStages.first, "\(species.id)")
            let sprite = try #require(
                CreatureSpriteAtlas.spriteImage(for: species, stage: creature.stage),
                "\(species.id) has no first-stage sprite"
            )
            let size = MeetLayout.creatureSize(forSprite: sprite.size)
            #expect(size.width <= box.width + 0.001 && size.height <= box.height + 0.001, "\(species.id)")
            #expect(
                abs(size.width - box.width) < 0.001 || abs(size.height - box.height) < 0.001,
                "\(species.id) fills neither side of the box"
            )
        }
    }

    /// Over the bar the companion grows through its whole ladder, so the page draws it in the box
    /// every stage fits: as wide as the widest stage and as tall as the tallest, each at its size
    /// on this page. Each stage fitted into that box comes out exactly that size, so the creature
    /// changes form and never size as it grows, and the page never moves under a finger dragging
    /// the bar.
    @Test("every creature's ladder fits one box, and each stage fitted into it keeps its size on the page")
    @MainActor
    func everyCreaturesLadder() throws {
        let box = MeetLayout.Metrics.creatureBox
        for species in BundledSpeciesRepository().allSpecies() {
            var sprites: [CGSize] = []
            for stage in species.growthStages {
                let sprite = try #require(
                    CreatureSpriteAtlas.spriteImage(for: species, stage: stage),
                    "\(species.id) has no sprite for \(stage.id)"
                )
                sprites.append(sprite.size)
            }
            let ladder = MeetLayout.creatureSize(forSprites: sprites)
            #expect(ladder.width <= box.width + 0.001 && ladder.height <= box.height + 0.001, "\(species.id)")
            for sprite in sprites {
                let alone = MeetLayout.creatureSize(forSprite: sprite)
                let fitted = min(ladder.width / sprite.width, ladder.height / sprite.height)
                #expect(abs(sprite.width * fitted - alone.width) < 0.001, "\(species.id)")
                #expect(abs(sprite.height * fitted - alone.height) < 0.001, "\(species.id)")
            }
        }
        #expect(MeetLayout.creatureSize(forSprites: []) == .zero)
    }

    // MARK: Sharing the room

    /// On a phone at the default text size the creature is drawn at its size, and it and the
    /// copy sit centred in the page, the page's spacing between them.
    @Test("with room to spare the creature is drawn at its size, and it and the copy are centred")
    func roomyPageDrawsTheCreatureAtItsSize() {
        let plan = Self.plan()
        #expect(plan.creature == Self.tall)
        #expect(plan.gap == Self.spacing)
        #expect(plan.barGap == .zero && plan.barHeight == .zero && plan.barWidth == .zero)
        #expect(plan.height == Self.phonePage)
        let block = plan.creature.height + plan.gap + plan.copyHeight
        let below = plan.height - plan.blockTop - block
        #expect(abs(plan.blockTop - below) < 0.001)
    }

    /// A larger text size, or a long name on a small phone, leaves the creature less room. It
    /// shrinks to what is left, at its own proportions, rather than pushing the copy under the
    /// shell's bars.
    @Test("a page the copy crowds shrinks the creature to the room it leaves, at its proportions")
    func crowdedPageShrinksTheCreature() {
        let room: CGFloat = 150
        let pageHeight = Self.copy + 3 * Self.spacing + room
        let plan = Self.plan(pageHeight: pageHeight)
        #expect(abs(plan.creature.height - room) < 0.001)
        #expect(abs(plan.creature.width / plan.creature.height - Self.tall.width / Self.tall.height) < 0.001)
        #expect(plan.gap == Self.spacing)
        // Exactly the page, not a rounding hair past it: a page reported taller would be sent
        // to the scrolling branch, which clips the creature's scene.
        #expect(plan.height == pageHeight)
        #expect(abs(plan.blockTop - Self.spacing) < 0.001)
    }

    /// A thin larva needs little height, so the page that shrinks a tall polyp draws it whole.
    @Test("a wide creature keeps its size on a page that shrinks a tall one")
    func wideCreatureNeedsLittleRoom() {
        let room: CGFloat = 150
        let pageHeight = Self.copy + 3 * Self.spacing + room
        #expect(Self.plan(pageHeight: pageHeight, creature: Self.wide).creature == Self.wide)
        #expect(abs(Self.plan(pageHeight: pageHeight, creature: Self.tall).creature.height - room) < 0.001)
    }

    /// Where too little room is left for a creature worth drawing, it gives the room up, and
    /// the gap under it goes with it.
    @Test("with too little room the creature gives its room up")
    func tooLittleRoomDropsTheCreature() {
        let least = MeetLayout.Metrics.minimumLongestEdge
        let kept = Self.plan(pageHeight: Self.copy + 3 * Self.spacing + least + 0.5)
        #expect(kept.creature.height >= least)

        let dropped = Self.plan(pageHeight: Self.copy + 3 * Self.spacing + least - 1)
        #expect(dropped.creature == .zero)
        #expect(dropped.gap == .zero)
    }

    /// At the largest text sizes the copy alone can outgrow the page. The creature goes, the
    /// copy keeps the page's spacing above and below it, and the page grows to hold it and
    /// scrolls.
    @Test("a page its copy outgrows drops the creature and grows to scroll, keeping its spacing")
    func tallCopyGrowsThePage() {
        let plan = Self.plan(copyHeight: 700)
        #expect(plan.creature == .zero)
        #expect(plan.height == 700 + 2 * Self.spacing)
        #expect(plan.blockTop == Self.spacing)
    }

    @Test("with no creature there is none to draw, however much room")
    func noCreatureDrawsNone() {
        let plan = Self.plan(creature: .zero)
        #expect(plan.creature == .zero)
        #expect(plan.gap == .zero)
        #expect(abs(plan.blockTop - (Self.phonePage - Self.copy) / 2) < 0.001)
    }

    // MARK: iPad and narrow pages

    /// A 13-inch iPad's screen grows a pitch page's picture about 2.07 times, and the meet
    /// page's creature with it, as well as the gap under it, so the creature keeps the
    /// distance from its headline it has on a phone, in proportion.
    @Test("an iPad's page grows the creature and the gap under it")
    func iPadGrowsTheCreatureAndItsGap() {
        let scale: CGFloat = 2.07
        let plan = Self.plan(pageHeight: 1190, copyHeight: 97, width: 1024, pictureScale: scale)
        #expect(abs(plan.creature.width - Self.tall.width * scale) < 0.001)
        #expect(abs(plan.creature.height - Self.tall.height * scale) < 0.001)
        #expect(abs(plan.gap - Self.spacing * scale) < 0.001)
    }

    /// Grown past its phone size on a page that cannot hold all of it, the creature shrinks
    /// with the gap under it, and together they fill the room exactly.
    @Test("a grown creature shrinks with its gap to the room the copy leaves")
    func grownCreatureShrinksWithItsGap() {
        let copy: CGFloat = 200
        let pageHeight: CGFloat = 614
        let plan = Self.plan(pageHeight: pageHeight, copyHeight: copy, width: 1000, pictureScale: 2)
        #expect(abs(plan.creature.height - Self.tall.height * 1.5) < 0.001)
        #expect(abs(plan.gap - Self.spacing * 1.5) < 0.001)
        #expect(abs(plan.creature.height + plan.gap + copy + 2 * Self.spacing - pageHeight) < 0.001)
    }

    /// A page narrower than the creature and its margins - a Split View column - narrows it,
    /// at its proportions, however tall the screen.
    @Test("a narrow page narrows the creature to its margins")
    func narrowPageNarrowsTheCreature() {
        let width: CGFloat = 300
        let plan = Self.plan(width: width, creature: Self.wide, pictureScale: 2)
        #expect(abs(plan.creature.width - (width - 2 * MeetLayout.Metrics.horizontalMargin)) < 0.001)
        #expect(abs(plan.creature.width / plan.creature.height - Self.wide.width / Self.wide.height) < 0.001)
    }

    // MARK: With the bar

    /// With room to spare the creature keeps its size and a fixed gap above the bar. The
    /// remaining room is shared equally above that group, between the bar and copy, and
    /// below the copy, so a taller page does not push the bar away from the creature.
    @Test("with the bar, the creature stays close to it and the remaining room is shared equally around the group and copy")
    func barKeepsTheCreatureCloseAndSharesTheRemainingRoom() {
        let plan = Self.plan(barHeight: Self.bar)
        #expect(plan.creature == Self.tall)
        #expect(plan.barHeight == Self.bar)
        #expect(plan.height == Self.phonePage)

        let barTop = plan.blockTop + plan.creature.height + plan.barGap
        let aboveCreature = plan.blockTop
        let belowCreature = barTop - plan.blockTop - plan.creature.height
        #expect(abs(belowCreature - MeetLayout.Metrics.barPageGap) < 0.001)
        #expect(abs(aboveCreature - plan.gap) < 0.001)

        let barBottom = barTop + plan.barHeight
        let aboveCopy = plan.gap
        let belowCopy = plan.height - barBottom - plan.gap - plan.copyHeight
        #expect(abs(aboveCopy - belowCopy) < 0.001)
    }

    /// The bar is as wide as Let's go under it: the page less its margins, on a phone, an iPad
    /// and a Split View column alike.
    @Test("the bar spans the page less its margins, as Let's go does")
    func barSpansThePage() {
        for width: CGFloat in [Self.phoneWidth, 1024, 300] {
            #expect(MeetLayout.barWidth(forPageWidth: width) == width - 2 * MeetLayout.Metrics.horizontalMargin)
        }
        #expect(Self.plan(barHeight: Self.bar).barWidth == Self.phoneWidth - 2 * MeetLayout.Metrics.horizontalMargin)
    }

    /// The creature gives way first: a crowded page shrinks it, at its proportions, down to the
    /// room the bar, the copy and four of the page's least gaps leave. The bar keeps its height.
    @Test("a crowded page shrinks the creature over the bar, and the bar keeps its height")
    func crowdedPageShrinksTheCreatureNotTheBar() {
        let room: CGFloat = 150
        let pageHeight = Self.copy + Self.bar + 4 * MeetLayout.Metrics.barPageGap + room
        let plan = Self.plan(pageHeight: pageHeight, barHeight: Self.bar)
        #expect(abs(plan.creature.height - room) < 0.001)
        #expect(abs(plan.creature.width / plan.creature.height - Self.tall.width / Self.tall.height) < 0.001)
        #expect(plan.barHeight == Self.bar)
        #expect(abs(plan.barGap - MeetLayout.Metrics.barPageGap) < 0.001)
        #expect(abs(plan.gap - MeetLayout.Metrics.barPageGap) < 0.001)
        // Exactly the page, not a rounding hair past it, which would send the meet page to its
        // page without the bar.
        #expect(plan.height == pageHeight)
    }

    /// Alone, a creature with too little room gives it up. Over the bar it keeps its smallest size
    /// instead, and the page reports the room that takes, which is more than it has: that is what
    /// sends the meet page to its page without the bar, since a bar with no creature to grow would
    /// be a control for nothing.
    @Test("over the bar, a creature with too little room keeps its smallest size and the page overflows")
    func tooLittleRoomOverTheBarOverflows() {
        let least = MeetLayout.Metrics.minimumLongestEdge
        let pageHeight = Self.copy + Self.bar + 4 * MeetLayout.Metrics.barPageGap + least - 1
        let plan = Self.plan(pageHeight: pageHeight, barHeight: Self.bar)
        #expect(abs(max(plan.creature.width, plan.creature.height) - least) < 0.001)
        #expect(plan.barHeight == Self.bar)
        #expect(plan.height > pageHeight + MeetLayout.overflowTolerance)

        // Alone on the same page it keeps a creature worth drawing: the bar is what it could not
        // share the page with.
        let alone = Self.plan(pageHeight: pageHeight)
        #expect(alone.creature.height > least)
        #expect(alone.height == pageHeight)
    }

    /// On an iPad the creature over the bar grows with the picture, as it does alone.
    @Test("an iPad grows the creature over the bar")
    func iPadGrowsTheCreatureOverTheBar() {
        let scale: CGFloat = 2.07
        let plan = Self.plan(pageHeight: 1190, copyHeight: 97, width: 1024, pictureScale: scale, barHeight: Self.bar)
        #expect(abs(plan.creature.height - Self.tall.height * scale) < 0.001)
        #expect(plan.barHeight == Self.bar)
    }

    // MARK: The scene's room

    /// The page's canvas is the creature itself, so the room around it has to hold what a
    /// pitch page's taller canvas held: a flip turns the creature a full circle about its
    /// centre and hops as it turns. A `SpriteView` clips at its bounds, so a flip that met
    /// the edge would be cut off mid-turn.
    @Test(
        "the scene holds a whole flip, hop included, for a wide creature and a tall one, on a phone and on an iPad",
        arguments: [CGFloat(1), 2.07]
    )
    func sceneHoldsAFlip(scale: CGFloat) {
        for creature in [Self.wide, Self.tall] {
            let size = CGSize(width: creature.width * scale, height: creature.height * scale)
            let room = MeetLayout.motionRoom(forCreature: size)
            let scene = CGRect(
                x: -room.leading,
                y: -room.top,
                width: size.width + room.leading + room.trailing,
                height: size.height + room.top + room.bottom
            )
            let reach = (size.width * size.width + size.height * size.height).squareRoot() / 2
            // Origin top-left, y down: the hop lifts the circle towards the top.
            let sweep = CGRect(
                x: size.width / 2 - reach,
                y: size.height / 2 - reach - MeetLayout.Metrics.flipHop,
                width: 2 * reach,
                height: 2 * reach + MeetLayout.Metrics.flipHop
            )
            #expect(scene.insetBy(dx: -0.001, dy: -0.001).contains(sweep), "\(size)")
        }
    }

    /// Never less room than a pitch page's, whose top holds a rising plume and whose sides a
    /// dart; and as much below the creature as above it, where a plume can leave downwards.
    @Test("the scene's room is never less than a pitch page's, and as much below the creature as above")
    func sceneRoomIsAtLeastAPitchPages() {
        let pitch = OnboardingPitchArt.Metrics.motionRoom
        for creature in [Self.wide, Self.tall, CGSize(width: 40, height: 40)] {
            let room = MeetLayout.motionRoom(forCreature: creature)
            #expect(room.top >= pitch.top && room.bottom >= pitch.top)
            #expect(room.leading >= pitch.leading && room.trailing >= pitch.trailing)
        }
    }
}
