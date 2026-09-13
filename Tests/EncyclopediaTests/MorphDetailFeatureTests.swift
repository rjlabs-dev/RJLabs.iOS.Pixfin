import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Encyclopedia

/// Covers the colour-morph entry's one action - putting this variety on the
/// creature in the running tank - and the four-state rule that decides whether
/// it is offered at all.
///
/// The screen reads the active tank live rather than taking a flag at push
/// time, so these tests seed `@Shared(.currentTank)` directly. That is also the
/// only way to prove the guard is a rule rather than a style: the CTA is
/// removed in three of the four states, but a tank can be seated, completed or
/// replaced between the render that drew it and the tap that reaches here.
@MainActor
struct MorphDetailFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static let betta = Species(
        id: "betta",
        theme: .freshwater,
        scientificName: "Betta splendens",
        conservationStatus: .vulnerable,
        growthStages: [GrowthStage(id: "mature", nameKey: "GrowthStage.Mature")],
        symbolPlaceholder: "fish.fill"
    )

    private static let shubunkin = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

    private static func tank(
        species: Species = goldfish,
        variantID: String? = nil,
        completedAt: Date? = nil
    ) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie",
            completedAt: completedAt,
            variantID: variantID
        )
    }

    private static func tank(for shape: TankShape) -> Tank? {
        switch shape {
        case .none:         return nil
        case .completed:    return tank(completedAt: Date(timeIntervalSince1970: 86_400))
        case .otherSpecies: return tank(species: betta)
        case .worn:         return tank(variantID: "shubunkin")
        case .wearable:     return tank()
        }
    }

    /// Every store gets file storage of its own, so the tank it seeds is one no other
    /// test can see or overwrite.
    ///
    /// Without it `@Shared(.currentTank)` is a single slice for every case of a
    /// parameterized test, and the cases run in parallel. The shape tests failed that
    /// way: every case recorded the same `wear_state` - a different one on each run -
    /// so only the case whose shape happened to match passed.
    private static func makeStore(
        currentTank: Tank?,
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<MorphDetailFeature> {
        withDependencies {
            $0.defaultFileStorage = .inMemory
        } operation: {
            let initial = MorphDetailFeature.State(species: goldfish, variant: shubunkin)
            initial.$currentTank.withLock { $0 = currentTank }
            return TestStore(initialState: initial) {
                MorphDetailFeature()
            } withDependencies: {
                $0.analyticsService = AnalyticsServiceImpl(providers: recorder.map { [$0] } ?? [])
            }
        }
    }

    // MARK: - The wear-state rule

    /// One state, mutated in place: every `MorphDetailFeature.State` reads the
    /// *same* shared slice, so separately-seeded states would all see the last
    /// write and the test would pass only by statement order.
    @Test("wearState across the four tank shapes")
    func wearStateTruthTable() {
        let state = MorphDetailFeature.State(species: Self.goldfish, variant: Self.shubunkin)

        state.$currentTank.withLock { $0 = nil }
        #expect(state.wearState == .noTank)

        // A completed tank freezes its morph at archival, so it takes no more
        // colours - the same answer as no tank at all, and the copy says so.
        state.$currentTank.withLock {
            $0 = Self.tank(completedAt: Date(timeIntervalSince1970: 86_400))
        }
        #expect(state.wearState == .noTank)

        // Mid-tank abandonment is forbidden, so a tank of another species is a
        // refusal with a different reason and a different sentence.
        state.$currentTank.withLock { $0 = Self.tank(species: Self.betta) }
        #expect(state.wearState == .otherSpecies)

        state.$currentTank.withLock { $0 = Self.tank(variantID: "shubunkin") }
        #expect(state.wearState == .worn)

        // Wearing a *different* morph is still wearable: $0.99 buys one morph,
        // so switching to another is exactly what the sheet is for.
        state.$currentTank.withLock { $0 = Self.tank(variantID: "tancho") }
        #expect(state.wearState == .wearable)

        state.$currentTank.withLock { $0 = Self.tank() }
        #expect(state.wearState == .wearable)
        #expect(state.canWear)
    }

    // MARK: - Screen attribution

    /// Without a screen of its own, `$screen_name` read `species_detail` for the
    /// whole time somebody spent reading a variety, and every event fired here
    /// was attributed to the entry that pushed it - the same gap the species
    /// entry itself had against `gallery`.
    ///
    /// `wear_state` is asserted in every shape because it is what makes
    /// `encyclopedia_wear_morph_tapped` divisible. The CTA exists in exactly one
    /// of the four, so pooling the other three into the denominator understates
    /// the conversion rate by however many people read a variety between tanks.
    @Test("onLoad announces the screen and reports the view with the wear state it was in",
          arguments: TankShape.allCases)
    func onLoadAnnouncesScreenAndView(shape: TankShape) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.tank(for: shape), recorder: recorder)

        await store.send(.onLoad)

        await store.finish()
        // Screen first: reversed, PostHog stamps the view event with the entry
        // that pushed this screen rather than with the screen itself.
        #expect(await recorder.commands == [
            .screen(.morphDetail),
            .track(.init(
                id: .morphDetailViewed,
                properties: [
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                    .variantId: .string("shubunkin"),
                    .wearState: .string(shape.expectedWearState),
                ]
            )),
        ])
    }

    /// The reveal half. A pop, a sheet dismissal or a tab return puts this entry back
    /// on screen, and the stack announces the screen for it - so this reports the
    /// impression and nothing else.
    ///
    /// It matters because `morph_detail_viewed` is the denominator for
    /// `encyclopedia_wear_morph_tapped`. While this action did not exist, a device log
    /// showed two `screen(morph_detail)` against one impression, which reads the
    /// browse-to-wear rate high by however many entries are read across a tab switch.
    ///
    /// Every shape again, because the state is re-read rather than replayed: a tank can
    /// start, finish or change species while the user is away, so the same entry can
    /// legitimately report a different `wear_state` on the way back.
    @Test("screenReappeared re-reports the view and announces no screen of its own",
          arguments: TankShape.allCases)
    func screenReappearedReportsViewOnly(shape: TankShape) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.tank(for: shape), recorder: recorder)

        await store.send(.screenReappeared)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .morphDetailViewed,
                properties: [
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                    .variantId: .string("shubunkin"),
                    .wearState: .string(shape.expectedWearState),
                ]
            )),
        ])
    }

    // MARK: - The CTA

    @Test("wearTapped on a running tank of this species delegates upward and tracks it")
    func wearTappedDelegatesAndTracks() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.tank(), recorder: recorder)

        await store.send(.wearTapped)
        await store.receive(\.delegate.wearRequested)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .encyclopediaWearMorphTapped,
                properties: [
                    // Constant, because nothing else emits this event - and carried
                    // for exactly that reason. This is the denominator the encyclopedia
                    // surface's downstream `morph_offer_opened` is read against, and a
                    // rate whose numerator names its surface while its denominator does
                    // not is only computable by someone who knows which file emits what.
                    .morphEntryPoint: .string("encyclopedia"),
                    .speciesId: .string("goldfish"),
                    .theme:     .string("freshwater"),
                    .variantId: .string("shubunkin"),
                ]
            )),
        ])
    }

    /// The button is removed in these three, but the tank can change between the
    /// render that drew it and the tap that gets here - a wrist log completing
    /// it, a background step delivery, a CloudKit restore seating another
    /// species - so the rule is enforced in the reducer too. A tap that did
    /// nothing must not be counted as a conversion either.
    @Test("wearTapped is a silent no-op in every other state, and reports nothing",
          arguments: TankShape.allCases.filter { $0 != .wearable })
    func wearTappedIsNoOpUnlessWearable(shape: TankShape) async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(currentTank: Self.tank(for: shape), recorder: recorder)

        await store.send(.wearTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - Prose fallback

    /// A morph's own two paragraphs where they have been written, and the offer
    /// sheet's one-line blurb where they have not - never a raw key on screen.
    ///
    /// The probe is an existence check against `SharedUI`'s bundle, so this
    /// asserts the *real* catalog rather than a fixture: prose landing for a
    /// morph flips it on its own, with no code change. That is not
    /// hypothetical - `tuxedo` was asserted on the fallback side of this test
    /// until its description was written, and it moved without the mechanism
    /// being touched.
    ///
    /// Deliberately **not** an assertion that every shipped morph has prose.
    /// The whole point of the fallback is that a description can land per morph
    /// rather than all at once, the same way the art does, so a completeness
    /// check here would forbid the state the fallback exists to serve.
    @Test("the prose key resolves a description where one exists, and the blurb where none does")
    func proseKeyFallsBackToBlurb() {
        #expect(
            CreatureVariant(id: "shubunkin", speciesID: "goldfish").encyclopediaProseKey
                == "Morph.shubunkin.Description"
        )
        // A morph that does not exist at all takes the same branch as one whose
        // prose is still outstanding, which is what keeps a typo rendering a
        // sentence rather than a key.
        #expect(
            CreatureVariant(id: "not-a-morph", speciesID: "goldfish").encyclopediaProseKey
                == "Morph.not-a-morph.Blurb"
        )
    }

    /// The tank shapes the entry has to tell apart.
    ///
    /// Nested rather than file-scope, which is what `EncyclopediaSpeciesDetailSnapshotTests`
    /// already does with `SampleSpecies`: a `@Test(arguments:)` attribute resolves a type
    /// nested in its own suite perfectly well, even one declared below the test that names
    /// it. At file scope it had to be `private`, which made every test taking one as a
    /// parameter illegal at `internal` - the compiler's own suggestion is to demote the
    /// tests to `fileprivate`, but scoping the type under the suite fixes the same thing
    /// without putting a name this generic in the target's namespace.
    enum TankShape: Sendable, CaseIterable {
        /// No tank at all.
        case none
        /// A finished tank, which freezes its morph at archival and so takes no more
        /// colours - the same answer as no tank, and the copy says so.
        case completed
        /// A tank of some other species. Mid-tank abandonment is forbidden, so this
        /// is a refusal with its own reason and its own sentence.
        case otherSpecies
        /// The creature is already wearing this very variety.
        case worn
        /// A running tank of this species, wearing something else or nothing.
        case wearable

        var expectedWearState: String {
            switch self {
            case .none, .completed: return "no_tank"
            case .otherSpecies:     return "other_species"
            case .worn:             return "worn"
            case .wearable:         return "wearable"
            }
        }
    }
}
