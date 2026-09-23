import Models
import Testing

@testable import AppDependencies

/// Bundled-catalog guards for the Satoyama theme.
///
/// The catalogs are pure data, so the failure mode they have is not a crash —
/// it is shipping something subtly wrong that nothing notices. These tests pin
/// the parts that are (a) load-bearing for rendering, (b) frozen forever once
/// released, or (c) easy to break while editing a neighbouring entry.
struct SatoyamaCatalogTests {

    private let species = BundledSpeciesRepository()
    private let journeys = BundledJourneyRepository()

    // MARK: - Species roster

    /// The roster is exactly seven, and the ids are frozen. Every id doubles as
    /// the sprite-asset prefix, the localization-key segment and an analytics
    /// value, so a rename after release breaks archived tanks' art and splits
    /// funnel queries in two.
    @Test("Satoyama ships exactly the seven expected species ids")
    func rosterIsTheSevenFrozenIDs() {
        let ids = species.species(in: .satoyama).map(\.id).sorted()
        #expect(ids == [
            "freshwater-crab",
            "genji-firefly",
            "giant-salamander",
            "japanese-pond-turtle",
            "koi",
            "medaka",
            "rosy-bitterling",
        ])
    }

    /// Stage counts drive the steps bar's growth-segment count (`stageCount - 1`), and
    /// each is a biological claim rather than a tuning knob — the 3-stage crab
    /// is short because it develops directly, and the 7-stage salamander is long
    /// because it genuinely metamorphoses. Pin them so a "let's make these
    /// consistent" edit has to argue with the biology first.
    @Test("each Satoyama species keeps its biologically-grounded stage count")
    func stageCountsMatchBiology() {
        let expected: [String: Int] = [
            "freshwater-crab": 3,       // direct development - no zoea, no megalopa
            "medaka": 4,                // matures in months; no drawable sub-adult
            "japanese-pond-turtle": 4,  // standard herpetological ladder
            "rosy-bitterling": 5,
            "koi": 5,
            "genji-firefly": 5,         // complete metamorphosis
            "giant-salamander": 7,      // ties the snowflake moray for longest
        ]
        for (id, count) in expected {
            let match = species.species(id: id)
            #expect(match?.stageCount == count, "\(id) should have \(count) stages")
        }
    }

    /// The koi ladder is the one deliberate departure from the generic fish
    /// series, and the departure *is* the educational hook. If someone
    /// "normalises" it to hatchling → fry → juvenile → sub-adult → mature, a koi
    /// tank becomes indistinguishable from a goldfish tank.
    @Test("koi keeps the nishikigoi hobby age classes, not the generic fish ladder")
    func koiUsesHobbyVocabulary() {
        // Hoisted out of `#expect`: `map` is `rethrows`, and handing it a key
        // path inside the macro's expansion trips "call is to 'rethrows'
        // function, but argument function can throw". A closure or a hoisted
        // `let` both avoid it; the `let` reads better here.
        let stages = species.species(id: "koi")?.growthStages.map(\.id)
        #expect(stages == ["hatchling", "chigyo", "tosai", "nisai", "sansai"])
    }

    /// Stage 1 is the bitterling's single most remarkable fact — it spawns
    /// inside a living freshwater mussel — so it is not interchangeable with a
    /// generic egg or hatchling stage.
    @Test("the bitterling's first stage is the mussel embryo")
    func bitterlingStartsInsideTheMussel() {
        let fish = species.species(id: "rosy-bitterling")
        #expect(fish?.growthStages.first?.id == "mussel-embryo")
    }

    /// The second place in the catalog where a stage's id and its localization
    /// key diverge, after the shark's pup. `GrowthStage.Larva` is the larval
    /// fishes', and Japanese and Chinese name a fish larva 幼生 but an insect's
    /// 幼虫 - the word the firefly's own next stage is built on (終齢幼虫). On
    /// the fish key the ladder read 幼生 then 終齢幼虫, wrong in two of the nine
    /// catalogs and invisible to anyone reading only English.
    @Test("the firefly's larva uses its own localization key, not the fishes'")
    func fireflyLarvaDoesNotBorrowTheFishKey() throws {
        let firefly = try #require(species.species(id: "genji-firefly"))
        let larva = try #require(firefly.growthStages.first { $0.id == "larva" })
        #expect(larva.nameKey == "GrowthStage.InsectLarva")

        // The fish keep the key the firefly left, so this is a divergence
        // rather than a rename that left them behind.
        for id in ["blue-tang", "anglerfish", "viperfish", "electric-eel"] {
            let fish = species.species(id: id)
            #expect(fish?.growthStages.first { $0.id == "larva" }?.nameKey == "GrowthStage.Larva", "\(id)")
        }
    }

    /// `Species.repointedStageKeys` moves a stage onto its new key when a saved
    /// tank or gallery record decodes. It has to name the key the catalog uses,
    /// or a saved creature and a new one of the same species render the same
    /// stage under two different names. Iterates the table, so a later entry
    /// for any theme is covered too.
    @Test("every re-pointed stage key matches the bundled catalog")
    func repointedStageKeysMatchTheCatalog() throws {
        #expect(!Species.repointedStageKeys.isEmpty)
        for (speciesID, stages) in Species.repointedStageKeys {
            let creature = try #require(species.species(id: speciesID), "\(speciesID) is not in the catalog")
            for (stageID, key) in stages {
                let stage = creature.growthStages.first { $0.id == stageID }
                #expect(stage?.nameKey == key, "\(speciesID)/\(stageID) should be \(key) in the catalog")
            }
        }
    }

    /// `symbolPlaceholder` remains the live rendering path for Satoyama's four
    /// not-yet-illustrated species and a defensive fallback for the illustrated
    /// crab, turtle, and firefly. The roster's whole pitch is that they are not
    /// all fish; identical `fish.fill` glyphs would contradict that on sight.
    @Test("non-fish Satoyama species carry a silhouette-appropriate placeholder")
    func placeholdersDistinguishTheNonFish() {
        #expect(species.species(id: "japanese-pond-turtle")?.symbolPlaceholder == "tortoise.fill")
        #expect(species.species(id: "genji-firefly")?.symbolPlaceholder == "ladybug.fill")
        #expect(species.species(id: "giant-salamander")?.symbolPlaceholder == "lizard.fill")
        #expect(species.species(id: "freshwater-crab")?.symbolPlaceholder == "ant.fill")
    }

    /// Every stage id must resolve to a `GrowthStage.<Name>` localization key.
    /// A stage carrying an empty or malformed key renders as a raw key string in
    /// the day-counter line, which is the kind of thing that ships unnoticed.
    @Test("every Satoyama growth stage declares a GrowthStage localization key")
    func everyStageHasANameKey() {
        for creature in species.species(in: .satoyama) {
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

    @Test("Satoyama ships exactly the five expected journey ids")
    func journeyRosterIsTheFiveFrozenIDs() {
        let ids = journeys.journeys(in: .satoyama).map(\.id).sorted()
        #expect(ids == ["dragon-gate", "firefly-dusk", "maple-fall", "petal-raft", "snow-viewing"])
    }

    @Test("dragon-gate is the theme default, and every Satoyama journey is premium")
    func defaultAndGating() {
        #expect(journeys.defaultJourney(for: .satoyama).id == BundledJourneyRepository.JourneyID.dragonGate)
        for journey in journeys.journeys(in: .satoyama) {
            #expect(journey.isPremium, "\(journey.id) should be premium")
            #expect(journey.segmentsPerBar == 5)
            #expect(journey.keyframes.count == 6, "\(journey.id): segmentsPerBar + 1 keyframes")
        }
    }

    /// **Whitewater from the very first keyframe, and that boundary is the
    /// point of the test.** The keyframe is chosen from the *steps* fraction, so
    /// anything gated behind keyframe 2 does not appear until 12,000 of a tank's
    /// 40,000 steps. This journey used to open on two keyframes of drifting
    /// `.pollen`, which meant a new user's entire first impression of the
    /// flagship Satoyama scene was the plain shared dot. Re-introducing any
    /// opening phase here re-introduces that, so the assertion is deliberately
    /// on keyframe 0 rather than on the set of kinds.
    @Test("dragon-gate paints whitewater from keyframe 0, not just after the climb")
    func dragonGateOpensOnWhitewater() throws {
        let journey = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.dragonGate))
        #expect(journey.keyframes.first?.particleConfig?.kind == .whitewater)
        #expect(journey.keyframes.map { $0.particleConfig?.kind }
                    .allSatisfy { $0 == .whitewater })
    }

    /// Not `.bubbles`, and the reason is narrative rather than cosmetic: bubbles
    /// **rise**, so that layer drifted along with the climbing carp and worked
    /// against the one thing this journey depicts. `.whitewater` falls past it.
    /// Swapping it back would quietly undo the ascent cue, which is the sort of
    /// change that looks harmless in a diff.
    @Test("dragon-gate uses falling whitewater, never rising bubbles")
    func dragonGateDoesNotRise() throws {
        let journey = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.dragonGate))
        let kinds = Set(journey.keyframes.compactMap { $0.particleConfig?.kind })
        #expect(kinds == [.whitewater])
        #expect(!kinds.contains(.bubbles))
    }

    /// Neither density nor speed is a catalog value any more: the renderer runs
    /// one density ramp and one speed ramp for every scene, so `dragon-gate`
    /// thickening as the carp climbs is now something it gets for free rather
    /// than something it authors.
    ///
    /// What this guards is that it has not quietly opted *out*. A journey that
    /// sets either trim gives itself a pace or a density no other journey has —
    /// which is the divergence the ramps replaced, where per-kind bases and
    /// per-journey values multiplied into numbers that predicted nothing you
    /// could see on screen.
    ///
    /// The old assertion here pinned the opening density as a fraction of the
    /// peak. It is worth remembering why it was a *ratio*: an absolute floor was
    /// tried first and went stale within the day, because absolute density is a
    /// function of particle shape and gets re-tuned whenever a shape changes.
    /// The renderer now solves that problem properly, by holding screen coverage
    /// constant rather than any number a human wrote down.
    @Test("dragon-gate rides the renderer's ramps rather than authoring its own")
    func dragonGateRidesTheSharedRamps() throws {
        let journey = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.dragonGate))
        for keyframe in journey.keyframes {
            let particle = try #require(keyframe.particleConfig)
            #expect(particle.intensity == 1.0, "density is the renderer's, not the catalog's")
            #expect(particle.speed == 1.0, "and so is pace")
        }
    }

    /// The hue ramp lands on gold at the crest, which is where the 登竜門 legend
    /// puts the transformation. Even 12° steps except the last, which eases to 10.
    @Test("dragon-gate's hue ramp eases to -58 at the crest")
    func dragonGateHueRamp() throws {
        let journey = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.dragonGate))
        let ramp = journey.keyframes.map(\.hueShiftDegrees)
        #expect(ramp == [0, -12, -24, -36, -48, -58])
    }

    /// Each of the five ships its own dedicated palette — Satoyama is the first
    /// theme where that is true of every journey — so none of them renders over
    /// `Theme.Satoyama.*`, which stays purely the gallery / picker identity.
    @Test("every Satoyama journey uses its own dedicated palette, not the theme stops")
    func journeysUseDedicatedPalettes() {
        let expected: [String: String] = [
            "dragon-gate":  "Journey.DragonGate",
            "firefly-dusk": "Journey.FireflyDusk",
            "petal-raft":   "Journey.PetalRaft",
            "maple-fall":   "Journey.MapleFall",
            "snow-viewing": "Journey.SnowViewing",
        ]
        for journey in journeys.journeys(in: .satoyama) {
            let prefix = expected[journey.id]
            for keyframe in journey.keyframes {
                #expect(keyframe.gradientColorIDs.count == 4, "\(journey.id): four stops")
                for id in keyframe.gradientColorIDs {
                    #expect(id.hasPrefix(prefix ?? "?"), "\(journey.id) renders over \(id)")
                }
            }
        }
    }

    /// Each journey's particle kind is distinct, which is what stops the five
    /// from reading as hue variants of one scene. Three of the five new kinds
    /// appear here; the fourth (`.whitewater`) is dragon-gate's, throughout.
    @Test("the four seasonal journeys each paint a different particle kind")
    func seasonalJourneysUseDistinctKinds() throws {
        let expected: [String: ParticleKind] = [
            "firefly-dusk": .fireflies,
            "petal-raft":   .petals,
            "maple-fall":   .leaves,
            "snow-viewing": .snow,
        ]
        for (id, kind) in expected {
            let journey = try #require(journeys.journey(id: id))
            let kinds = Set(journey.keyframes.compactMap { $0.particleConfig?.kind })
            #expect(kinds == [kind], "\(id) should paint only \(kind)")
        }
    }

    /// `.snow` exists precisely because `.marineSnow` is wrong for weather — a
    /// near-vertical column with no lateral drift. Reusing it would also have
    /// made Satoyama's winter and the Deep Sea abyss share an emitter outright.
    @Test("snow-viewing does not reuse the deep-sea marine snow emitter")
    func snowViewingDoesNotReuseMarineSnow() throws {
        let winter = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.snowViewing))
        let abyss = try #require(journeys.journey(id: BundledJourneyRepository.JourneyID.marineSnow))
        let winterKinds = Set(winter.keyframes.compactMap { $0.particleConfig?.kind })
        let abyssKinds = Set(abyss.keyframes.compactMap { $0.particleConfig?.kind })
        #expect(winterKinds == [.snow])
        #expect(abyssKinds == [.marineSnow])
        #expect(winterKinds.isDisjoint(with: abyssKinds))
    }

    // MARK: - Cross-catalog invariants

    /// Every theme must resolve a default journey, or the "Pick a scene" step
    /// has nothing to seed with and an unresolvable journey id has no fallback.
    @Test("every theme still resolves a default journey and a non-empty roster")
    func everyThemeIsComplete() {
        for theme in SpeciesTheme.allCases {
            #expect(journeys.defaultJourney(for: theme).theme == theme)
            #expect(!journeys.journeys(in: theme).isEmpty, "\(theme) has no journeys")
            #expect(!species.species(in: theme).isEmpty, "\(theme) has no species")
        }
    }

    /// Ids are frozen across the whole catalog, so a duplicate is a silent
    /// collision: two species sharing an id would share sprites and analytics.
    @Test("species and journey ids are globally unique across all themes")
    func idsAreUnique() {
        let speciesIDs = species.allSpecies().map(\.id)
        #expect(Set(speciesIDs).count == speciesIDs.count)
        #expect(speciesIDs.count == 32, "17 marine + 7 Satoyama + 8 Amazon (angelfish moved to Amazon)")

        let journeyIDs = journeys.allJourneys().map(\.id)
        #expect(Set(journeyIDs).count == journeyIDs.count)
        #expect(journeyIDs.count == 17, "8 marine + 5 Satoyama + 4 Amazon")
    }
}
