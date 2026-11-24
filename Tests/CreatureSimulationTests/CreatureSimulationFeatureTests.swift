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
            growthSegment: 0,
            stepsSegment: 0,
            journey: nil,
            reduceMotion: false
        )
        #expect(state.currentTank == nil)
        #expect(state.growthSegment == 0)
        #expect(state.stepsSegment == 0)
        #expect(state.journey == nil)
        #expect(state.reduceMotion == false)
        #expect(state.stepsFraction == 0)
        #expect(state.stageIndex == 0)
        #expect(state.activeKeyframe == nil)
        // No tank → fall back to .fish archetype (the default for unknown
        // species ids), which resolves to the .fish calm idle. Scene won't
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
            growthSegment: 2,
            stepsSegment: 3,
            journey: journey,
            reduceMotion: false
        )
        #expect(state.currentTank == tank)
        #expect(state.growthSegment == 2)
        #expect(state.stepsSegment == 3)
        #expect(state.journey == journey)
        #expect(state.reduceMotion == false)
        // The two bars divide the same walk differently: the goldfish's 5 stages
        // give 4 growth segments, the journey 5 scenery ones. Only the journey's
        // fraction is kept as state - the growth one is consumed as a stage index.
        #expect(state.stepsFraction == 0.6)
        // Goldfish has 5 stages; growthSegment 2 → stage index 2.
        #expect(state.stageIndex == 2)
        // Active keyframe is the journey's segment at fraction 0.6.
        #expect(state.activeKeyframe == journey.keyframe(atProgress: 0.6))
        #expect(state.motionArchetype == .fish)
        // Swim params are the constant .fish calm idle — `stepsFraction`
        // no longer interpolates motion (progress is shown via parallax).
        #expect(state.swimParams == SwimParams.interpolated(
            fraction: 0.6,
            archetype: .fish,
            reduceMotion: false
        ))
    }

    @Test("reduce(...) clamps stageIndex to species range when growthSegment overshoots")
    func reduceClampsStageIndex() {
        var state = CreatureSimulationFeature.State()
        let tank = Self.activeTank(species: Self.goldfish)
        // Pass growthSegment 100 — way beyond the 5-stage goldfish range.
        state.reduce(
            tank: tank,
            growthSegment: 100,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        // Clamp to stageCount - 1 = 4.
        #expect(state.stageIndex == 4)
    }

    @Test("swim params are a constant calm idle — independent of steps progress and reduce-motion")
    func swimParamsConstantRegardlessOfStepsAndReduceMotion() {
        // Early steps, motion on.
        var early = CreatureSimulationFeature.State()
        early.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        // Late steps, motion on.
        var late = CreatureSimulationFeature.State()
        late.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 4,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        // Late steps, reduce-motion on.
        var reduced = CreatureSimulationFeature.State()
        reduced.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 4,
            journey: Self.freshwaterDrift, reduceMotion: true
        )

        // The creature never translates or accelerates with steps — the
        // journey is shown via scene parallax instead. So all three states
        // share the identical .fish calm idle, centered (baseX 0).
        #expect(early.swimParams == late.swimParams)
        #expect(late.swimParams == reduced.swimParams)
        #expect(early.swimParams.baseX == 0)
        #expect(early.swimParams == SwimParams.interpolated(
            fraction: 0, archetype: .fish, reduceMotion: false
        ))
    }

    @Test("reduce(...) maps species to motion archetypes correctly")
    func reduceMapsArchetypes() {
        // goldfish → .fish
        var state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .fish)

        // octopus → .octopus
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.octopus),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .octopus)

        // jellyfish → .jellyfish
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.jellyfish),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .jellyfish)

        // seahorse → .seahorse
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.seahorse),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .seahorse)

        // giant-squid → .squid
        state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.giantSquid),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        #expect(state.motionArchetype == .squid)
    }

    // MARK: - .creatureTapped lifecycle

    @Test("creatureTapped presents the creature detail sheet and tracks the tap")
    func creatureTappedPresentsDetail() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // No reaction: the reactions are on the double tap.
        await store.send(.creatureTapped) {
            $0.creatureDetail = CreatureDetailFeature.State(tank: tank, stageIndex: 0)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("hatchling"),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("creatureTapped opens the detail sheet even while a reaction is playing")
    func creatureTappedPresentsDetailWhileReactionActive() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 0,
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

        // The reaction is left to finish under the sheet.
        await store.send(.creatureTapped) {
            $0.creatureDetail = CreatureDetailFeature.State(tank: tank, stageIndex: 0)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("hatchling"),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("creatureTapped without a tank is a guarded no-op (still tracked)")
    func creatureTappedWithoutTankNoOps() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped)
        // No creature, no sheet.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureTapped,
            properties: [
                .tankId: .string(""),
                .speciesId: .string(""),
                .creatureStage: .string(""),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("the motion pool excludes the plume")
    func tapReactionsExcludeSpecialReactions() {
        #expect(Set(Reaction.tapReactions) == Set(Reaction.allCases).subtracting([.fart]))
    }

    @Test("the double-tap pool is every reaction, the plume included")
    func doubleTapReactionsIncludeThePlume() {
        #expect(Set(Reaction.doubleTapReactions) == Set(Reaction.allCases))
    }

    @Test("creatureDoubleTapped (idle) picks a random reaction from the double-tap pool, sleeps its duration, clears via reactionFinished; tracks the double tap")
    func creatureDoubleTappedFiresReaction() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            // Deterministic (seeded) RNG: the pick is reproducible. We assert the
            // *contract* (some reaction from the double-tap pool) rather than a
            // hard-coded case, so the test is
            // robust to the pool order - exhaustivity off for the random `send`,
            // then deterministic lifecycle assertions.
            $0.withRandomNumberGenerator = WithRandomNumberGenerator(LCRNG(seed: 1))
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.creatureDoubleTapped)
        let picked = store.state.activeReaction
        #expect(picked != nil)
        #expect(picked.map { Reaction.doubleTapReactions.contains($0) } == true)
        // A double tap never opens the sheet.
        #expect(store.state.creatureDetail == nil)

        // Clock-driven lifecycle is deterministic regardless of which
        // reaction was picked - advance by that reaction's own duration.
        await clock.advance(by: (picked ?? .leap).duration)
        await store.receive(\.reactionFinished)
        #expect(store.state.activeReaction == nil)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureDoubleTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("hatchling"),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("creatureDoubleTapped while a reaction is already active is a guarded no-op (still tracked)")
    func creatureDoubleTappedNoOpWhileReactionActive() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        initial.activeReaction = .leap   // A reaction is mid-flight.
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureDoubleTapped)
        // Guarded — activeReaction stays .leap, no new reaction fires.

        await store.finish()
        // The `.analytics` modifier observes the action regardless of the
        // guard, so the double-tap is still tracked: a guarded gesture
        // still represents user intent.
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureDoubleTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("hatchling"),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("creatureDoubleTapped while a stage transition is active is a guarded no-op (still tracked)")
    func creatureDoubleTappedNoOpDuringStageTransition() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 1,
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

        await store.send(.creatureDoubleTapped)
        // Guarded by `activeStageTransition == nil` — no reaction mid-transition.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureDoubleTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("fry"),
                .creatureStageIndex: .int(1),
            ]
        ))])
    }

    // MARK: - .stageAdvanced lifecycle

    @Test("stageAdvanced sets activeStageTransition, sleeps StageTransition.duration, clears via stageTransitionFinished; not tracked")
    func stageAdvancedFiresTransition() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 1,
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
            growthSegment: 2,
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

    // MARK: - .completionBloom lifecycle

    @Test("completionBloom waits for the creature to settle in place, then replays the flourish at the terminal stage, sleeps the duration, clears; not tracked")
    func completionBloomFiresTerminalFlourish() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // goldfish → 5 stages → terminal index 4 ("mature").
        let terminal = StageTransition(stage: Self.fishStages[4], index: 4)
        // Nothing plays yet: the creature is still swimming down to where the
        // completed screen rests it, and a halo raised here would go off above it.
        await store.send(.completionBloom) {
            $0.completionBloomAwaitsPlace = true
        }
        await clock.advance(by: StageTransition.duration)
        await store.send(.creatureSettledInPlace) {
            $0.completionBloomAwaitsPlace = false
            $0.activeStageTransition = terminal
        }
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.stageTransitionFinished) {
            $0.activeStageTransition = nil
        }

        await store.finish()
        // TankFeature owns the canonical completion analytic
        // (`tankArchivedToGallery`); the simulation must not double-track.
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("completionBloom while a transition is already active is a guarded no-op (the final segment is both events at once)")
    func completionBloomNoOpWhileTransitioning() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        // The delivery that landed the final segment matured the creature in the
        // same step → that stage transition is already playing; completion must
        // not restart it.
        initial.activeStageTransition = StageTransition(stage: Self.fishStages[4], index: 4)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.completionBloom)
        // Guarded — no state change, no timer effect.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("creatureSettledInPlace with no completion bloom waiting is a no-op")
    func settledInPlaceWithoutWaitingBloomIsNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: Self.goldfish.stageCount - 1,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: true
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureSettledInPlace)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("a waiting completion bloom is dropped when another tank takes the scene")
    func waitingCompletionBloomDroppedOnTankChange() async {
        var state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: Self.goldfish.stageCount - 1,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: true
        )
        state.completionBloomAwaitsPlace = true

        #expect(state.isCompletionBloomAwaitingPlace)
        // The next tank, started from the completed screen.
        state.reduce(
            tank: Self.activeTank(species: Self.goldfish, id: UUID()),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: true
        )

        #expect(!state.isCompletionBloomAwaitingPlace)
    }

    @Test("completionBloom with no tank is a no-op")
    func completionBloomNoOpWithoutTank() async {
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.completionBloom)
        // No currentTank → guarded out before touching state or effects.

        await store.finish()
    }

    // MARK: - Celebration swim profile (#2a)

    @Test("completed tank → livelier celebration swim; reduce-motion or active tank → calm idle")
    func celebrationSwimProfile() {
        var celebrating = CreatureSimulationFeature.State()
        celebrating.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        #expect(celebrating.swimParams == SwimParams.celebration(for: .fish))

        var reduceMotion = CreatureSimulationFeature.State()
        reduceMotion.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: true
        )
        #expect(
            reduceMotion.swimParams
                == SwimParams.interpolated(fraction: 1, archetype: .fish, reduceMotion: true)
        )

        var active = CreatureSimulationFeature.State()
        active.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        #expect(
            active.swimParams
                == SwimParams.interpolated(fraction: 0, archetype: .fish, reduceMotion: false)
        )
    }

    // MARK: - Celebration beat (#2b)

    @Test("celebrationBeat on a completed tank plays a gentle joyful reaction; not tracked")
    func celebrationBeatPlaysGentleReaction() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.withRandomNumberGenerator = WithRandomNumberGenerator(LCRNG(seed: 1))
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Sent directly (not via .completionBloom) so no loop is started —
        // this isolates the beat handler to a single finite reaction.
        await store.send(.celebrationBeat)
        let picked = store.state.activeReaction
        #expect(picked != nil)
        #expect(Reaction.celebrationBeats.contains(picked ?? .fart))

        await clock.advance(by: (picked ?? .wiggle).duration)
        await store.receive(\.reactionFinished)
        #expect(store.state.activeReaction == nil)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("celebrationBeat on a non-completed tank self-cancels the loop and plays nothing")
    func celebrationBeatSelfCancelsWhenNotCompleted() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.celebrationBeat)
        // Guard fails (tank not completed) → returns .cancel(id:), no
        // reaction set, nothing tracked.
        #expect(store.state.activeReaction == nil)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("celebrationBeat while a reaction is active skips the beat (doesn't fight it)")
    func celebrationBeatSkipsWhenReactionActive() async {
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: 4,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        initial.activeReaction = .wiggle
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.celebrationBeat)
        // Guard `activeReaction == nil` fails → .none; the preset reaction
        // is left untouched.
        #expect(store.state.activeReaction == .wiggle)

        await store.finish()
    }

    @Test("creatureTapped during a stage transition still opens the detail sheet")
    func creatureTappedPresentsDetailDuringStageTransition() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 1,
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

        // The transformation keeps playing under the sheet; no reaction starts.
        await store.send(.creatureTapped) {
            $0.creatureDetail = CreatureDetailFeature.State(tank: tank, stageIndex: 1)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("fry"),
                .creatureStageIndex: .int(1),
            ]
        ))])
    }

    // MARK: - .creatureLongPressed

    @Test("Long-pressing the creature starts a bubble hold until release")
    func longPressReleasesBubblesUntilLifted() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        let startedAt = Date(timeIntervalSince1970: 100)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.date.now = startedAt
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureLongPressed) {
            $0.bubbleHoldStartedAt = startedAt
        }
        await store.send(.creatureLongPressEnded) {
            $0.bubbleHoldStartedAt = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureLongPressed,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("hatchling"),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    // MARK: - Someone else showing the gestures

    /// The diving buddy's double tap always plays the spin, so the showing is the same every
    /// time, and it is not the reader's: nothing is reported.
    @Test("a demonstrated double tap plays the spin, unreported")
    func demonstratedDoubleTapSpins() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        initial.reduce(touchesLocked: true)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.demonstratedDoubleTap) {
            $0.activeReaction = .flip
        }
        await clock.advance(by: Reaction.flip.duration)
        await store.receive(\.reactionFinished) {
            $0.activeReaction = nil
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// While the creature is locked, the reader's touches do nothing and are not reported: no
    /// sheet, no reaction, no bubbles, and a press ending cannot end the demonstrated one.
    @Test("a locked creature ignores the reader's touches, unreported")
    func lockedCreatureIgnoresTheReader() async {
        let recorder = RecordingAnalyticsProvider()
        let startedAt = Date(timeIntervalSince1970: 100)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        initial.reduce(touchesLocked: true)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.date.now = startedAt
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureTapped)
        await store.send(.creatureDoubleTapped)
        await store.send(.creatureLongPressed)
        await store.send(.demonstratedLongPress) {
            $0.bubbleHoldStartedAt = startedAt
        }
        // The reader lifting a finger does not end the demonstrated press.
        await store.send(.creatureLongPressEnded)
        await store.send(.demonstratedLongPressEnded) {
            $0.bubbleHoldStartedAt = nil
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Locking lets go of a press the reader is already holding, and unlocking gives the reader
    /// the creature back.
    @Test("locking ends the reader's press; unlocking gives the touches back")
    func lockingEndsTheReadersPress() {
        var state = CreatureSimulationFeature.State()
        state.bubbleHoldStartedAt = Date(timeIntervalSince1970: 100)
        state.reduce(touchesLocked: true)
        #expect(state.bubbleHoldStartedAt == nil)
        #expect(state.touchesLocked)
        state.reduce(touchesLocked: false)
        #expect(!state.touchesLocked)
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
        // No state change because there is no creature to release bubbles.

        await store.finish()
        // The analytics modifier still observes the action: user intent is real even
        // when the action's primary effect is gated out. No tank is mounted, so
        // the species / stage properties default to "" and the index to a plain
        // 0; the keys stay present so the schema doesn't change shape between a
        // guarded tap and a real one.
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureLongPressed,
            properties: [
                .tankId: .string(""),
                .speciesId: .string(""),
                .creatureStage: .string(""),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    // MARK: - .creatureNameTapped

    @Test("creatureNameTapped (the completed header's name) presents the creature detail sheet")
    func nameTapPresentsDetail() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 2, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureNameTapped) {
            // Pass the canonical stage index so the sheet's sprite matches the scene.
            $0.creatureDetail = CreatureDetailFeature.State(tank: tank, stageIndex: 2)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureNameTapped,
            properties: [
                .tankId: .string(Self.tankID.uuidString),
                .speciesId: .string("goldfish"),
                .creatureStage: .string("juvenile"),
                .creatureStageIndex: .int(2),
            ]
        ))])
    }

    @Test("creatureNameTapped without a tank is a guarded no-op")
    func nameTapWithoutTankNoOps() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureNameTapped)
        // No state change - the button only renders on the completed screen, but
        // the guard holds anyway so a stray action mid-transition can't crash.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(
            id: .tankCreatureNameTapped,
            properties: [
                .tankId: .string(""),
                .speciesId: .string(""),
                .creatureStage: .string(""),
                .creatureStageIndex: .int(0),
            ]
        ))])
    }

    @Test("CreatureDetail delegate .dismissed clears the presented sheet state")
    func detailDismissClearsSheet() async {
        let tank = Self.activeTank(species: Self.goldfish)
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: tank,
            growthSegment: 0, stepsSegment: 0,
            journey: Self.freshwaterDrift, reduceMotion: false
        )
        initial.creatureDetail = CreatureDetailFeature.State(tank: tank, stageIndex: 0)
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        // The .ifLet operator auto-dispatches a follow-up `.dismiss` action
        // when state.creatureDetail goes nil. Same pragmatic concession as
        // SettingsFeatureTests's `feedbackDismissedClearsSheet`.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.creatureDetail(.presented(.delegate(.dismissed)))) {
            $0.creatureDetail = nil
        }
    }

    // MARK: - creature vertical centring

    @Test("the offset is the scene's center minus the band's, once both are known")
    func offsetIsDerivedFromBothRects() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // One rect alone is not enough. Acting on it would fling the creature to
        // the top or bottom of the scene for a frame until the other landed.
        await store.send(.sceneMidYChanged(426)) {
            $0.sceneMidY = 426
        }
        await store.send(.bandCenterChanged(357)) {
            $0.bandCenterY = 357
            // A band ABOVE scene centre (a smaller global y, since SwiftUI's y
            // grows downward) becomes a positive, upward SpriteKit offset.
            $0.creatureVerticalOffset = 69
        }

        // Either edge moving re-derives it - the top row grows a line when a long
        // name forces the pill grid, and the band's centre moves with it.
        await store.send(.bandCenterChanged(370)) {
            $0.bandCenterY = 370
            $0.creatureVerticalOffset = 56
        }
        await store.send(.sceneMidYChanged(400)) {
            $0.sceneMidY = 400
            $0.creatureVerticalOffset = 30
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// On a folded iPhone Duo the tab bar stands in a column beside the steps panel, so the
    /// creature rests over the panel's middle rather than the scene's: the panel's centre less
    /// the scene's, once both are known and there is a band; none on the completed screen.
    @Test("the creature rests over the steps panel's middle, not the scene's")
    func horizontalOffsetFollowsThePanel() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The panel alone, or the scene alone, moves nothing.
        await store.send(.panelCenterXChanged(194)) {
            $0.panelCenterX = 194
        }
        await store.send(.sceneMidXChanged(233)) {
            $0.sceneMidX = 233
        }
        // Once there is a band to rest in, the creature moves over the panel: left of the
        // scene's centre is a negative SpriteKit offset.
        await store.send(.bandCenterChanged(357)) {
            $0.bandCenterY = 357
            $0.creatureHorizontalOffset = -39
        }
        #expect(store.state.creatureRestingCenterX == 194)

        // Unfolded, the panel spans the screen and the two centres meet.
        await store.send(.panelCenterXChanged(233)) {
            $0.panelCenterX = 233
            $0.creatureHorizontalOffset = 0
        }

        // The completed screen wants the scene's centre.
        await store.send(.panelCenterXChanged(194)) {
            $0.panelCenterX = 194
            $0.creatureHorizontalOffset = -39
        }
        await store.send(.bandCenterChanged(nil)) {
            $0.bandCenterY = nil
            $0.creatureHorizontalOffset = 0
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The scene's sizing of the creature is stored as reported, for the tank to place the
    /// diving buddy's line under it; nothing else moves and nothing is tracked.
    @Test("the creature's drawn height is stored as the scene reports it")
    func creatureDisplayHeightIsStored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.creatureDisplayHeightChanged(180)) {
            $0.creatureDisplayHeight = 180
        }
        // Its width too, for the buddy's line beside it on a wide tank.
        await store.send(.creatureDisplayWidthChanged(120)) {
            $0.creatureDisplayWidth = 120
        }
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("no band means scene centre - the completed screen's framing")
    func nilBandCentresTheCreature() async {
        var initial = CreatureSimulationFeature.State()
        initial.sceneMidY = 426
        initial.bandCenterY = 357
        initial.creatureVerticalOffset = 69
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.bandCenterChanged(nil)) {
            $0.bandCenterY = nil
            $0.creatureVerticalOffset = 0
        }
    }

    @Test("a scene rect alone leaves the creature centred, not flung")
    func sceneRectAloneIsInert() async {
        let store = TestStore(initialState: CreatureSimulationFeature.State()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.sceneMidYChanged(426)) {
            $0.sceneMidY = 426
            // Still 0: without a band there is nothing to centre against.
        }
    }

    // MARK: - A transformation raised while nobody can see it

    /// State with a tank mounted and the scene off screen - the phone in a
    /// pocket, or the user on another tab.
    private func offScreenState(growthSegment: Int = 1) -> CreatureSimulationFeature.State {
        var state = CreatureSimulationFeature.State()
        state.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: growthSegment,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: false
        )
        state.reduce(visible: false)
        return state
    }

    @Test("a stage advance raised off screen parks instead of spending its window")
    func stageAdvanceParksWhileOffScreen() async {
        // A HealthKit step delivery can land a growth segment with the app
        // backgrounded. Left to a plain timer the whole window would elapse
        // against a screen nobody is looking at, and the transformation would be
        // gone by the time the user next opened the tank.
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: offScreenState()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let stage = Self.fishStages[1]   // fry
        await store.send(.stageAdvanced(stage: stage, index: 1)) {
            $0.activeStageTransition = StageTransition(stage: stage, index: 1)
            $0.stageTransitionAwaitingVisibility = true
        }

        // Nothing is counting down: time can pass well past the window and the
        // transformation is still held, waiting to be watched.
        await clock.advance(by: StageTransition.duration * 4)
        #expect(store.state.activeStageTransition != nil)
        #expect(store.state.hasParkedStageTransition)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("coming back on screen starts the parked window, which then clears normally")
    func parkedTransformationResumesOnReturn() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = offScreenState()
        let stage = Self.fishStages[1]
        initial.activeStageTransition = StageTransition(stage: stage, index: 1)
        initial.stageTransitionAwaitingVisibility = true

        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stageTransitionResumed) {
            $0.stageTransitionAwaitingVisibility = false
        }
        // Held right up to the window's end, so the whole transformation plays.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.stageTransitionFinished) {
            $0.activeStageTransition = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("resuming with nothing parked is a no-op")
    func resumeWithNothingParkedDoesNothing() async {
        // The parent gates on `hasParkedStageTransition`, but returning to the
        // tank is frequent enough that the reducer guards it too.
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: offScreenState()) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stageTransitionResumed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("an on-screen advance is unaffected - it still counts down immediately")
    func visibleAdvanceIsUnchanged() async {
        // The ordinary case must not have grown a hop through the parked path.
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = offScreenState()
        initial.reduce(visible: true)

        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let stage = Self.fishStages[1]
        await store.send(.stageAdvanced(stage: stage, index: 1)) {
            $0.activeStageTransition = StageTransition(stage: stage, index: 1)
        }
        #expect(store.state.hasParkedStageTransition == false)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.stageTransitionFinished) {
            $0.activeStageTransition = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("a completion bloom raised off screen parks too")
    func completionBloomParksWhileOffScreen() async {
        // The steps bar landing second completes the tank with no fresh stage
        // advance, so the bloom is the only celebration there is - and a
        // HealthKit step delivery lands it with the app backgrounded.
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.completedTank(species: Self.goldfish),
            growthSegment: Self.goldfish.stageCount - 1,
            stepsSegment: 5,
            journey: Self.freshwaterDrift,
            reduceMotion: true          // suppresses the celebration-beat loop
        )
        initial.reduce(visible: false)

        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let terminalIndex = max(0, Self.goldfish.stageCount - 1)
        let terminal = Self.goldfish.growthStage(at: terminalIndex)
        await store.send(.completionBloom) {
            $0.completionBloomAwaitsPlace = true
        }
        await store.send(.creatureSettledInPlace) {
            $0.completionBloomAwaitsPlace = false
            $0.activeStageTransition = StageTransition(stage: terminal, index: terminalIndex)
            $0.stageTransitionAwaitingVisibility = true
        }
        await clock.advance(by: StageTransition.duration * 4)
        #expect(store.state.hasParkedStageTransition)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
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
        id: "giant-squid",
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
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// Bundled freshwater-drift journey shape, hand-rolled so this test
    /// target doesn't need to import `AppDependencies` (which would pull
    /// in HealthKit and other heavy framework deps just to read a constant
    /// journey catalog). Field shape matches `BundledJourneyRepository`'s
    /// freshwater-drift exactly.
    fileprivate static let freshwaterDrift = Journey(
        id: "freshwater-drift",
        theme: .freshwater,
        keyframes: (0...5).map { segment in
            Keyframe(
                segment: segment,
                gradientColorIDs: [
                    "Theme.Freshwater.Stop1",
                    "Theme.Freshwater.Stop2",
                    "Theme.Freshwater.Stop3",
                    "Theme.Freshwater.Stop4",
                ],
                hueShiftDegrees: Double(segment) * 8.0,
                particleConfig: ParticleConfig(kind: .bubbles)
            )
        },
        segmentsPerBar: 5,
        displayNameKey: "Journey.FreshwaterDrift.Name",
        descriptionKey: "Journey.FreshwaterDrift.Description"
    )

    fileprivate static let tankID = UUID(uuidString: "11111111-0000-0000-0000-000000000001")!

    fileprivate static func activeTank(species: Species, id: UUID = tankID) -> Tank {
        Tank(
            id: id,
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: "freshwater-drift",
            // n stages → n-1 growth segments (mirrors TankFeature.beginNewTank).
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            decorPlacements: [],
            completedAt: nil
        )
    }

    /// Same tank, marked completed — drives the celebration swim profile
    /// and the periodic celebration beat.
    fileprivate static func completedTank(species: Species) -> Tank {
        var tank = activeTank(species: species)
        tank.completedAt = Date(timeIntervalSinceReferenceDate: 86_400)
        return tank
    }
}

