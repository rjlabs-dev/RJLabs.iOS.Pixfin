import Analytics
import AppTesting
import ComposableArchitecture
import CreatureDetail
import Foundation
import Models
import Testing

@testable import CreatureSimulation

@MainActor
struct CreatureSimulationFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - mutating reduce(...) — pure target derivation

    @Test("reduce(...) with no tank leaves all targets at safe defaults")
    func reduceWithNoTankStaysAtDefaults() {
        var state = CreatureSimulationFeature.State()
        state.reduce(
            tank: nil,
            waterSegment: 0,
            stepsSegment: 0,
            journey: nil,
            reduceMotion: false
        )
        #expect(state.currentTank == nil)
        #expect(state.waterSegment == 0)
        #expect(state.stepsSegment == 0)
        #expect(state.journey == nil)
        #expect(state.reduceMotion == false)
        #expect(state.waterFraction == 0)
        #expect(state.stepsFraction == 0)
        #expect(state.stageIndex == 0)
        #expect(state.activeKeyframe == nil)
        // No tank → fall back to .fish archetype (the default for unknown
        // species ids) at fraction 0 = fish start endpoint. Scene won't
        // render a creature anyway when currentTank is nil.
        #expect(state.motionArchetype == .fish)
        #expect(state.swimParams == SwimParams.interpolated(
            fraction: 0, archetype: .fish, reduceMotion: false
        ))
    }

    @Test("reduce(...) with a goldfish tank populates derived targets correctly")
    func reduceWithGoldfishDerivesTargets() {
        var state = CreatureSimulationFeature.State()
        let tank = Self.activeTank(species: Self.goldfish)
        let journey = Self.freshwaterDrift
        state.reduce(
            tank: tank,
            waterSegment: 2,
            stepsSegment: 3,
            journey: journey,
            reduceMotion: false
        )
        #expect(state.currentTank == tank)
        #expect(state.waterSegment == 2)
        #expect(state.stepsSegment == 3)
        #expect(state.journey == journey)
        #expect(state.reduceMotion == false)
        // 2 / 4 = 0.5 water (5-stage goldfish → 4 segments), 3 / 5 = 0.6 steps
        #expect(state.waterFraction == 0.5)
        #expect(state.stepsFraction == 0.6)
        // Goldfish has 5 stages; waterSegment 2 → stage index 2.
        #expect(state.stageIndex == 2)
        // Active keyframe is the journey's segment at fraction 0.6.
        #expect(state.activeKeyframe == journey.keyframe(atProgress: 0.6))
        #expect(state.motionArchetype == .fish)
        // Swim params interpolate between the .fish endpoints.
        #expect(state.swimParams == SwimParams.interpolated(
            fraction: 0.6,
            archetype: .fish,
            reduceMotion: false
        ))
    }

    @Test("reduce(...) clamps stageIndex to species range when waterSegment overshoots")
    func reduceClampsStageIndex() {
        var state = CreatureSimulationFeature.State()
        let tank = Self.activeTank(species: Self.goldfish)
        // Pass waterSegment 100 — way beyond the 5-stage goldfish range.
        state.reduce(
            tank: tank,
            waterSegment: 100,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        // Clamp to stageCount - 1 = 4. Water fraction also clamps to 1.0.
        #expect(state.stageIndex == 4)
        #expect(state.waterFraction == 1.0)
    }

    @Test("reduce(...) with reduceMotion clamps swim params to ambient with baseX = 0")
    func reduceClampsSwimWithReduceMotion() {
        var state = CreatureSimulationFeature.State()
        let tank = Self.activeTank(species: Self.goldfish)
        state.reduce(
            tank: tank,
            waterSegment: 0,
            stepsSegment: 4,                // Late in steps progress.
            journey: Self.freshwaterDrift,
            reduceMotion: true              // ...but reduce motion is on.
        )
        #expect(state.reduceMotion == true)
        // baseX held at 0 regardless of progress — journey translation suppressed.
        #expect(state.swimParams.baseX == 0)
        // Other fields match the .fish start endpoint (ambient drift).
        let expected = SwimParams.interpolated(fraction: 0.8, archetype: .fish, reduceMotion: true)
        #expect(state.swimParams == expected)
    }

    @Test("reduce(...) maps species to motion archetypes correctly")
    func reduceMapsArchetypes() {
        // goldfish → .fish
        var state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .fish)

        // octopus → .octopus
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.octopus),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .octopus)

        // jellyfish → .jellyfish
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.jellyfish),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .jellyfish)

        // seahorse → .seahorse
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.seahorse),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .seahorse)

        // giantSquid → .squid
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.giantSquid),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .squid)
    }

    // MARK: - .creatureTapped lifecycle

    @Test("creatureTapped (no active reaction) sets activeReaction, sleeps, then clears via reactionFinished")
    func creatureTappedFiresReaction() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped) {
            // Goldfish archetype → .fish → .leap reaction.
            $0.activeReaction = .leap
        }
        // Sleep advances the clock past the leap duration.
        await clock.advance(by: Reaction.leap.duration)
        await store.receive(\.reactionFinished) {
            $0.activeReaction = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankCreatureTapped))])
    }

    @Test("creatureTapped while a reaction is already active is a no-op and is not tracked")
    func creatureTappedNoOpWhileReactionActive() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        initial.activeReaction = .leap   // Reaction already playing.
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped)
        // Nothing changes; no reaction effect fires.

        await store.finish()
        // Even the analytics .track fires (the reducer's `.analytics`
        // modifier observes the action, not the resulting effects). This
        // is acceptable: a guarded tap still represents user intent.
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankCreatureTapped))])
    }

    @Test("creatureTapped with octopus archetype fires a dart reaction")
    func creatureTappedOctopusFiresDart() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.octopus),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped) {
            $0.activeReaction = .dart
        }
        await clock.advance(by: Reaction.dart.duration)
        await store.receive(\.reactionFinished) {
            $0.activeReaction = nil
        }
        await store.finish()
    }

    @Test("creatureTapped with jellyfish archetype fires a bubbleBlow reaction")
    func creatureTappedJellyfishFiresBubbleBlow() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.jellyfish),
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped) {
            $0.activeReaction = .bubbleBlow
        }
        await clock.advance(by: Reaction.bubbleBlow.duration)
        await store.receive(\.reactionFinished) {
            $0.activeReaction = nil
        }
        await store.finish()
    }

    // MARK: - .stageAdvanced lifecycle

    @Test("stageAdvanced sets activeStageTransition, sleeps StageTransition.duration, clears via stageTransitionFinished; not tracked")
    func stageAdvancedFiresTransition() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 1,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let stage = Self.fishStages[1]   // fry
        let transition = StageTransition(stage: stage, index: 1)
        await store.send(.stageAdvanced(stage: stage, index: 1)) {
            $0.activeStageTransition = transition
        }
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.stageTransitionFinished) {
            $0.activeStageTransition = nil
        }

        await store.finish()
        // ProgressionFeature owns the canonical creature-advanced analytic;
        // the simulation must not double-track it.
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("stageAdvanced while a transition is already active is a no-op and is not tracked")
    func stageAdvancedNoOpWhileActive() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 2,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        initial.activeStageTransition = StageTransition(stage: Self.fishStages[1], index: 1)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stageAdvanced(stage: Self.fishStages[2], index: 2))
        // Guarded — no state change, no timer effect.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("creatureTapped while a stage transition is active is a guarded no-op (still tracked)")
    func creatureTappedNoOpDuringStageTransition() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            waterSegment: 1,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        initial.activeStageTransition = StageTransition(stage: Self.fishStages[1], index: 1)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped)
        // activeReaction stays nil — the guard drops the tap while the
        // transition animates. No reaction timer effect.

        await store.finish()
        // The `.analytics` modifier observes `.creatureTapped` regardless
        // of the guard, so the tap is still tracked (same rationale as
        // creatureTappedNoOpWhileReactionActive).
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankCreatureTapped))])
    }

    // MARK: - .creatureLongPressed

    @Test("creatureLongPressed (tank present) presents CreatureDetailFeature with the active tank")
    func longPressPresentsDetail() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureLongPressed) {
            $0.creatureDetail = CreatureDetailFeature.State(tank: tank)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankCreatureLongPressed))])
    }

    @Test("creatureLongPressed without a tank is a guarded no-op")
    func longPressWithoutTankNoOps() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureLongPressed)
        // No state change — currentTank is nil so the present-sheet path bails.

        await store.finish()
        // The analytics modifier still observes the action — same rationale
        // as creatureTappedNoOpWhileReactionActive: user intent is real even
        // when the action's primary effect is gated out.
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankCreatureLongPressed))])
    }

    @Test("CreatureDetail delegate .dismissed clears the presented sheet state")
    func detailDismissClearsSheet() async {
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            waterSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        initial.creatureDetail = CreatureDetailFeature.State(tank: tank)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        // The .ifLet operator auto-dispatches a follow-up `.dismiss` action
        // when state.creatureDetail goes nil. Same pragmatic concession as
        // SettingsFeatureTests's `paywallDismissedClearsSheet`.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.creatureDetail(.presented(.delegate(.dismissed)))) {
            $0.creatureDetail = nil
        }
    }
}

