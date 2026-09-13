import AppTesting
import Foundation
import GlanceShowcase
import Models
import SharedUI
import SpriteKit
import SwiftUI
import Testing

@testable import CreatureSimulation
@testable import Onboarding

/// The pictures on onboarding's three pitch pages, and the choices behind them that no
/// snapshot baseline would notice being undone.
///
/// A baseline records whatever creature a page draws. What it cannot say is that the
/// widget was meant to show a paywalled creature, that a renamed species id has quietly
/// dropped a creature from the lineup, or that the growth page's two stages have stopped
/// being drawn at one width. Those are the assertions here.
@MainActor
struct OnboardingPitchArtTests {

    // MARK: Growth page

    @Test("the growth page draws one creature at its first stage and its last")
    func growthPageSpansTheLadder() throws {
        let creatures = OnboardingShowcase.growthCreatures
        #expect(creatures.count == 2, "a single-stage creature, or a missing species, draws no growth")
        let species = try #require(OnboardingShowcase.growthSpecies)
        #expect(creatures.allSatisfy { $0.species.id == species.id })
        #expect(creatures.first?.stage == species.growthStages.first)
        #expect(creatures.last?.stage == species.growthStages.last)
    }

    /// The tank draws every growth stage at one longest edge; a picture that grew the
    /// creature would promise a size change the tank never makes. Both betta sprites are
    /// wider than tall, so equal frame widths are what gives them equal widths.
    @Test("the growth page's two stages float in frames of the same width")
    func growthStagesShareAWidth() {
        let hatchling = OnboardingShowcase.hatchlingFrame
        let adult = OnboardingShowcase.adultFrame
        #expect(abs(hatchling.width - adult.width) < 0.000_1)
        #expect(!hatchling.intersects(adult), "the arrow sits in the gap between them")
    }

    // MARK: Widget page

    @Test("the widget page shows a paywalled creature, the one it names")
    func widgetShowsAPaywalledCreature() throws {
        let species = try #require(OnboardingShowcase.widgetSpecies)
        #expect(species.id == OnboardingShowcase.widgetSpeciesID)
        #expect(species.theme.isPremium)
    }

    @Test("the widget page's tile is a tank still in progress, drawn under the species' own name")
    func widgetTankIsInProgress() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = OnboardingShowcase.widgetSnapshot(now: now)
        let tank = try #require(snapshot.tank)