// MARK: - .dailyWalkMet

extension CreatureSimulationFeatureTests {

    /// The goal's cheer is always the loop, never a random pick: the one reaction the user did
    /// not start has to read as the goal's rather than as a tap somebody forgot making. It
    /// reuses the reaction lifecycle, so it clears the same way a tap does - and is not
    /// reported from here, since the tank that sends it reports the cheer.
    @Test("dailyWalkMet plays the loop, sleeps its duration and clears via reactionFinished, tracking nothing")
    func dailyWalkMetPlaysTheLoop() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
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

        await store.send(.dailyWalkMet) {
            $0.activeReaction = .loop
        }
        await clock.advance(by: Reaction.loop.duration)
        await store.receive(\.reactionFinished) {
            $0.activeReaction = nil
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Unprompted motion, so Reduce Motion drops it - the line under the steps bar turning to
    /// "Goal met" carries the same news - and like a tap it never interrupts something already
    /// playing.
    @Test(
        "dailyWalkMet does nothing under Reduce Motion, mid-reaction or mid-transformation",
        arguments: ["reduceMotion", "reaction", "transformation"]
    )
    func dailyWalkMetStandsAside(blocker: String) async {
        var initial = CreatureSimulationFeature.State()
        initial.reduce(
            tank: Self.activeTank(species: Self.goldfish),
            growthSegment: 0,
            stepsSegment: 0,
            journey: Self.freshwaterDrift,
            reduceMotion: blocker == "reduceMotion"
        )
        if blocker == "reaction" { initial.activeReaction = .bob }
        if blocker == "transformation" {
            initial.activeStageTransition = StageTransition(
                stage: Self.goldfish.growthStage(at: 1),
                index: 1
            )
        }
        let store = TestStore(initialState: initial) {
            CreatureSimulationFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.dailyWalkMet)
        await store.finish()
    }
}
