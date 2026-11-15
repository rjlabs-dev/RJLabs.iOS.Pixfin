import AppDependencies
import Foundation
import Models
import SharedUI
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif

@testable import CreatureCarousel

/// The carousel of every creature, drawn by the tour's companion page and the guided
/// paywall's first page: which creatures it shows, in what water, and how the row is
/// laid out and moved.
///
/// The snapshot suites only ever see the carousel at rest - the drift, the
/// hand-over to the reader and the colour-morph cycle are all driven by time or
/// touch - so the rules that decide them live here.
struct CreatureCarouselTests {

    private static let entries = CreatureCarouselRoster.entries
    private static let journeys = BundledJourneyRepository()

    // MARK: - Roster

    @Test("every line of the roster resolves to a creature and a journey")
    func rosterResolves() {
        #expect(Self.entries.count == CreatureCarouselRoster.roster.count)
    }

    @Test("the loop opens in the order the product asked for")
    func opensInProductOrder() {
        let opening = [
            "jellyfish", "betta", "poison-frog", "goldfish", "blacktip-reef-shark",
            "octopus", "clownfish", "river-dolphin", "sea-pig", "seahorse",
            "mantis-shrimp", "guppy", "river-stingray", "freshwater-crab",
            "japanese-pond-turtle", "giant-salamander", "giant-squid", "electric-eel",
            "blue-tang",
        ]
        #expect(Self.entries.prefix(opening.count).map(\.species.id) == opening)
    }

    @Test("every creature in the catalog appears, and only once")
    func coversTheCatalog() {
        let ids = Self.entries.map(\.species.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == Set(BundledSpeciesRepository().allSpecies().map(\.id)))
    }

    @Test("every creature swims in a journey of its own biome")
    func waterMatchesBiome() {
        for entry in Self.entries {
            let theme = Self.journeys.journey(id: entry.journeyID)?.theme
            #expect(theme == entry.species.theme, "\(entry.species.id) swims in \(entry.journeyID)")
        }
    }

    /// Choosing a tank here starts its journey, whatever the weather switch says, so
    /// River Storm stays out: it is offered only with weather off.
    @Test("every journey open to everyone appears, and none that excludes weather")
    func usesEveryJourneyOpenToEveryone() {
        let open = Self.journeys.allJourneys().filter { !$0.excludesWeather }
        #expect(Set(Self.entries.map(\.journeyID)) == Set(open.map(\.id)))
    }