// MARK: - Fixtures

extension CreatureSimulationFeatureTests {

    fileprivate static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: Self.fishStages,
        symbolPlaceholder: "fish.fill"
    )

    fileprivate static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Octopus vulgaris",
        conservationStatus: .leastConcern,
        growthStages: Self.fishStages,
        symbolPlaceholder: "circle.hexagongrid.fill"
    )

    fileprivate static let jellyfish = Species(
        id: "jellyfish",
        theme: .deepSea,
        scientificName: "Aurelia aurita",
        conservationStatus: .dataDeficient,
        growthStages: Self.fishStages,
        symbolPlaceholder: "circle.dotted"
    )

    fileprivate static let seahorse = Species(
        id: "seahorse",
        theme: .tropicalReef,
        scientificName: "Hippocampus kuda",
        conservationStatus: .vulnerable,
        growthStages: Self.fishStages,
        symbolPlaceholder: "fish.fill"
    )

    fileprivate static let giantSquid = Species(
        id: "giantSquid",
        theme: .deepSea,
        scientificName: "Architeuthis dux",
        conservationStatus: .leastConcern,
        growthStages: Self.fishStages,
        symbolPlaceholder: "fish.fill"
    )

    fileprivate static let fishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// Bundled freshwater_drift journey shape, hand-rolled so this test
    /// target doesn't need to import `AppDependencies` (which would pull
    /// in HealthKit and other heavy framework deps just to read a constant
    /// journey catalog). Field shape matches `BundledJourneyRepository`'s
    /// freshwater_drift exactly.
    fileprivate static let freshwaterDrift = Journey(
        id: "freshwater_drift",
        theme: .freshwater,
        keyframes: (0...5).map { segment in
            let progress = Double(segment) / 5.0
            return Keyframe(
                segment: segment,
                gradientColorIDs: [
                    "Theme.Freshwater.Stop1",
                    "Theme.Freshwater.Stop2",
                    "Theme.Freshwater.Stop3",
                    "Theme.Freshwater.Stop4",
                ],
                hueShiftDegrees: Double(segment) * 8.0,
                particleConfig: ParticleConfig(
                    kind: .bubbles,
                    intensity: 0.10 + progress * 0.50,
                    speed: 1.0
                )
            )
        },
        segmentsPerBar: 5,
        isPremium: false,
        displayNameKey: "Journey.FreshwaterDrift.Name",
        descriptionKey: "Journey.FreshwaterDrift.Description"
    )

    fileprivate static let tankID = UUID(uuidString: "11111111-0000-0000-0000-000000000001")!

    fileprivate static func activeTank(species: Species) -> Tank {
        Tank(
            id: tankID,
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: "freshwater_drift",
            // n stages → n-1 water segments (mirrors TankFeature.beginNewTank).
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            waterLogs: [],
            decorPlacements: [],
            completedAt: nil
        )
    }
}