        #expect(tank.companionSpecies.id == OnboardingShowcase.widgetSpeciesID)
        #expect(tank.tankOrdinal == OnboardingShowcase.WidgetTank.tankOrdinal)
        #expect(!tank.isCompleted, "a completed tank turns the tile into a completion card")
        #expect(snapshot.dayNumber == OnboardingShowcase.WidgetTank.startedDaysAgo + 1)
        // Unnamed is what makes the tile draw the localized species name; any name
        // set here would read as English in every language.
        #expect(tank.companionName.isEmpty)
    }

    @Test("only the widget page puts a watch under its copy")
    func onlyTheWidgetPageShowsAWatch() {
        #expect(OnboardingPitchArt.widget.showsWatch)
        #expect(!OnboardingPitchArt.growth.showsWatch)
        #expect(!OnboardingPitchArt.roster.showsWatch)
    }

    /// The watch shrinks to the room the page has, so both ends of its range are held
    /// to the glance inside it rather than to a number of points: at its tallest the
    /// glance is exactly the size it was authored at, never resampled up, and at its
    /// shortest it is still a third of that size.
    @Test("the watch's glance is never magnified, and never below a third of its size")
    func watchSizeRange() {
        let metrics = OnboardingPitchArt.Metrics.self
        func glanceScale(atHeight height: CGFloat) -> CGFloat {
            WatchGlanceMockup.glanceScale(forWidth: height * WatchGlanceMockup.aspectRatio)
        }

        #expect(abs(glanceScale(atHeight: metrics.watchMaximumHeight) - 1) < 0.000_1)
        #expect(abs(glanceScale(atHeight: metrics.watchMinimumHeight) - metrics.watchMinimumGlanceScale) < 0.000_1)
        #expect(metrics.watchMinimumHeight < metrics.watchMaximumHeight)
        // Taller than the maximum would magnify: the ceiling is the real one.
        #expect(glanceScale(atHeight: metrics.watchMaximumHeight + 10) > 1.0)
    }

    /// The page with the watch has to fit the shortest pages onboarding shows it on, or
    /// `ViewThatFits` quietly falls back to the page without one. It did on both pages
    /// below, which the page with the watch asked about 700 pt of, and that left a band
    /// of empty water under the copy where the watch belonged.
    ///
    /// Measured the way `ViewThatFits` measures it, at the page's width with no height
    /// to go by, and in every language, because the copy is the one part of the page
    /// whose height the language decides.
    @Test(
        "the widget page's watch fits the shortest pages onboarding shows it on, in every language",
        arguments: SnapshotLanguage.allCases
    )
    func watchPageFitsTheShortestPages(language: SnapshotLanguage) throws {
        let needed = try #require(Self.watchPageHeight(width: ShortPage.width, language: language))
        for page in ShortPage.allCases {
            #expect(
                needed <= page.height,
                "In \(language.label) the page with the watch needs \(needed) pt, and \(page) leaves \(page.height) pt"
            )
        }
    }

    /// The shortest pages the widget page is laid out on, both on a 375 pt-wide phone.
    ///
    /// **The Settings replay on an SE-sized phone is left out on purpose.** Its sheet
    /// leaves an estimated 570 pt, less than the page with even the smallest watch needs,
    /// so that one page keeps the plain layout, and has too little water left over for
    /// the missing watch to show as a gap.
    private enum ShortPage: CaseIterable, CustomStringConvertible {
        /// Settings → Replay onboarding tour on a 5.4-inch phone (375 × 812): the sheet's
        /// toolbar puts the top of the page at about 121 pt, and it ends above the home
        /// indicator at 778 pt. Measured off a device capture.
        case settingsReplayOnMini
        /// The first launch on an SE-sized phone (375 × 667): the whole screen under its
        /// 20 pt status bar, with no home indicator.
        case firstLaunchOnSE

        static let width: CGFloat = 375

        var height: CGFloat {
            switch self {
            case .settingsReplayOnMini: 657
            case .firstLaunchOnSE: 647
            }
        }

        var description: String {
            switch self {
            case .settingsReplayOnMini: "the Settings replay on a 5.4-inch phone"
            case .firstLaunchOnSE: "the first launch on an SE-sized phone"
            }
        }
    }

    /// The height the widget page with its watch asks for at `width`: what
    /// `ViewThatFits(in: .vertical)` compares against the height the page is given.
    private static func watchPageHeight(width: CGFloat, language: SnapshotLanguage) -> CGFloat? {
        let recorder = IdealHeightRecorder()
        let renderer = ImageRenderer(
            content: IdealHeightProbe(recorder: recorder) {
                WatchPageHost()
            }
            .frame(width: width)
            .snapshotLanguage(language)
        )
        // Rendering is what runs the layout the probe records.
        _ = renderer.uiImage
        return recorder.height
    }

    // MARK: Roster page

    /// A lineup id that stops resolving is skipped rather than drawn as a placeholder,
    /// so without this a renamed species would leave a hole in the school with nothing
    /// failing.
    @Test("every creature the roster page lists is drawn")
    func lineupResolvesEveryCreature() {
        #expect(OnboardingShowcase.lineupCreatures.map(\.species.id) == OnboardingShowcase.lineup.map { $0.speciesID })
    }

    @Test("the roster page's lineup is paywalled creatures, each once, each an adult")
    func lineupIsPaywalledAdults() {
        let creatures = OnboardingShowcase.lineupCreatures
        #expect(!creatures.isEmpty)
        #expect(Set(creatures.map(\.species.id)).count == creatures.count, "a creature appears twice")
        for creature in creatures {
            #expect(creature.species.theme.isPremium, "\(creature.species.id) is free, and the page is for what the paywall opens")
            #expect(creature.stage == creature.species.growthStages.last, "\(creature.species.id) is not drawn grown")
        }
    }

    /// The eel carries the tank's electric crackle, whose field reaches well past its
    /// body on every side. No snapshot draws a spark, so nothing else would notice the
    /// eel being moved or grown until its field landed on the rest of the school, ran
    /// past the room the scene draws into and was cut off square at its edge, or ran
    /// down over the headline under the picture.
    ///
    /// Checked at the nominal canvas, the largest: every frame scales with the canvas
    /// and so does the field, while the room around it and the gap above the copy do not.
    /// And checked where the page lays the picture out, which is the lowest it is ever
    /// drawn: `creatureLift` only moves it up, away from the copy.
    ///
    /// The copy gets the strictest check, because a spark over the headline costs
    /// legibility rather than tidiness: the field has to end short of it by as far as
    /// the eel's idle bob carries the field down, plus the furthest a spark drifts.
    @Test("the roster page's eel sheds its sparks clear of the school, above the copy, and inside the scene")
    func eelSparksStayClear() throws {
        let canvas = OnboardingPitchArt.Metrics.rosterCanvas
        let room = OnboardingPitchArt.Metrics.motionRoom
        let content = CGRect(origin: .zero, size: canvas)
        let scene = CGRect(
            x: -room.leading,
            y: -room.top,
            width: canvas.width + room.leading + room.trailing,
            height: canvas.height + room.top + room.bottom
        )
        let copyTop = canvas.height + OnboardingPitchArt.Metrics.pageSpacing

        var rests: [(species: Species, rect: CGRect)] = []
        for creature in OnboardingShowcase.lineupCreatures {
            let sprite = try #require(CreatureSpriteAtlas.spriteImage(for: creature.species, stage: creature.stage))
            let rect = CreatureShowcaseLayout.restingRect(for: sprite.size, frame: creature.frame, in: content)
            rests.append((creature.species, rect))
        }

        let sparking = rests.filter { TankScene.emitsElectricAura(species: $0.species) }
        #expect(sparking.count == 1, "the roster page is meant to show the eel's crackle")
        for eel in sparking {
            let field = TankScene.electricAuraField(around: eel.rect.size)
            let fieldRect = CGRect(
                x: eel.rect.midX - field.dx / 2,
                y: eel.rect.midY - field.dy / 2,
                width: field.dx,
                height: field.dy
            )
            #expect(scene.contains(fieldRect), "the eel's sparks run past the scene's edge and are cut off")
            for other in rests where other.species.id != eel.species.id {
                #expect(!fieldRect.intersects(other.rect), "the eel's sparks land on the \(other.species.id)")
            }
            let bob = SwimParams.interpolated(
                fraction: 0,
                archetype: MotionArchetype.archetype(for: eel.species),
                reduceMotion: false
            ).amplitudeY
            #expect(fieldRect.maxY + bob + Self.longestSparkDrift <= copyTop, "the eel's sparks run into the headline")
        }
    }

    /// The furthest a spark can travel from where it was born: its top speed for its
    /// longest life, in whichever crackle reaches further, the ordinary one or the calm
    /// one Reduce Motion swaps in. An emitter's range spreads its value half the range
    /// either side.
    private static var longestSparkDrift: CGFloat {
        [false, true].map { reduceMotion in
            let spark = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
            let speed = spark.particleSpeed + spark.particleSpeedRange / 2
            let life = spark.particleLifetime + spark.particleLifetimeRange / 2
            return speed * life
        }.max() ?? 0
    }

    // MARK: Centring

    /// A picture laid out on top of its copy, with water to spare above it: the lift
    /// takes the creatures up until the water above them matches the space between
    /// them and the copy.
    @Test("a creature picture is drawn higher, with its creatures centred between the top of the page and the copy")
    func creaturesCentreAboveTheCopy() {
        let canvas = CGRect(x: 38, y: 160, width: 364, height: 284)
        let creatures = CGRect(x: 0, y: 0, width: 364, height: 220)
        let lift = OnboardingPitchArt.creatureLift(canvasFrame: canvas, creatureBounds: creatures)

        let top = canvas.minY + creatures.minY + lift
        let bottom = top + creatures.height
        let copyTop = canvas.maxY + OnboardingPitchArt.Metrics.pageSpacing
        #expect(top < canvas.minY, "the picture should move up into the water above it")
        #expect(abs(top - (copyTop - bottom)) < 0.000_1)
    }

    /// Centred on the creatures rather than the canvas: the roster canvas keeps the
    /// eel's spark room under the animals, so the two answers differ, and centring the
    /// canvas would leave the creatures high.
    @Test("the lift centres the creatures, not the empty room in their canvas")
    func liftIgnoresEmptyCanvas() {
        let canvas = CGRect(x: 38, y: 160, width: 364, height: 284)
        let creatures = CGRect(x: 0, y: 0, width: 364, height: 220)
        let lift = OnboardingPitchArt.creatureLift(canvasFrame: canvas, creatureBounds: creatures)
        let canvasCentredTop = (canvas.maxY + OnboardingPitchArt.Metrics.pageSpacing - canvas.height) / 2
        #expect(canvas.minY + lift > canvasCentredTop)
    }

    /// A small phone, or long copy, leaves little water above the picture, and centring
    /// there would mean drawing it lower, into the copy.
    @Test("a page with too little water keeps its picture where it is laid out, and never draws it lower")
    func creaturesAreNeverLowered() {
        let canvas = CGRect(x: 24, y: 32, width: 327, height: 255)
        let creatures = CGRect(x: 0, y: 0, width: 327, height: 197)
        #expect(OnboardingPitchArt.creatureLift(canvasFrame: canvas, creatureBounds: creatures).isZero)
        #expect(OnboardingPitchArt.creatureLift(canvasFrame: canvas, creatureBounds: .null).isZero)
    }

    /// The bounds the lift centres are where the lineup's sprites actually rest: from
    /// the top row down to the eel, stopping short of the room its sparks take under it.
    @Test("the roster's creatures rest from the top of its canvas down to the eel, above its spark room")
    func rosterRestingBounds() throws {
        let canvas = OnboardingPitchArt.Metrics.rosterCanvas
        let bounds = CreatureShowcaseView.restingBounds(of: OnboardingShowcase.lineupCreatures, in: canvas)
        let eel = try #require(OnboardingShowcase.lineupCreatures.first { TankScene.emitsElectricAura(species: $0.species) })
        let eelSprite = try #require(CreatureSpriteAtlas.spriteImage(for: eel.species, stage: eel.stage))
        let eelRest = CreatureShowcaseLayout.restingRect(
            for: eelSprite.size,
            frame: eel.frame,
            in: CGRect(origin: .zero, size: canvas)
        )

        #expect(!bounds.isNull)
        #expect(abs(bounds.minY) < 0.5, "the top row starts at the top of the canvas")
        #expect(abs(bounds.maxY - eelRest.maxY) < 0.000_1, "the eel is the lowest creature")
        #expect(bounds.maxY < canvas.height, "the canvas keeps room under the eel for its sparks")
    }

    @Test("every creature on every page rests inside its picture's canvas")
    func framesStayInsideTheCanvas() {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let frames = OnboardingShowcase.lineup.map { $0.frame }
            + [OnboardingShowcase.hatchlingFrame, OnboardingShowcase.adultFrame]
        for frame in frames {
            #expect(unit.contains(frame), "\(frame) spills out of the canvas the page lays out")
        }
    }

    // MARK: Canvas

    @Test("a picture keeps the button's margins, stops at its nominal canvas, and keeps its proportions")
    func canvasSizing() {
        let metrics = OnboardingPitchArt.Metrics.self
        let phoneWidth: CGFloat = 375

        let pictures: [(art: OnboardingPitchArt, nominal: CGSize)] = [
            (.growth, metrics.widgetCanvas),
            (.widget, metrics.widgetCanvas),
            (.roster, metrics.rosterCanvas),
        ]
        for (art, nominal) in pictures {
            let aspect = nominal.width / nominal.height

            // A phone narrower than the canvas plus its margins.
            let phone = art.canvasSize(forAvailableWidth: phoneWidth)
            let expectedPhoneWidth = phoneWidth - 2 * metrics.horizontalMargin
            #expect(phone.width == expectedPhoneWidth, "\(art)")
            #expect(abs(phone.width / phone.height - aspect) < 0.000_1, "\(art)")

            // Far wider than the canvas: stops at it.
            #expect(art.canvasSize(forAvailableWidth: 1024) == nominal, "\(art)")
            // No width to go by, or an unbounded one: the canvas.
            #expect(art.canvasSize(forAvailableWidth: nil) == nominal, "\(art)")
            #expect(art.canvasSize(forAvailableWidth: .infinity) == nominal, "\(art)")
            // Narrower than the margins: nothing, rather than a negative size.
            #expect(art.canvasSize(forAvailableWidth: 10) == CGSize.zero, "\(art)")
        }
    }
}