    @Test("no two neighbours share a journey, across the loop's seam included")
    func neighboursDiffer() {
        for (index, entry) in Self.entries.enumerated() {
            let next = Self.entries[(index + 1) % Self.entries.count]
            #expect(
                entry.journeyID != next.journeyID,
                "\(entry.species.id) and \(next.species.id) both swim in \(entry.journeyID)"
            )
        }
    }

    @Test("a cell draws its journey's water at the carousel's progress, with the particles slowed")
    func cellsDrawTheirJourney() throws {
        for entry in Self.entries {
            let journey = try #require(Self.journeys.journey(id: entry.journeyID))
            let keyframe = journey.keyframe(atProgress: CreatureCarouselRoster.progress)
            #expect(entry.palette.count == keyframe.gradientColorIDs.count)
            #expect(entry.hueShiftDegrees == keyframe.hueShiftDegrees)
            #expect(entry.lightRays == keyframe.lightRays)
            #expect(entry.particle?.kind == keyframe.particleConfig?.kind)
            #expect(entry.particle?.motion == keyframe.particleConfig?.motion)
            #expect(entry.particle?.speed == keyframe.particleConfig.map { $0.speed * CreatureCarouselRoster.particleSpeedTrim })
        }
    }

    /// The crackle itself is SpriteKit and absent from every snapshot, so this is
    /// the guard that the carousel's eel still asks the tank's rule for one - and
    /// that nothing else in the loop does.
    @Test("the electric eel is the one creature in the loop that carries the tank's crackle")
    func theEelCrackles() {
        let crackling = Self.entries.filter { ElectricAura.emits(species: $0.species) }.map(\.species.id)
        #expect(crackling == ["electric-eel"])
    }

    // MARK: - Colour morphs

    @Test("the goldfish, the betta and the guppy cycle through their colour morphs; nothing else changes")
    func morphingCreatures() {
        let variants = BundledVariantRepository()
        for entry in Self.entries {
            let expected: [String?] = [nil] + variants.variants(forSpeciesID: entry.species.id).map { Optional($0.id) }
            #expect(entry.morphs == expected, "\(entry.species.id)")
        }
        let morphing = Set(Self.entries.filter { $0.morphs.count > 1 }.map(\.species.id))
        let free: Set<String> = ["goldfish", "betta", "guppy"]
        #expect(morphing == free)
    }

    @Test("a colouring holds for three seconds, and the cycle wraps back to the creature's own")
    func morphTiming() {
        for entry in Self.entries where entry.morphs.count > 1 {
            // Every creature opens in its own colouring, whatever its lead.
            #expect(entry.morph(elapsed: 0) == nil, "\(entry.species.id)")
            // Its first change lands one interval into its own cycle...
            let firstChange = CreatureCarouselRoster.morphInterval - entry.morphLead
            #expect(entry.morph(elapsed: firstChange - 0.01) == nil, "\(entry.species.id)")
            #expect(entry.morph(elapsed: firstChange) == entry.morphs[1], "\(entry.species.id)")
            // ...and a whole lap later it is back where it began.
            let lap = CreatureCarouselRoster.morphInterval * Double(entry.morphs.count)
            #expect(entry.morph(elapsed: firstChange - 0.01 + lap) == nil, "\(entry.species.id)")
        }
    }

    @Test("the morphing creatures change on different seconds")
    func morphsAreStaggered() {
        let leads = Self.entries.filter { $0.morphs.count > 1 }.map(\.morphLead)
        #expect(Set(leads).count == leads.count)
        #expect(leads.allSatisfy { $0 >= 0 && $0 < CreatureCarouselRoster.morphInterval })
    }

    @Test("a creature opens in its own colouring, with nothing to fade from")
    func opensWithoutAFade() {
        let opening = CreatureCarouselMorphFrame(wearing: nil, fade: nil)
        for entry in Self.entries {
            #expect(entry.morphFrame(elapsed: 0) == opening, "\(entry.species.id)")
            // A time before the carousel appeared reads as its opening, not as the
            // end of a lap.
            #expect(entry.morphFrame(elapsed: -1) == opening, "\(entry.species.id)")
        }
    }

    /// The fade is drawn from these values rather than by a transition, so this is
    /// what the cross-fade looks like.
    @Test("a change fades the new colouring in over the old, then draws the new one alone")
    func changeFadesOverTheOld() throws {
        let fade = CreatureCarouselRoster.morphFade
        for entry in Self.entries where entry.morphs.count > 1 {
            let id = entry.species.id
            let change = CreatureCarouselRoster.morphInterval - entry.morphLead

            // As it changes, the new colouring is in the cell but not yet seen.
            let start = entry.morphFrame(elapsed: change)
            #expect(start.wearing == entry.morphs[1], "\(id)")
            let starting = try #require(start.fade, "\(id)")
            #expect(starting.from == nil, "\(id)")
            #expect(starting.progress < 0.001, "\(id)")

            // Halfway, half of each: the ease is symmetric.
            let halfway = try #require(entry.morphFrame(elapsed: change + fade / 2).fade, "\(id)")
            #expect(abs(halfway.progress - 0.5) < 0.001, "\(id)")

            // Once the fade's time is up, the new colouring alone.
            let settled = CreatureCarouselMorphFrame(wearing: entry.morphs[1], fade: nil)
            #expect(entry.morphFrame(elapsed: change + fade) == settled, "\(id)")
        }
    }

    @Test("a lap ends by fading the last colouring back into the creature's own")
    func lapFadesHome() throws {
        for entry in Self.entries where entry.morphs.count > 1 {
            let id = entry.species.id
            let home = CreatureCarouselRoster.morphInterval * Double(entry.morphs.count) - entry.morphLead
            let frame = entry.morphFrame(elapsed: home + CreatureCarouselRoster.morphFade / 2)
            #expect(frame.wearing == nil, "\(id)")
            let fade = try #require(frame.fade, "\(id)")
            #expect(fade.from == entry.morphs.last ?? nil, "\(id)")
        }
    }

    #if canImport(UIKit)
    /// A cell draws the creature's adult-stage sprite, and one that has not
    /// shipped falls back to a grey symbol - on the one screen every new user sees.
    /// A morph falls back to the canonical art instead, which would make its
    /// "change" a cross-fade to the same picture, so its own art is probed by name.
    @Test("every creature has its adult sprite, and every colouring it cycles through does too")
    func everyCreatureHasItsAdultSprite() throws {
        for entry in Self.entries {
            let adult = try #require(entry.species.growthStages.last, "\(entry.species.id)")
            #expect(entry.species.uiImage(.stage(adult)) != nil, "\(entry.species.id)")
            for variant in entry.morphs.compactMap({ $0 }) {
                #expect(entry.species.resolvesEveryStage(variant: variant), "\(entry.species.id) \(variant)")
            }
        }
    }
    #endif

    // MARK: - Morph schedule

    /// A date this far from 2001, like any real one, only resolves to about a tenth
    /// of a microsecond - the imprecision the schedule's tolerance is there for.
    private static let scheduleOrigin = Date(timeIntervalSinceReferenceDate: 811_000_000.123)

    /// The schedule's first `count` redraws from `start`, in seconds after step zero.
    private func redraws(from start: TimeInterval, mode: TimelineScheduleMode, count: Int) -> [TimeInterval] {
        let startDate = Self.scheduleOrigin.addingTimeInterval(start)
        return CreatureCarouselMorphSchedule(origin: Self.scheduleOrigin)
            .entries(from: startDate, mode: mode, present: startDate)
            .prefix(count)
            .map { $0.timeIntervalSince(Self.scheduleOrigin) }
    }

    @Test("the schedule draws every frame of a fade, lands on its end, then waits for the next change")
    func scheduleCoversEachFade() {
        let fade = CreatureCarouselRoster.morphFade
        let interval = CreatureCarouselRoster.morphInterval
        let near = 0.000_01
        let times = redraws(from: 0.5, mode: .normal, count: 400)
        // Always strictly later: a repeated date would stall the timeline on it.
        #expect(zip(times, times.dropFirst()).allSatisfy { $0 < $1 })
        // The start, then straight to the first change: the opening colouring has
        // nothing to fade from.
        #expect(abs(times[0] - 0.5) < near)
        #expect(abs(times[1] - interval) < near)
        for change in [1.0, 2, 3, 4].map({ $0 * interval }) {
            let during = times.filter { $0 > change - near && $0 < change + fade + near }
            #expect(abs((during.first ?? -1) - change) < near, "\(change)")
            #expect(abs((during.last ?? -1) - (change + fade)) < near, "\(change)")
            #expect(
                zip(during, during.dropFirst()).allSatisfy { $1 - $0 < CreatureCarouselMorphSchedule.frameInterval + near },
                "\(change)"
            )
            let next = times.first { $0 > change + fade + near }
            #expect(abs((next ?? -1) - (change + interval)) < near, "\(change)")
        }
    }

    @Test("dimmed, the schedule draws no fade and redraws once each change has settled")
    func scheduleSkipsFadesWhenDimmed() {
        let times = redraws(from: 0.5, mode: .lowFrequency, count: 4)
        let settled = [0.5, 3.8, 6.8, 9.8]
        #expect(zip(times, settled).allSatisfy { abs($0 - $1) < 0.000_01 }, "\(times)")
    }

    /// SwiftUI walks a schedule from the timeline's start up to now, so a schedule
    /// that made it step through every frame of every fade since then froze a
    /// carousel left on screen long enough (Sentry PIXFIN-C).
    @Test("a schedule asked for long after its start skips straight to the present, then steps on as before")
    func scheduleSkipsToThePresent() {
        let schedule = CreatureCarouselMorphSchedule(origin: Self.scheduleOrigin)
        let start = Self.scheduleOrigin.addingTimeInterval(0.5)
        // A day later, halfway through a fade.
        let present = Self.scheduleOrigin.addingTimeInterval(86_400 + 0.3)
        let dates = Array(schedule.entries(from: start, mode: .normal, present: present).prefix(5))
        #expect(dates[0] == start)
        #expect(dates[1] == present)
        // From the present on, the same redraws a schedule started there gives.
        let fromPresent = Array(schedule.entries(from: present, mode: .normal, present: present).prefix(4))
        #expect(Array(dates.dropFirst()) == fromPresent)
        #expect(zip(dates, dates.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test("a redraw already later than the present is left alone")
    func scheduleKeepsRedrawsAfterThePresent() {
        let schedule = CreatureCarouselMorphSchedule(origin: Self.scheduleOrigin)
        let start = Self.scheduleOrigin.addingTimeInterval(0.5)
        let behind = Array(schedule.entries(from: start, mode: .normal, present: start).prefix(6))
        let ahead = Array(schedule.entries(from: start, mode: .normal, present: Self.scheduleOrigin).prefix(6))
        #expect(behind == ahead)
    }

    /// What a cell shows between two changes is whatever its last redraw drew, so a
    /// fade whose last frame still counted as mid-fade would leave the colouring it
    /// left in the cell for the whole hold.
    @Test("every fade's last frame draws the new colouring alone, and every change starts from the old")
    func fadesStartAndSettle() throws {
        let epoch = Self.scheduleOrigin
        for entry in Self.entries where entry.morphs.count > 1 {
            let id = entry.species.id
            let schedule = CreatureCarouselMorphSchedule(origin: epoch.addingTimeInterval(-entry.morphLead))
            let dates = Array(schedule.entries(from: epoch, mode: .normal, present: epoch).prefix(400))
            // Each gap longer than a frame is a hold: the redraw before it ends a
            // fade, or is the carousel's first, and the one after it is a change.
            let holds = zip(dates, dates.dropFirst()).filter {
                $1.timeIntervalSince($0) > CreatureCarouselMorphSchedule.frameInterval + 0.000_01
            }
            #expect(holds.count >= 4, "\(id)")
            for (last, change) in holds {
                #expect(entry.morphFrame(elapsed: last.timeIntervalSince(epoch)).fade == nil, "\(id)")
                let changing = entry.morphFrame(elapsed: change.timeIntervalSince(epoch))
                let fade = try #require(changing.fade, "\(id)")
                #expect(fade.progress < 0.001, "\(id)")
                #expect(fade.from != changing.wearing, "\(id)")
            }
        }
    }

    // MARK: - Geometry

    /// An 874 pt-tall, 402 pt-wide 3x phone.
    private static let phone = CreatureCarouselGeometry(
        width: 402,
        side: CreatureCarouselGeometry.side(forScreenHeight: 874, displayScale: 3)
    )

    @Test("a cell is square, a third of the screen's height")
    func cellIsAThirdOfTheHeight() {
        let third: CGFloat = 874 / 3
        // A third of a 3x phone is already a whole number of pixels, so the
        // rounding leaves it exactly a third.
        #expect(CreatureCarouselGeometry.side(forScreenHeight: 874, displayScale: 3) == third)
        #expect(Self.phone.pitch == third + CreatureCarouselGeometry.spacing)
        // A cell and a third across a phone: five cells in the pool.
        #expect(Self.phone.poolSize == 5)
    }

    /// Each edge of a view is rounded onto the pixel grid, so a cell's drawn width
    /// is the distance between its two rounded edges - and a side that is not a
    /// whole number of pixels comes out a pixel wider or narrower depending on where
    /// the row has put it. Every change of width re-simulated the cell's particle
    /// field, which on the 13-inch iPad (a third of 1376 pt is 917.33 px at 2x)
    /// regenerated every tank's water several times a second.
    @Test("a drifting cell rounds to the same width wherever the row puts it")
    func driftingCellKeepsItsWidth() {
        // The 13-inch and 11-inch iPads, the snapshot suite's iPad, an SE, and two
        // 3x phones.
        let screens: [(height: CGFloat, scale: CGFloat)] = [
            (1376, 2), (1210, 2), (1366, 2), (667, 2), (874, 3), (956, 3),
        ]
        for (height, scale) in screens {
            let side = CreatureCarouselGeometry.side(forScreenHeight: height, displayScale: scale)
            // Still a third of the screen, to within half a pixel.
            #expect(abs(side - height / 3) <= 0.5 / scale, "\(height) pt at \(scale)x")
            let geometry = CreatureCarouselGeometry(width: 1032, side: side)
            var widths: Set<CGFloat> = []
            var position = 0.0
            while position < 3 {
                for index in 0...4 {
                    let x = geometry.x(of: index, position: position)
                    let leading = (x * scale).rounded()
                    let trailing = ((x + side) * scale).rounded()
                    widths.insert(trailing - leading)
                }
                position += 0.0137
            }
            #expect(widths.count == 1, "\(height) pt at \(scale)x draws a cell \(widths.sorted()) px wide")
        }
    }

    @Test("the loop's first creature opens one gap in from the leading edge, with its last just past it")
    func opensOneGapIn() {
        let geometry = Self.phone
        let inset = CreatureCarouselGeometry.leadingInset
        #expect(inset == CreatureCarouselGeometry.spacing)
        #expect(geometry.x(of: 0, position: 0) == inset)
        #expect(geometry.x(of: 1, position: 0) == inset + geometry.pitch)
        #expect(geometry.x(of: 0, position: 0.5) == inset - geometry.pitch / 2)
        // The loop's last creature, the tank before the first, ends exactly at the
        // edge: the inset shows water, not a sliver of tank.
        let lastTrailingEdge = geometry.x(of: -1, position: 0) + geometry.side
        #expect(abs(lastTrailingEdge) < 0.000_1, "\(lastTrailingEdge)")
        #expect((0..<geometry.poolSize).map { geometry.index(slot: $0, position: 0) }.contains(0))
    }

    @Test("the pool holds every cell that shows, each exactly once, wherever the row stops")
    func poolCoversTheRow() {
        var problems: [String] = []
        // Phones from the SE to the Pro Max, and an iPad's page in both orientations,
        // each at the scale it draws at.
        let screens: [(width: CGFloat, height: CGFloat, scale: CGFloat)] = [
            (375, 667, 2), (402, 874, 3), (440, 956, 3), (834, 1100, 2), (1100, 834, 2),
        ]
        for (width, height, scale) in screens {
            let geometry = CreatureCarouselGeometry(
                width: width,
                side: CreatureCarouselGeometry.side(forScreenHeight: height, displayScale: scale)
            )
            var position = -40.0
            while position < 40 {
                let pooled = (0..<geometry.poolSize).map { geometry.index(slot: $0, position: position) }
                if Set(pooled).count != pooled.count {
                    problems.append("two slots share a cell at \(position) on \(width)")
                }
                let near = Int(position.rounded(.down)) - 2
                for index in near...(near + 8) {
                    let x = geometry.x(of: index, position: position)
                    if x < width, x + geometry.side > 0, !pooled.contains(index) {
                        problems.append("cell \(index) shows at \(position) on \(width) with no slot")
                    }
                }
                position += 0.137
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(5))")
    }

    @Test("moving within a cell reassigns no slot; crossing into the next reassigns only the one that left")
    func slotsAreStable() {
        let geometry = Self.phone
        let slots = 0..<geometry.poolSize
        let early = slots.map { geometry.index(slot: $0, position: 3.1) }
        let late = slots.map { geometry.index(slot: $0, position: 3.9) }
        let next = slots.map { geometry.index(slot: $0, position: 4.1) }
        #expect(early == late)
        let changed = zip(late, next).filter { $0.0 != $0.1 }
        #expect(changed.count == 1)
        // The cell that left past the leading edge comes back a pool on, past the
        // trailing one - out of sight both times.
        #expect(changed.first.map { $0.1 - $0.0 } == geometry.poolSize)
    }

    /// The scroll view that takes the touch scrolls nothing visible, so a tap arrives as a
    /// point on the row and has to be turned back into the tank drawn there - the inverse of
    /// `x(of:position:)`, wherever the row has drifted or been scrolled to.
    @Test("a tap lands on the tank drawn under it, and on nothing in the water between or before them")
    func tapFindsTheTankUnderIt() {
        // 100 pt tanks, 8 pt apart, the first one gap in from the leading edge.
        let geometry = CreatureCarouselGeometry(width: 402, side: 100)
        let pitch: CGFloat = 108
        #expect(geometry.pitch == pitch)

        // At rest: the water before the first tank, the first tank near each of its
        // edges, the gap after it, the second tank.
        #expect(geometry.index(atX: 4, position: 0) == nil)
        #expect(geometry.index(atX: 10, position: 0) == 0)
        #expect(geometry.index(atX: 107, position: 0) == 0)
        #expect(geometry.index(atX: 112, position: 0) == nil)
        #expect(geometry.index(atX: 120, position: 0) == 1)

        // Drifted two and a half tanks along: tank 2 straddles the leading edge, and
        // tank 3 starts after the gap that follows it.
        #expect(geometry.index(atX: 0, position: 2.5) == 2)
        #expect(geometry.index(atX: 58, position: 2.5) == nil)
        #expect(geometry.index(atX: 70, position: 2.5) == 3)

        // Scrolled right past the start, into the indices below zero the loop wraps.
        #expect(geometry.index(atX: 10, position: -1.5) == -2)

        // Every tank the row draws is found at its own middle, wherever the row stops.
        var position = -12.0
        while position < 12 {
            for index in (Int(position.rounded(.down)) - 1)...(Int(position.rounded(.down)) + 4) {
                let middle = geometry.x(of: index, position: position) + geometry.side / 2
                #expect(geometry.index(atX: middle, position: position) == index, "\(index) at \(position)")
            }
            position += 0.37
        }
    }

    @Test("a tank with no size is never tapped")
    func tapOnAnEmptyRowFindsNothing() {
        let geometry = CreatureCarouselGeometry(width: 402, side: 0)
        #expect(geometry.index(atX: 4, position: 0) == nil)
    }

    @Test("a creature's place in the loop is 1-based, and a creature it does not carry has none")
    func positionInTheLoop() {
        #expect(CreatureCarouselRoster.position(of: "jellyfish") == 1)
        #expect(CreatureCarouselRoster.position(of: "giant-squid") == 17)
        #expect(CreatureCarouselRoster.position(of: "betta") == 2)
        #expect(CreatureCarouselRoster.position(of: "angelfish") == CreatureCarouselRoster.roster.count)
        #expect(CreatureCarouselRoster.position(of: "not-a-creature") == nil)
        #expect(CreatureCarouselRoster.position(of: "giant-squid", order: .onboarding) == 1)
        #expect(CreatureCarouselRoster.position(of: "jellyfish", order: .onboarding) == 17)
        #expect(CreatureCarouselRoster.position(of: "betta", order: .onboarding) == 2)
    }

    /// Handed back with a choice so the tank a purchase starts is the tank the reader tapped,
    /// so it has to name exactly the water that tank is drawn in - and nothing for a creature
    /// the loop does not carry, which leaves the presenter on the theme's default.
    @Test("a creature's water is the journey its tank is drawn in, and a creature it does not carry has none")
    func journeyOfACreature() {
        for entry in Self.entries {
            #expect(CreatureCarouselRoster.journeyID(of: entry.species.id) == entry.journeyID, "\(entry.species.id)")
        }
        #expect(CreatureCarouselRoster.journeyID(of: "poison-frog") == BundledJourneyRepository.JourneyID.floodedForest)
        #expect(CreatureCarouselRoster.journeyID(of: "not-a-creature") == nil)
    }

    /// How a choice stored by its id is read back - the tour's companion, which the tour's
    /// own page and the paywall the tour opens both start from - so only a creature the
    /// reader could have tapped here comes back.
    @Test("a creature the loop carries is found by its id, and one it does not carry is not")
    func speciesByID() {
        for entry in Self.entries {
            #expect(CreatureCarouselRoster.species(id: entry.species.id) == entry.species, "\(entry.species.id)")
        }
        #expect(CreatureCarouselRoster.species(id: "not-a-creature") == nil)
    }

    @Test("the index wraps as a true modulo, so scrolling right walks the roster backwards")
    func wrapIsAModulo() {
        #expect(CreatureCarouselRoster.wrap(-1, 32) == 31)
        #expect(CreatureCarouselRoster.wrap(32, 32) == 0)
        #expect(CreatureCarouselRoster.wrap(-33, 32) == 31)
        #expect(CreatureCarouselRoster.wrap(5, 0) == 0)
    }

    // MARK: - Placement

    @Test("the row is drawn centred in the water between the top of the page and the headline")
    func liftCentresTheRow() {
        // A 6.9-inch page: 90 pt of water above the row, the stack's 24 below it.
        let frame = CGRect(x: 0, y: 90, width: 440, height: 319)
        let spacing: CGFloat = 24
        let lift = CreatureCarouselRoster.lift(laidOutAt: frame, copySpacing: spacing)
        let zero: CGFloat = 0
        #expect(lift < zero)
        let waterAbove = frame.minY + lift
        let waterBelow = (frame.maxY + spacing) - (frame.maxY + lift)
        #expect(abs(waterAbove - waterBelow) < 0.001, "\(waterAbove) above, \(waterBelow) below")
    }

    /// The check sits in the tank's bottom-trailing corner, whose curve is a large
    /// share of the cell. At the plaque's inset the curve came close enough that the
    /// ring's white line ran into the check.
    @Test("the chosen tank's check sits concentric with its corner, with water between it and the ring")
    func checkClearsTheRing() {
        // An SE, a 6.3-inch phone and the 13-inch iPad, each at the scale it draws at.
        let screens: [(height: CGFloat, scale: CGFloat)] = [(667, 2), (874, 3), (1376, 2)]
        let minimumGap: CGFloat = 8
        for (height, scale) in screens {
            let side = CreatureCarouselGeometry.side(forScreenHeight: height, displayScale: scale)
            let corner = side * CreatureCarouselRoster.cornerRadiusFraction
            let badgeRadius = side * CreatureCarouselRoster.chosenBadgeFraction / 2
            let inset = side * CreatureCarouselRoster.chosenBadgeInsetFraction
            // The accent stroke, and the white line of half its width inside it.
            let ringWidth = max(CreatureCarouselRoster.chosenRingMinimumWidth, side * CreatureCarouselRoster.chosenRingFraction)
            let ringDepth = ringWidth * 1.5

            // Its centre is the centre of the corner's curve, so the gap to the ring
            // is the same along both edges as round the corner.
            #expect(abs(inset + badgeRadius - corner) < 0.000_1, "\(height) pt")
            let gap = corner - badgeRadius - ringDepth
            #expect(gap >= minimumGap, "\(height) pt: \(gap) pt between the check and the ring")
        }
    }

    @Test("the row is never drawn lower than its page lays it out")
    func liftNeverDrops() {
        let zero: CGFloat = 0
        // Already centred: an SE with no water to spare.
        #expect(CreatureCarouselRoster.lift(laidOutAt: CGRect(x: 0, y: 24, width: 375, height: 222), copySpacing: 24) == zero)
        // Higher than centred: dropping it would push it into the headline.
        #expect(CreatureCarouselRoster.lift(laidOutAt: CGRect(x: 0, y: 10, width: 375, height: 222), copySpacing: 24) == zero)
    }

    // MARK: - Motion

    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let pitch: CGFloat = 142
    /// How many cells the row drifts in ten seconds.
    private static let tenSeconds = CreatureCarouselMotion.driftRate * 10
    /// How long a drift holds the row still before it moves.
    private static let hold = CreatureCarouselMotion.startDelay
    /// Ten seconds of movement into a drift started at `start`, past its hold.
    private static let tenSecondsIn = start.addingTimeInterval(hold + 10)

    private func isClose(_ value: Double, _ expected: Double) -> Bool {
        abs(value - expected) < 0.000_001
    }

    @Test("Reduce Motion, another page or a backgrounded app keeps the row still, and a touch keeps it still for good")
    func whenItDrifts() {
        var motion = CreatureCarouselMotion()
        #expect(motion.shouldDrift(pageShowing: true, appActive: true, reduceMotion: false))
        #expect(!motion.shouldDrift(pageShowing: true, appActive: true, reduceMotion: true))
        #expect(!motion.shouldDrift(pageShowing: false, appActive: true, reduceMotion: false))
        #expect(!motion.shouldDrift(pageShowing: true, appActive: false, reduceMotion: false))
        motion.handOver(at: Self.start)
        #expect(!motion.shouldDrift(pageShowing: true, appActive: true, reduceMotion: false))
    }

    @Test("the row drifts at its rate, and a pause holds it where it stopped")
    func driftAndPause() {
        var motion = CreatureCarouselMotion()
        motion.startDrifting(at: Self.start)
        let drifted = motion.position(at: Self.tenSecondsIn, pitch: Self.pitch)
        #expect(isClose(drifted, Self.tenSeconds), "\(drifted)")

        motion.stopDrifting(at: Self.tenSecondsIn)
        #expect(!motion.isDrifting)
        let paused = motion.position(at: Self.start.addingTimeInterval(60), pitch: Self.pitch)
        #expect(isClose(paused, Self.tenSeconds), "\(paused)")

        let resume = Self.start.addingTimeInterval(60)
        motion.startDrifting(at: resume)
        let resumed = motion.position(at: resume.addingTimeInterval(Self.hold + 10), pitch: Self.pitch)
        #expect(isClose(resumed, 2 * Self.tenSeconds), "\(resumed)")
    }

    @Test("the row holds still for four seconds before it drifts, on a resume as on the first start")
    func holdBeforeDrifting() {
        var motion = CreatureCarouselMotion()
        motion.startDrifting(at: Self.start)
        #expect(motion.isDrifting, "the row's timeline has to run through the hold to see it end")
        for elapsed in [0, Self.hold / 2, Self.hold] {
            let held = motion.position(at: Self.start.addingTimeInterval(elapsed), pitch: Self.pitch)
            #expect(isClose(held, 0), "\(elapsed) s in: \(held)")
        }
        // Moving at the drift rate from the moment the hold ends.
        let moved = motion.position(at: Self.start.addingTimeInterval(Self.hold + 1), pitch: Self.pitch)
        #expect(isClose(moved, CreatureCarouselMotion.driftRate), "\(moved)")

        // Paused and resumed, it holds again, where it stopped.
        motion.stopDrifting(at: Self.tenSecondsIn)
        let resume = Self.tenSecondsIn.addingTimeInterval(5)
        motion.startDrifting(at: resume)
        let heldAgain = motion.position(at: resume.addingTimeInterval(Self.hold), pitch: Self.pitch)
        #expect(isClose(heldAgain, Self.tenSeconds), "\(heldAgain)")
    }

    @Test("a stop or a touch inside the hold leaves the row where it rested")
    func interruptedHold() {
        var stopped = CreatureCarouselMotion()
        stopped.startDrifting(at: Self.start)
        stopped.stopDrifting(at: Self.start.addingTimeInterval(Self.hold / 2))
        #expect(!stopped.isDrifting)
        let afterStop = stopped.position(at: Self.start.addingTimeInterval(30), pitch: Self.pitch)
        #expect(isClose(afterStop, 0), "\(afterStop)")

        var touched = CreatureCarouselMotion()
        touched.startDrifting(at: Self.start)
        touched.handOver(at: Self.start.addingTimeInterval(Self.hold / 2))
        #expect(!touched.isDrifting)
        let afterTouch = touched.position(at: Self.start.addingTimeInterval(30), pitch: Self.pitch)
        #expect(isClose(afterTouch, 0), "\(afterTouch)")
    }

    @Test("a row its page holds still stays still, and moves off a second after the page lets go rather than after its full hold")
    func pageLettingGoStartsAfterASecond() {
        let held = CreatureCarouselMotion.Conditions(drifts: false, pageHolds: true)
        let letGo = CreatureCarouselMotion.Conditions(drifts: true, pageHolds: false)
        var motion = CreatureCarouselMotion()
        // The view's first report hands over the same conditions twice.
        motion.conditionsChanged(from: held, to: held, at: Self.start)
        #expect(!motion.isDrifting)
        let stillHeld = motion.position(at: Self.start.addingTimeInterval(30), pitch: Self.pitch)
        #expect(isClose(stillHeld, 0), "\(stillHeld)")

        // The tour's companion page letting go as its last letter lands.
        let release = Self.start.addingTimeInterval(3.6)
        motion.conditionsChanged(from: held, to: letGo, at: release)
        #expect(motion.isDrifting)
        let releaseHold = CreatureCarouselMotion.releaseDelay
        let aSecond: TimeInterval = 1
        #expect(releaseHold == aSecond)
        #expect(releaseHold < Self.hold)
        let beat = motion.position(at: release.addingTimeInterval(releaseHold), pitch: Self.pitch)
        #expect(isClose(beat, 0), "\(beat)")
        let moved = motion.position(at: release.addingTimeInterval(releaseHold + 1), pitch: Self.pitch)
        #expect(isClose(moved, CreatureCarouselMotion.driftRate), "\(moved)")
    }

    @Test("a drift that starts for any other reason holds first: its page arriving, the app coming back, or a page that let go while the row could not move")
    func otherStartsHold() {
        let still = CreatureCarouselMotion.Conditions(drifts: false, pageHolds: false)
        let drifting = CreatureCarouselMotion.Conditions(drifts: true, pageHolds: false)

        // A page that never holds it: the view's first report hands over the same conditions twice.
        var arrival = CreatureCarouselMotion()
        arrival.conditionsChanged(from: drifting, to: drifting, at: Self.start)
        let arrivalHeld = arrival.position(at: Self.start.addingTimeInterval(Self.hold), pitch: Self.pitch)
        #expect(isClose(arrivalHeld, 0), "\(arrivalHeld)")
        let arrivalMoved = arrival.position(at: Self.start.addingTimeInterval(Self.hold + 1), pitch: Self.pitch)
        #expect(isClose(arrivalMoved, CreatureCarouselMotion.driftRate), "\(arrivalMoved)")

        // Back in front after a pause.
        var resumed = CreatureCarouselMotion()
        resumed.conditionsChanged(from: still, to: drifting, at: Self.start)
        let resumedHeld = resumed.position(at: Self.start.addingTimeInterval(Self.hold), pitch: Self.pitch)
        #expect(isClose(resumedHeld, 0), "\(resumedHeld)")

        // The page let go with the app away, so nothing started then; the start when it comes back
        // is a resume.
        var away = CreatureCarouselMotion()
        let heldAway = CreatureCarouselMotion.Conditions(drifts: false, pageHolds: true)
        away.conditionsChanged(from: heldAway, to: still, at: Self.start)
        #expect(!away.isDrifting)
        let back = Self.start.addingTimeInterval(10)
        away.conditionsChanged(from: still, to: drifting, at: back)
        let awayHeld = away.position(at: back.addingTimeInterval(Self.hold), pitch: Self.pitch)
        #expect(isClose(awayHeld, 0), "\(awayHeld)")
    }

    @Test("a touch stops the drift for good, and from then the row follows the scroll view")
    func handOverFollowsScrolling() {
        var motion = CreatureCarouselMotion()
        // The scroll view centring itself on its first layout is not the reader.
        motion.scrolled(from: 0, to: 999_799)
        motion.startDrifting(at: Self.start)
        let beforeTouch = motion.position(at: Self.tenSecondsIn, pitch: Self.pitch)
        #expect(isClose(beforeTouch, Self.tenSeconds), "\(beforeTouch)")

        motion.handOver(at: Self.tenSecondsIn)
        #expect(motion.isHandedOver)
        #expect(!motion.isDrifting)
        motion.startDrifting(at: Self.tenSecondsIn.addingTimeInterval(1))
        #expect(!motion.isDrifting)

        // Scrolling a cell's width moves the row a cell on...
        motion.scrolled(from: 999_799, to: 999_941)
        let forward = motion.position(at: Self.tenSecondsIn.addingTimeInterval(10), pitch: Self.pitch)
        #expect(isClose(forward, Self.tenSeconds + 1), "\(forward)")

        // ...and scrolling back past where the reader took over walks it backwards.
        motion.scrolled(from: 999_941, to: 999_515)
        let back = motion.position(at: Self.tenSecondsIn.addingTimeInterval(20), pitch: Self.pitch)
        #expect(isClose(back, Self.tenSeconds - 2), "\(back)")
    }

    @Test("a touch before the scroll view has reported anything measures from where the first scroll began")
    func handOverBeforeAnyReport() {
        var motion = CreatureCarouselMotion()
        motion.startDrifting(at: Self.start)
        motion.handOver(at: Self.tenSecondsIn)
        motion.scrolled(from: 500_000, to: 500_071)
        let position = motion.position(at: Self.tenSecondsIn.addingTimeInterval(1), pitch: Self.pitch)
        #expect(isClose(position, Self.tenSeconds + 0.5), "\(position)")
    }

    @Test("a touch on a row that is not drifting leaves it where it rests")
    func handOverWhileStill() {
        var motion = CreatureCarouselMotion()
        motion.handOver(at: Self.start)
        let position = motion.position(at: Self.start.addingTimeInterval(30), pitch: Self.pitch)
        #expect(isClose(position, 0), "\(position)")
    }
}
