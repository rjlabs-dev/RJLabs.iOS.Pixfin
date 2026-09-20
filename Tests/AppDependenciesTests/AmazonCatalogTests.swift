import Models
import SharedUI
import Testing

@testable import AppDependencies

/// Bundled-catalog guards for the Amazon River theme.
///
/// Same purpose as the Satoyama guards: the catalog is pure data, so its
/// failure mode is not a crash but shipping something subtly wrong that nothing
/// notices. These pin the parts that are frozen forever once released, are
/// load-bearing for rendering, or are easy to undo while editing a neighbour.
///
/// The cross-catalog invariants that span every theme (a default journey per
/// theme, globally-unique ids, catalog totals) live once in
/// `SatoyamaCatalogTests` rather than being copied per theme.
struct AmazonCatalogTests {

    private let species = BundledSpeciesRepository()
    private let journeys = BundledJourneyRepository()

    // MARK: - Roster

    /// Eight, and the ids are frozen. Every id doubles as the sprite-asset
    /// prefix, the localization-key segment and an analytics value, so a rename
    /// after release breaks archived tanks' art and splits funnel queries in two.
    @Test("Amazon ships exactly the eight expected species ids")
    func rosterIsTheEightFrozenIDs() {
        let ids = species.species(in: .amazon).map(\.id).sorted()
        #expect(ids == [
            "angelfish",
            "arapaima",
            "electric-eel",
            "piranha",
            "poison-frog",
            "river-dolphin",
            "river-stingray",
            "silver-arowana",
        ])
    }

    // MARK: - The angelfish correction

    /// *Pterophyllum scalare* is a South American cichlid, so its home is Amazon
    /// and always was — Tropical Reef was the error. The test that matters is
    /// that **only the theme moved**: the id, the ladder and therefore every
    /// shipped sprite, hero card, photo and localized string are untouched, which
    /// is what makes an already-archived angelfish keep rendering. A
    /// `GalleryRecord` persists the species id and re-reads the theme from this
    /// catalog, so a "tidy-up" that renamed the id to match the new theme would
    /// silently orphan those records' art.
    @Test("the angelfish moved themes without changing anything else about it")
    func angelfishMovedThemeOnly() throws {
        let angelfish = try #require(species.species(id: "angelfish"))
        #expect(angelfish.theme == .amazon)
        #expect(angelfish.scientificName == "Pterophyllum scalare")

        let stages = angelfish.growthStages.map(\.id)
        #expect(stages == ["hatchling", "fry", "juvenile", "sub-adult", "mature"])
    }

    /// The other half of the move: it is gone from the reef. The roster has since
    /// grown back past five with the mantis shrimp and the blacktip reef shark,
    /// so what this pins now is the absence rather than the count.
    @Test("Tropical Reef no longer lists the angelfish")
    func tropicalReefLostTheAngelfish() {
        let reef = species.species(in: .tropicalReef).map(\.id).sorted()
        #expect(reef == [
            "blacktip-reef-shark", "blue-tang", "clownfish",
            "mantis-shrimp", "octopus", "seahorse", "snowflake-moray",
        ])
        #expect(!reef.contains("angelfish"))
    }

    // MARK: - Stage ladders

    /// Stage counts drive the steps bar's growth-segment count (`stageCount - 1`), and
    /// each is a biological claim rather than a tuning knob. Pin them so a
    /// "let's make these consistent" edit has to argue with the biology first.
    @Test("each Amazon species keeps its biologically-grounded stage count")
    func stageCountsMatchBiology() {
        let expected: [String: Int] = [
            "river-stingray": 3,   // live-bearer - no egg, no larva
            "river-dolphin": 4,    // standard cetacean ladder
            "angelfish": 5,
            "piranha": 5,
            "electric-eel": 5,
            "silver-arowana": 5,
            "arapaima": 6,
            "poison-frog": 6,      // complete metamorphosis
        ]
        for (id, count) in expected {
            let match = species.species(id: id)
            #expect(match?.stageCount == count, "\(id) should have \(count) stages")
        }
    }

    /// The arowana's first stage is the species' most remarkable fact, the same
    /// way the bitterling's mussel embryo is: the father mouthbroods for about
    /// two months and the fry he releases still carry a yolk sac bigger than
    /// their heads. Collapsing it to a generic `hatchling` throws that away.
    ///
    /// It is also **not** the moray's `yolk-sac-larva`. The two ids look like
    /// duplicates and are not — different animals at different developmental
    /// points, sharing no sprite — so merging them to save one localization key
    /// would misname whichever one lost.
    @Test("the arowana starts as a yolk-sac fry, distinct from the moray's yolk-sac larva")
    func arowanaStartsWithItsYolkSac() throws {
        let arowana = try #require(species.species(id: "silver-arowana"))
        #expect(arowana.growthStages.first?.id == "yolk-sac-fry")

        let moray = try #require(species.species(id: "snowflake-moray"))
        #expect(moray.growthStages.first?.id == "yolk-sac-larva")
    }

    /// Stage 2 is real: arapaima young shoal directly above the father's head,
    /// feeding on a pheromone-bearing secretion from glands in his skull. It
    /// reads like padding to reach six and is not.
    @Test("the arapaima keeps its head-gland larval stage")
    func arapaimaKeepsTheHeadGlandStage() throws {
        let arapaima = try #require(species.species(id: "arapaima"))
        let stages = arapaima.growthStages.map(\.id)
        #expect(stages == [
            "hatchling", "head-gland-larva", "fingerling", "juvenile", "sub-adult", "adult",
        ])
    }

    /// Three tadpole segments is the honest encoding of an anuran — hind limbs
    /// emerge well before forelimbs, and the froglet still carries a tail stub —
    /// not a way to pad the ladder out to six.
    @Test("the poison frog's ladder is a real metamorphosis, tadpole split in three")
    func poisonFrogMetamorphoses() throws {
        let frog = try #require(species.species(id: "poison-frog"))
        let stages = frog.growthStages.map(\.id)
        #expect(stages == [
            "egg", "tadpole", "hind-limb-tadpole", "four-limb-tadpole", "froglet", "adult",
        ])
    }

    /// Two ladders end on `adult` where the generic fish series ends on
    /// `mature`, and the difference is meant: `mature` says "grown to breeding
    /// size and still the same animal", which undersells a last transition that
    /// changes the body plan. Normalising them to `mature` would flatten that.
    @Test("the arowana and the electric eel terminate on adult, not mature")
    func adultTerminatedLaddersStayAdult() {
        #expect(species.species(id: "silver-arowana")?.growthStages.last?.id == "adult")
        #expect(species.species(id: "electric-eel")?.growthStages.last?.id == "adult")
        #expect(species.species(id: "piranha")?.growthStages.last?.id == "mature")
    }

    // MARK: - Placeholders

    /// Amazon's art has not shipped, so `symbolPlaceholder` is the *live*
    /// rendering path for seven of the eight rather than a defensive fallback
    /// (the angelfish arrives with its sprites already in the bundle). The three
    /// picked out below are what stop the roster rendering as a row of identical
    /// fish glyphs.
    @Test("the non-fish and the eel carry silhouette-appropriate placeholders")
    func placeholdersBreakUpTheFishGrid() {
        #expect(species.species(id: "river-stingray")?.symbolPlaceholder == "diamond.fill")
        #expect(species.species(id: "electric-eel")?.symbolPlaceholder == "bolt.fill")
        #expect(species.species(id: "poison-frog")?.symbolPlaceholder == "lizard.fill")
    }

    /// Every stage id must resolve to a `GrowthStage.<Name>` localization key. A
    /// stage carrying an empty or malformed key renders as a raw key string in
    /// the day-counter line, which is the kind of thing that ships unnoticed.
    @Test("every Amazon growth stage declares a GrowthStage localization key")
    func everyStageHasANameKey() {
        for creature in species.species(in: .amazon) {
            for stage in creature.growthStages {
                #expect(
                    stage.nameKey.hasPrefix("GrowthStage."),
                    "\(creature.id)/\(stage.id) has nameKey \(stage.nameKey)"
                )
                #expect(!stage.id.isEmpty)
            }
        }
    }

    // MARK: - Journey catalog

    @Test("Amazon ships exactly the four expected journey ids")
    func journeyRosterIsTheFourFrozenIDs() {
        let ids = journeys.journeys(in: .amazon).map(\.id).sorted()
        #expect(ids == ["blackwater-night", "flooded-forest", "night-lilies", "river-storm"])
    }

    @Test("flooded-forest is the theme default, and every Amazon journey is premium")
    func defaultAndGating() {
        #expect(journeys.defaultJourney(for: .amazon).id
                    == BundledJourneyRepository.JourneyID.floodedForest)
        for journey in journeys.journeys(in: .amazon) {
            #expect(journey.isPremium, "\(journey.id) should be premium")
            #expect(journey.segmentsPerBar == 5)
            #expect(journey.keyframes.count == 6, "\(journey.id): segmentsPerBar + 1 keyframes")
        }
    }

    /// Each journey's particle kind is distinct — the thing that stops four
    /// scenes on two gradients reading as hue variants of one another. All four
    /// kinds are new to this theme, which is deliberate: with the hue ramps as
    /// flat as they are, the particles are carrying almost the whole difference.
    @Test("the four Amazon journeys each paint a different, brand-new particle kind")
    func journeysUseDistinctNewKinds() throws {
        let expected: [String: ParticleKind] = [
            "flooded-forest":   .seedfall,
            "river-storm":      .rainstrike,
            "blackwater-night": .eyeshine,
            "night-lilies":     .lilypetal,
        ]
        for (id, kind) in expected {
            let journey = try #require(journeys.journey(id: id))
            let kinds = Set(journey.keyframes.compactMap { $0.particleConfig?.kind })
            #expect(kinds == [kind], "\(id) should paint only \(kind)")
        }
    }

    /// **Every Amazon journey paints a kind authored for this theme.** Repointing
    /// one at an older kind would look like a harmless one-word change and would
    /// quietly cost the theme its visual identity.
    ///
    /// This used to be justified as "Amazon is the first theme where no journey
    /// draws a round particle". That stopped being true when `river-storm` became
    /// a real raindrop, whose `.rainstrike` is the round **bubble** of its wake.
    /// (Its falling drop is a teardrop, but that is a sprite rather than a
    /// particle, so it is not a `ParticleKind` at all.) What actually separates
    /// the set is behaviour: a seed that
    /// autorotates, rain that is braked and leaves a wake, eyes that blink and
    /// hold position, and a petal that rocks in the flower's two colours.
    @Test("no Amazon journey reuses a pre-existing particle kind")
    func noAmazonJourneyReusesAnOlderKind() {
        let amazonKinds: Set<ParticleKind> = [.seedfall, .rainstrike, .eyeshine, .lilypetal]
        for journey in journeys.journeys(in: .amazon) {
            for keyframe in journey.keyframes {
                guard let kind = keyframe.particleConfig?.kind else {
                    Issue.record("\(journey.id) has a keyframe with no particle layer")
                    continue
                }
                #expect(amazonKinds.contains(kind), "\(journey.id) paints \(kind)")
            }
        }
    }

    /// The two daylight journeys share the theme gradient — the Freshwater
    /// arrangement, not Satoyama's where every journey ships its own stops —
    /// and the two night scenes each get a dedicated palette.
    @Test("Amazon's daylight journeys wear the theme stops; its night scenes do not")
    func paletteAssignment() throws {
        for id in ["flooded-forest", "river-storm"] {
            let journey = try #require(journeys.journey(id: id))
            for keyframe in journey.keyframes {
                #expect(keyframe.gradientColorIDs.count == 4)
                for stop in keyframe.gradientColorIDs {
                    #expect(stop.hasPrefix("Theme.Amazon"), "\(id) renders over \(stop)")
                }
            }
        }
        let dedicated = ["blackwater-night": "Journey.BlackwaterNight",
                         "night-lilies": "Journey.NightLilies"]
        for (id, prefix) in dedicated {
            let journey = try #require(journeys.journey(id: id))
            for keyframe in journey.keyframes {
                #expect(keyframe.gradientColorIDs.count == 4)
                for stop in keyframe.gradientColorIDs {
                    #expect(stop.hasPrefix(prefix), "\(id) renders over \(stop)")
                }
            }
        }
    }

    /// **The flat ramps are the point, not an omission.** The usable green
    /// window is about 31° wide and the theme gradient already spends 10 of it,
    /// so a Satoyama-sized rotation walks Stop1 into `dragon-gate`'s green or
    /// Stop4 into the Kelp Garden scene's. Amazon differentiates on particles
    /// and rays instead — which is exactly why all four kinds are new. Anyone
    /// widening these to "give the journeys more progression" has to break this
    /// test first.
    @Test("Amazon's hue ramps stay inside a narrow band")
    func hueRampsStayFlat() throws {
        for journey in journeys.journeys(in: .amazon) {
            let ramp = journey.keyframes.map(\.hueShiftDegrees)
            let travel = (ramp.max() ?? 0) - (ramp.min() ?? 0)
            #expect(travel <= 10, "\(journey.id) rotates \(travel)°, which is not flat")
        }
        // river-storm is the one that crosses zero: pre-storm light is warm and
        // the squall cools it. That sign change is what keeps it distinct from
        // flooded-forest, which shares its gradient.
        let storm = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.riverStorm))
        let ramp = storm.keyframes.map(\.hueShiftDegrees)
        #expect(ramp == [4, 2, 0, -2, -4, -6])
    }

    /// Density endpoints used to be the lever that distinguished several of
    /// these scenes, and this asserted the shape of that lever: `river-storm` at
    /// the widest range, `blackwater-night` at the lowest ceiling.
    ///
    /// Both are gone as *ramps*. The renderer holds screen coverage constant
    /// instead, so no journey authors a density curve any more. What is left to
    /// guard is that a journey only steps off that ramp deliberately, which is
    /// what the allowlist is: a deviation is an accident until somebody records
    /// the value and the reason in both places.
    ///
    /// The one entry is a *correction* rather than a house density.
    ///
    /// `blackwater-night` trims **down**, to 0.81. An eye pair inks far less than
    /// its width implies — two narrow lenses with empty canvas between them — so
    /// the ramp scores it small and grants plenty, while on screen they are the
    /// highest-contrast particle in the catalog on the darkest water in it.
    ///
    /// `river-storm` briefly held a second entry and no longer does. Two earlier
    /// cuts of its rain trimmed **up**, to buy back the drops that a heavier
    /// silhouette costs under constant coverage. Once the wake grew to span the
    /// whole fall that stopped being the right call: a particle now inks about
    /// seven times what a plain teardrop did, and forcing the old count back
    /// would put a wall of ink on screen. It rides the ramp untrimmed.
    @Test("only the recorded journeys leave the unified density ramp")
    func onlyRecordedJourneysTrimDensity() {
        let recorded: [String: Double] = [
            BundledJourneyRepository.JourneyID.blackwaterNight: 0.81,
        ]
        for journey in journeys.allJourneys() {
            for keyframe in journey.keyframes {
                guard let particle = keyframe.particleConfig else { continue }
                let expected = recorded[journey.id] ?? 1.0
                #expect(
                    particle.intensity == expected,
                    "\(journey.id) is off the unified density ramp with no recorded reason"
                )
            }
        }
    }

    /// Speed is not a per-journey property any more: the renderer runs one ramp
    /// for every scene, and `ParticleConfig.speed` survives only as a trim for the
    /// three ambient backdrops that are not tanks. A journey that sets it would
    /// move at a pace no other journey has — the exact divergence the ramp
    /// replaced, where per-kind bases spanning 10x were multiplied by per-journey
    /// speeds spanning 4.7x and nothing predicted what you saw.
    ///
    /// `river-storm` does hold a pace no other journey has, but it gets there
    /// through `ParticleMotion.fallingBand` rather than this trim — it pins the
    /// ramp to a point instead of scaling it, which is a different thing and is
    /// guarded separately below.
    @Test("no journey authors its own particle speed")
    func noJourneyAuthorsSpeed() {
        for journey in journeys.allJourneys() {
            for keyframe in journey.keyframes {
                guard let particle = keyframe.particleConfig else { continue }
                #expect(particle.speed == 1.0, "\(journey.id) is off the unified ramp")
            }
        }
    }

    /// The ambient field is the shared animation, and leaving it is a much
    /// larger step than trimming a ramp: a falling band spawns somewhere else,
    /// has its lifetime solved rather than authored, takes no parallax, and stops
    /// answering to the steps bar at all. So it is an allowlist for the same
    /// reason the density trim is — a second journey doing this is an accident
    /// until somebody writes down why here.
    ///
    /// `river-storm` is the only one, and the reason is that its layer is
    /// weather rather than water. Rain does not get heavier because you walked,
    /// and it does not drift sideways with a current it is not part of.
    @Test("only river-storm leaves the shared ambient field")
    func onlyRiverStormLeavesTheAmbientField() {
        for journey in journeys.allJourneys() {
            for keyframe in journey.keyframes {
                guard let particle = keyframe.particleConfig else { continue }
                if journey.id == BundledJourneyRepository.JourneyID.riverStorm {
                    #expect(
                        particle.motion == .fallingBand(travelFraction: 1.0 / 3.0, rampProgress: 1.0),
                        "river-storm's rain changed shape without a note here"
                    )
                } else {
                    #expect(particle.motion == .ambient,
                            "\(journey.id) left the ambient field with no recorded reason")
                }
            }
        }
    }

    #if os(iOS)
    /// A falling-band journey's `ParticleKind` describes the **wake**, not the
    /// drop — one emitter rides each falling drop and deposits its particles
    /// into the scene, so what it emits has to be something that stays put.
    ///
    /// A kind with real travel here would be the exact bug the split was made to
    /// fix: the shed particles would stream away instead of marking the path the
    /// drop took, which is what every single-texture cut of this rain did.
    ///
    /// Guarded and main-actor-isolated because it is the only test here that
    /// reaches out of the catalog into `SharedUI`'s emitter factory, which is
    /// iOS-only and `@MainActor`. The rest of this suite is plain data.
    @MainActor
    @Test("a falling-band kind emits a wake that stays where it is shed")
    func fallingBandKindsEmitAStationaryWake() {
        for journey in journeys.allJourneys() {
            for keyframe in journey.keyframes {
                guard let particle = keyframe.particleConfig,
                      case .fallingBand = particle.motion else { continue }
                let emitter = ParticleEmitterFactory.make(kind: particle.kind)
                #expect(emitter.particleSpeed < 10, "\(particle.kind) travels; a wake must not")
                #expect(emitter.xAcceleration == 0, "\(particle.kind) drifts sideways")
                #expect(emitter.targetNode == nil,
                        "the target is set per drop by the renderer, not by the factory")
            }
        }
    }
    #endif

    // MARK: - Light rays

    /// `.canopy` is the first ray style that is not a clean fan, and the only
    /// journey that uses it. The two night scenes take opposite calls for the
    /// same reason: `blackwater-night` keeps moonlight because a river at night
    /// has a sky over it, while `night-lilies` has none — the flowers open at
    /// night, and shafts from above would contradict the one fact the scene is
    /// about.
    @Test("only flooded-forest uses canopy rays, and the lily field uses none")
    func lightRaysAssignment() throws {
        let forest = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.floodedForest))
        #expect(forest.keyframes.allSatisfy { $0.lightRays == .canopy })

        let lilies = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.nightLilies))
        #expect(lilies.keyframes.allSatisfy { $0.lightRays == nil })

        let storm = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.riverStorm))
        #expect(storm.keyframes.allSatisfy { $0.lightRays == nil }, "a storm has closed the sky")

        // No other journey in the app should quietly pick up canopy rays: it is
        // a warm gold dapple, wrong over every palette but the jungle green.
        for journey in journeys.allJourneys() where journey.theme != .amazon {
            #expect(journey.keyframes.allSatisfy { $0.lightRays != .canopy },
                    "\(journey.id) should not use canopy rays")
        }
    }
}
