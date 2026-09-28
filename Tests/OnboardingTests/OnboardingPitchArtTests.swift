import AppDependencies
import Foundation
import GlanceShowcase
import Models
import Progression
import SharedUI
import Testing
import WidgetKit
import Widgets

@testable import Onboarding

/// The picture on onboarding's placement page, and the choices behind it that no snapshot
/// baseline would notice being undone.
///
/// A baseline records whatever creature the page draws. What it cannot say is that the tile
/// was meant to show the reader's own companion a stage short of grown, whatever its ladder.
/// Those are the assertions here. Page one's drawn iPhone has its own suite
/// (`OnboardingConceptCarouselTests`).
@MainActor
struct OnboardingPitchArtTests {

    // MARK: Placement page

    /// The placement page asks where the reader's companion should live, over that companion on
    /// the home-screen widget and the wrist, so the tank it draws is the reader's own: the
    /// species they chose, a stage short of grown whatever its ladder. Grown is a full bar, and
    /// a full bar is a finished tank, whose tile reads "Tank complete!" - an ending, on a page
    /// about where the companion will go on living.
    @Test("the placement page draws every companion a stage short of grown, in a first tank still in progress, on day 4")
    func placementTankIsAStageShortOfGrown() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let catalog = BundledSpeciesRepository().allSpecies()
        #expect(!catalog.isEmpty)
        for species in catalog {
            let snapshot = OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now)
            let tank = try #require(snapshot.tank, "\(species.id) draws no tank")
            #expect(tank.companionSpecies == species)
            #expect(tank.tankOrdinal == OnboardingShowcase.PlacementTank.tankOrdinal)
            #expect(!tank.isCompleted, "\(species.id)'s tank is complete, which turns the tile into a completion card")
            #expect(
                snapshot.stageIndex == species.stageCount - 2,
                "\(species.id) is drawn at stage \(snapshot.stageIndex) of \(species.stageCount)"
            )
            #expect(snapshot.dayNumber == OnboardingShowcase.PlacementTank.startedDaysAgo + 1)
            #expect(snapshot.dayNumber == 4)
        }
    }

    /// Somebody choosing where their companion lives sees the ring they will get there: the
    /// tile draws today's walk under the tank's bar, partway round, as the App Store frame does.
    /// It is the day the page is drawn on, so the tile draws it as that day's walk rather than
    /// the no-steps walk of a later one.
    @Test("the placement tank carries the App Store frame's open ring, for the day the page is drawn")
    func placementTankCarriesTodaysWalk() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let catalog = BundledSpeciesRepository().allSpecies()
        #expect(!catalog.isEmpty)
        for species in catalog {
            let snapshot = OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now)
            let walk = try #require(snapshot.dailyWalk, "\(species.id) draws no walk")
            #expect(walk == TankWidgetShowcase.illustrativeWalk(on: DayKey(now)))
            #expect(!walk.isMet, "\(species.id)'s ring is closed")
        }
    }

    /// The tile and the glance carry the name the tour kept, so the page's picture says who it
    /// is asking about. Unnamed, the tank carries none, which is what makes the tile draw the
    /// species' localized name, as it does for any unnamed creature.
    @Test("the placement tank carries the kept name, and none without one")
    func placementTankCarriesTheName() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let species = try #require(OnboardingShowcase.pageOneSpecies)
        let named = try #require(OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now).tank)
        #expect(named.companionName == "Pip")
        let unnamed = try #require(OnboardingShowcase.placementSnapshot(species: species, name: nil, journeyID: nil, now: now).tank)
        #expect(unnamed.companionName.isEmpty)
    }

    /// The tank swims in the water the companion's carousel tank was drawn in, which is the
    /// water the tour has been in since. A journey the catalog does not know falls back to the
    /// theme's default, as every render path does, and so does no journey at all.
    @Test("the placement tank swims in the companion's own water, or its theme's default")
    func placementTankSwimsInTheCompanionsWater() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repository = BundledJourneyRepository()
        let seaPig = try #require(BundledSpeciesRepository().species(id: "sea-pig"))
        let fallback = repository.defaultJourney(for: seaPig.theme)

        let own = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: "marine-snow", now: now).tank)
        #expect(own.journeyID == "marine-snow")
        let unknown = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: "not-a-journey", now: now).tank)
        #expect(unknown.journeyID == fallback.id)
        let none = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: nil, now: now).tank)
        #expect(none.journeyID == fallback.id)
    }

    /// The tour always keeps a companion before the placement page, so this is a fallback: the
    /// betta page one's phone shows, rather than an empty tile.
    @Test("with no companion kept, the placement tank is page one's betta")
    func placementTankFallsBackToTheBetta() throws {
        let snapshot = OnboardingShowcase.placementSnapshot(
            species: nil,
            name: nil,
            journeyID: nil,
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let tank = try #require(snapshot.tank)
        #expect(tank.companionSpecies.id == OnboardingShowcase.pageOneSpeciesID)
        #expect(OnboardingShowcase.pageOneSpeciesID == "betta")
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

    // MARK: Canvas

    @Test("the widget tile keeps the button's margins, stops at its nominal canvas, and keeps its proportions")
    func canvasSizing() {
        let metrics = OnboardingPitchArt.Metrics.self
        let art = OnboardingPitchArt.widget
        let nominal = metrics.widgetCanvas
        let aspect = nominal.width / nominal.height
        let phoneWidth: CGFloat = 375

        // A phone narrower than the canvas plus its margins.
        let phone = art.canvasSize(forAvailableWidth: phoneWidth)
        #expect(phone.width == phoneWidth - 2 * metrics.horizontalMargin)
        #expect(abs(phone.width / phone.height - aspect) < 0.000_1)

        // Far wider than the canvas, on a phone-sized page: stops at it.
        #expect(art.canvasSize(forAvailableWidth: 1024) == nominal)
        // No width to go by, or an unbounded one: the canvas.
        #expect(art.canvasSize(forAvailableWidth: nil) == nominal)
        #expect(art.canvasSize(forAvailableWidth: .infinity) == nominal)
        // Narrower than the margins: nothing, rather than a negative size.
        #expect(art.canvasSize(forAvailableWidth: 10) == CGSize.zero)

        // As narrow as a phone however tall the page, a Split View column on an iPad: the
        // margins hold it to the phone's canvas.
        let column = art.canvasSize(forAvailableWidth: phoneWidth, pictureScale: metrics.maximumPictureScale)
        #expect(column.width == phone.width)
        #expect(abs(column.height - phone.height) < 0.000_1)
    }

    // MARK: iPad

    /// Every phone's page is at most the tallest phone's, so every phone's picture keeps
    /// the size it was drawn at, and a page taller than that grows it twice as fast as
    /// the page, since the copy and the button under it do not grow at all.
    @Test("a picture grows with a page taller than any phone's, and on no phone")
    func pictureScaleFollowsThePageHeight() {
        let metrics = OnboardingPitchArt.Metrics.self
        let unchanged = CGFloat(1)

        // The 6.9-inch phone's first launch, the tallest page a phone gets, then a
        // 6.3-inch phone's and an SE's.
        #expect(metrics.pictureScale(forPageHeight: metrics.largestPhonePageHeight) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 778) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 647) == unchanged)

        // A 13-inch iPad in portrait: 1376 pt, less its 24 pt status bar and 20 pt home
        // indicator. Its page is about 1.55 times the tallest phone's, so the picture is
        // about 2.1 times its phone size.
        let iPad = metrics.pictureScale(forPageHeight: 1332)
        #expect(abs(iPad - (1 + 2 * (1332 / metrics.largestPhonePageHeight - 1))) < 0.000_1)
        #expect(iPad > 2.0)

        // A window taller than any iPad's stops at the cap the pictures are checked at.
        #expect(metrics.pictureScale(forPageHeight: 4000) == metrics.maximumPictureScale)

        // No height to go by.
        #expect(metrics.pictureScale(forPageHeight: .infinity) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 0) == unchanged)
    }

    /// The placement page swaps its medium tile for the extra-large family's on a 13-inch
    /// iPad's page, at that family's own canvas: a medium tile grown to fill the space would
    /// be a widget the app never renders.
    @Test("an iPad's page gives the placement page the extra-large tile")
    func canvasOnAnIPad() {
        let metrics = OnboardingPitchArt.Metrics.self
        let scale = metrics.pictureScale(forPageHeight: 1332)
        #expect(scale > 2.0)

        let tile = OnboardingPitchArt.widget.canvasSize(forAvailableWidth: 1032, pictureScale: scale)
        #expect(tile == metrics.extraLargeWidgetCanvas)
        #expect(OnboardingPitchArt.widgetFamily(forCanvasWidth: tile.width) == .systemExtraLarge)
    }

    /// The extra-large tile needs a page taller than any phone's and wide enough to hold
    /// it with its margins. A phone never gets it, nor does a page that is wide but no
    /// taller than a phone's, nor an iPad mini's, too narrow for it.
    @Test("the placement page keeps its medium tile unless the page is taller than a phone's and wide enough for the extra-large one")
    func extraLargeTileNeedsAnIPadPage() {
        let metrics = OnboardingPitchArt.Metrics.self
        let widget = OnboardingPitchArt.widget
        let medium = metrics.widgetCanvas
        let extraLarge = metrics.extraLargeWidgetCanvas

        // The widest phone.
        #expect(widget.canvasSize(forAvailableWidth: 440) == medium)
        // An 11-inch iPad in landscape: wide, on a page no taller than a phone's.
        #expect(widget.canvasSize(forAvailableWidth: 1210, pictureScale: metrics.pictureScale(forPageHeight: 790)) == medium)
        // An iPad mini in portrait: taller than a phone's page, narrower than the tile.
        let mini = widget.canvasSize(forAvailableWidth: 744, pictureScale: metrics.pictureScale(forPageHeight: 1089))
        #expect(mini == medium)
        #expect(OnboardingPitchArt.widgetFamily(forCanvasWidth: mini.width) == .systemMedium)
        // Exactly wide enough, on a page a little taller than a phone's.
        let justWideEnough = extraLarge.width + 2 * metrics.horizontalMargin
        #expect(widget.canvasSize(forAvailableWidth: justWideEnough, pictureScale: 1.01) == extraLarge)
        #expect(widget.canvasSize(forAvailableWidth: justWideEnough - 1, pictureScale: 1.01) == medium)
    }
}