// MARK: - Measuring the watch page

/// The widget page with its watch, built as the pager builds it. A view of its own
/// because the page's headline binds to a focus state, which only a view can own.
private struct WatchPageHost: View {

    @AccessibilityFocusState var focusedStep: OnboardingFeature.Step?

    var body: some View {
        OnboardingPitchScreen(
            art: .widget,
            reduceMotion: true,
            onCreatureGesture: { _, _ in },
            // The pager's keys for this page, so the copy measured is the copy shipped.
            titleKey: "Onboarding.Surface.Title",
            subtitleKey: "Onboarding.Surface.Subtitle",
            primaryKey: "Onboarding.Common.Next",
            primaryID: AccessibilityID.Onboarding.surfaceNext,
            step: .surface,
            focusedStep: $focusedStep,
            primaryAction: {}
        )
        .watchPage
    }
}

/// Offers its content the width it is given and no height, the question
/// `ViewThatFits(in: .vertical)` asks each of its choices, and keeps the answer.
private struct IdealHeightProbe: Layout {

    let recorder: IdealHeightRecorder

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        recorder.height = size.height
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Where the probe writes its answer. A reference, because a `Layout` is a value
/// SwiftUI copies and calls on its own, out of the test's reach.
private final class IdealHeightRecorder: @unchecked Sendable {
    var height: CGFloat?
}
