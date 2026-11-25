import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Morph
import SharedUI
import Sharing
import Testing
#if canImport(UIKit)
import UIKit
#endif

@testable import CreatureDetail

@MainActor
struct CreatureDetailFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    private static func makeTank(name: String = "Goldie") -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: name
        )
    }

    /// Builds an isolated `Shared<Tank?>` backed by a fresh in-memory key so
    /// tests don't see each other's writes (the `.currentTank` default is
    /// process-global in DEBUG).
    private static func isolatedSharedTank(_ value: Tank? = nil) -> Shared<Tank?> {
        Shared(wrappedValue: value, .inMemory("test-currentTank-\(UUID().uuidString)"))
    }

    @Test("closeTapped with unchanged draft → emits delegate(.dismissed) and writes nothing")
    func closeWithoutRenameEmitsDelegate() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        // Same tank object stored — no write performed.
        #expect(shared.wrappedValue?.companionName == "Goldie")
    }

    @Test("binding draftName → mutates state; does not write back yet")
    func draftBindingMutatesStateOnly() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }

        // Typing in the TextField writes through BindingReducer; the shared
        // tank stays untouched until commit (closeTapped).
        await store.send(.binding(.set(\.draftName, "Bubbles"))) {
            $0.draftName = "Bubbles"
        }
        #expect(shared.wrappedValue?.companionName == "Goldie")
    }

    @Test("a rename longer than the limit is clamped as it is typed (or pasted)")
    func draftBindingClampsOverlongName() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        let tooLong = String(repeating: "b", count: Tank.companionNameMaxLength + 20)

        // Two transactions, and the test is written to prove it. The over-long
        // value lands in state first; the shortening arrives as a separate
        // action a turn later. Collapsing these into one inline clamp is what
        // shipped broken - it mutates the value underneath the `TextField`'s own
        // setter, leaving the field holding text the state had already dropped.
        // If someone "simplifies" this back, `receive` here stops matching.
        await store.send(.binding(.set(\.draftName, tooLong))) {
            $0.draftName = tooLong
        }
        await store.receive(\.enforceNameLimit) {
            $0.draftName = String(repeating: "b", count: Tank.companionNameMaxLength)
        }
        #expect(store.state.draftName.count == Tank.companionNameMaxLength)
    }

    @Test("a newline is stripped, because the wrapping field's return key inserts one")
    func draftBindingStripsNewlines() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }

        await store.send(.binding(.set(\.draftName, "Bub\nbles"))) {
            $0.draftName = "Bub\nbles"
        }
        await store.receive(\.enforceNameLimit) {
            $0.draftName = "Bubbles"
        }
    }

    @Test("closeTapped clamps too, so a paste committed before the shortening lands is bounded")
    func closeCommitsClampedRename() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let clamped = String(repeating: "b", count: Tank.companionNameMaxLength)

        // Seeded over-long rather than typed, which is the point: the binding
        // path's shortening lands a turn later, so a paste followed straight
        // away by the X commits with the draft still over the cap. Seeding it
        // reproduces that window exactly, and without an in-flight effect racing
        // the delegate for receive order.
        var initial = CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        initial.draftName = clamped + "overflow"
        let store = TestStore(initialState: initial) {
            CreatureDetailFeature()
        }

        await store.send(.closeTapped) {
            $0.$sharedTank.withLock { $0?.companionName = clamped }
        }
        await store.receive(\.delegate.dismissed)

        #expect(shared.wrappedValue?.companionName == clamped)
    }

    @Test("the limit counts Characters, so an emoji costs one - not its UTF-8 bytes")
    func draftLimitCountsGraphemeClusters() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        // A family emoji is 11 UTF-16 units and 25 UTF-8 bytes, but one Character
        // on screen. 32 of them are 32 Characters and must survive intact - a
        // limit written against `utf8.count` or `utf16.count` fails right here.
        let emoji = String(
            repeating: "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}",
            count: Tank.companionNameMaxLength
        )
        #expect(emoji.count == Tank.companionNameMaxLength)

        // Exactly at the cap in Characters, so nothing is dispatched - a limit
        // written against `utf8.count` would dispatch here and cut it to pieces.
        await store.send(.binding(.set(\.draftName, emoji))) {
            $0.draftName = emoji
        }
    }

    @Test("closeTapped with renamed draft → commits trimmed name to sharedTank, then dismisses")
    func closeCommitsRename() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        await store.send(.binding(.set(\.draftName, "  Bubbles  "))) {
            $0.draftName = "  Bubbles  "
        }
        await store.send(.closeTapped) {
            // Trimmed and written through to the shared tank.
            $0.$sharedTank.withLock { $0?.companionName = "Bubbles" }
        }
        await store.receive(\.delegate.dismissed)

        // Mirrored to the external Shared handle the test holds.
        #expect(shared.wrappedValue?.companionName == "Bubbles")
    }

    @Test("closeTapped with empty/whitespace draft → does not blank out the existing name")
    func closeWithEmptyDraftDoesNotBlankName() async {
        let tank = Self.makeTank()
        let shared = Self.isolatedSharedTank(tank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: tank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        await store.send(.binding(.set(\.draftName, "   "))) {
            $0.draftName = "   "
        }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        // The user's existing name is preserved — an all-whitespace draft
        // reads as "I changed my mind," not "wipe it out."
        #expect(shared.wrappedValue?.companionName == "Goldie")
    }

    // MARK: - Derived stat values

    @Test("stepsSoFar = lifetimeSteps − tank.tankStartStepsSnapshot")
    func stepsSoFarComputesDelta() {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 12_500,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie"
        )
        let state = CreatureDetailFeature.State(
            tank: tank,
            lifetimeSteps: Shared(wrappedValue: 38_900, .inMemory("test-steps-\(UUID().uuidString)"))
        )
        #expect(state.stepsSoFar == 26_400)
    }

    @Test("stepsSoFar clamps to 0 when the snapshot exceeds the live lifetime counter")
    func stepsSoFarClampsToZero() {
        // Pathological but possible: a HealthKit reset (or a corrupted
        // snapshot from an older build) leaves the snapshot above the
        // current lifetime read. We render `0`, not a negative number.
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 50_000,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie"
        )
        let state = CreatureDetailFeature.State(
            tank: tank,
            lifetimeSteps: Shared(wrappedValue: 10_000, .inMemory("test-steps-\(UUID().uuidString)"))
        )
        #expect(state.stepsSoFar == 0)
    }

    @Test("daysOnTank counts calendar-day transitions, starting at Day 1")
    func daysOnTankAcrossCalendarBoundaries() {
        let cal = Calendar.current

        // Day-of-start anchor: 2026-01-15 09:00 local.
        let start = cal.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 9))!
        let tank = Tank(
            startedAt: start,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie"
        )
        let state = CreatureDetailFeature.State(tank: tank)

        // Same calendar day → Day 1 (a brand-new tank reads "Day 1," not 0).
        let sameDayLater = cal.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 22))!
        #expect(state.daysOnTank(now: sameDayLater) == 1)

        // Next calendar day → Day 2.
        let nextDay = cal.date(from: DateComponents(year: 2026, month: 1, day: 16, hour: 7))!
        #expect(state.daysOnTank(now: nextDay) == 2)

        // 10 calendar days later → Day 11.
        let tenDaysLater = cal.date(from: DateComponents(year: 2026, month: 1, day: 25, hour: 12))!
        #expect(state.daysOnTank(now: tenDaysLater) == 11)
    }

    @Test("daysOnTank clamps to ≥ 1 when `now` precedes `startedAt`")
    func daysOnTankClampsToOneForPastNow() {
        // Defensive: a device clock that ran backward shouldn't render
        // "Day -3" or "Day 0." Day 1 is the floor.
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2026, month: 1, day: 15))!
        let tank = Tank(
            startedAt: start,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie"
        )
        let state = CreatureDetailFeature.State(tank: tank)
        let beforeStart = cal.date(from: DateComponents(year: 2026, month: 1, day: 10))!
        #expect(state.daysOnTank(now: beforeStart) == 1)
    }

    // MARK: - Mismatched-tank guard

    @Test("closeTapped guards against a different live tank — never renames a non-matching tank")
    func closeDoesNotRenameMismatchedTank() async {
        // Sheet was opened while tank A was live; by close time the live
        // tank is a different one. Defensive: don't rename the wrong tank.
        let snapshotTank = Self.makeTank(name: "Goldie")
        let differentLiveTank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 2,
            companionSpecies: Self.species,
            companionName: "Splash"
        )
        let shared = Self.isolatedSharedTank(differentLiveTank)
        let store = TestStore(
            initialState: CreatureDetailFeature.State(tank: snapshotTank, sharedTank: shared)
        ) {
            CreatureDetailFeature()
        }
        await store.send(.binding(.set(\.draftName, "Bubbles"))) {
            $0.draftName = "Bubbles"
        }
        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        // Different live tank — its name is unchanged.
        #expect(shared.wrappedValue?.companionName == "Splash")
    }

    // MARK: - Colour row

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static let goldfishMorphs = [
        CreatureVariant(id: "shubunkin", speciesID: "goldfish"),
        CreatureVariant(id: "sarasa", speciesID: "goldfish"),
    ]
    private static let morphTankID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    private static func morphTank(variantID: String? = nil, completedAt: Date? = nil) -> Tank {
        Tank(
            id: morphTankID,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 2,
            companionSpecies: goldfish,
            companionName: "Goldie",
            completedAt: completedAt,
            variantID: variantID
        )
    }

    private struct StubVariantRepository: VariantRepository {
        var variants: [CreatureVariant]
        func allVariants() -> [CreatureVariant] { variants }
        func variants(forSpeciesID id: String) -> [CreatureVariant] {
            variants.filter { $0.speciesID == id }
        }
    }

    /// A store whose morphs are already resolved, as `.onLoad` leaves them.
    private static func morphStore(
        tank: Tank,
        shared: Shared<Tank?>,
        entitlement: Entitlement = .notSubscribed,
        recorder: RecordingAnalyticsProvider,
        configure: (inout CreatureDetailFeature.State) -> Void = { _ in }
    ) -> TestStoreOf<CreatureDetailFeature> {
        var state = CreatureDetailFeature.State(
            tank: tank,
            sharedTank: shared,
            entitlement: Shared(value: entitlement)
        )
        state.availableMorphs = goldfishMorphs
        configure(&state)
        return TestStore(initialState: state) {
            CreatureDetailFeature()
        } withDependencies: {
            $0.variantRepository = StubVariantRepository(variants: goldfishMorphs)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    @Test("onLoad resolves the species' morphs, which puts the colour row on a running tank")
    func onLoadResolvesMorphs() async {
        let tank = Self.morphTank()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: Self.isolatedSharedTank(tank), recorder: recorder) {
            $0.availableMorphs = []
        }
        #expect(!store.state.showsMorphRow)

        await store.send(.onLoad) {
            $0.availableMorphs = Self.goldfishMorphs
        }
        #expect(store.state.showsMorphRow)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("the colour row opens the morph sheet on the morph the creature wears")
    func morphRowOpensTheSheet() async {
        let tank = Self.morphTank(variantID: "sarasa")
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: Self.isolatedSharedTank(tank), recorder: recorder)

        await store.send(.morphRowTapped) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                selecting: "sarasa",
                entitlement: $0.$entitlement
            )
        }
        #expect(store.state.morphSheet?.variant?.id == "sarasa")
        #expect(store.state.morphSheet?.includesCanonical == true)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A morph is changeable until the tank completes and frozen after, so a
    /// completed tank's sheet has no row, and a stray tap opens nothing.
    @Test("a completed tank has no colour row")
    func completedTankHasNoMorphRow() async {
        let tank = Self.morphTank(completedAt: Date(timeIntervalSince1970: 1_000))
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: Self.isolatedSharedTank(tank), recorder: recorder)

        #expect(!store.state.showsMorphRow)
        await store.send(.morphRowTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("applying writes the morph to the live tank, redraws the sheet and reports it")
    func applyWritesToTheLiveTank() async {
        let tank = Self.morphTank()
        let shared = Self.isolatedSharedTank(tank)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: shared, recorder: recorder)

        await store.send(.morphRowTapped) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                entitlement: $0.$entitlement
            )
        }
        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa"))))) {
            $0.morphSheet = nil
            $0.variantID = "sarasa"
            $0.$sharedTank.withLock { $0?.variantID = "sarasa" }
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .morphApplied,
                properties: [
                    .tankId:          .string(Self.morphTankID.uuidString),
                    .speciesId:       .string("goldfish"),
                    .tankOrdinal:     .int(2),
                    .morphEntryPoint: .string("creature_detail"),
                    .isPremium:       .bool(false),
                    .variantId:       .string("sarasa"),
                ]
            )),
        ])
    }

    /// The way back off a morph names the morph that came off, under its own id.
    @Test("taking a morph off leaves the creature canonical and reports the revert")
    func revertReportsTheOutgoingMorph() async {
        let tank = Self.morphTank(variantID: "sarasa")
        let shared = Self.isolatedSharedTank(tank)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: shared, entitlement: .lifetime, recorder: recorder) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                selecting: "sarasa",
                entitlement: $0.$entitlement
            )
        }

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: nil))))) {
            $0.morphSheet = nil
            $0.variantID = nil
            $0.$sharedTank.withLock { $0?.variantID = nil }
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .morphReverted,
                properties: [
                    .tankId:          .string(Self.morphTankID.uuidString),
                    .speciesId:       .string("goldfish"),
                    .tankOrdinal:     .int(2),
                    .morphEntryPoint: .string("creature_detail"),
                    .isPremium:       .bool(true),
                    .variantId:       .string("sarasa"),
                ]
            )),
        ])
    }

    /// The tank may complete, or another surface start a new one, while the
    /// sheet is open: the colour lands only on the same running tank.
    @Test("an apply over a tank that has since completed writes and reports nothing")
    func applyRefusedOnceTheLiveTankCompleted() async {
        let tank = Self.morphTank()
        let shared = Self.isolatedSharedTank(Self.morphTank(completedAt: Date(timeIntervalSince1970: 1_000)))
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: shared, recorder: recorder) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                entitlement: $0.$entitlement
            )
        }

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa"))))) {
            $0.morphSheet = nil
        }

        await store.finish()
        #expect(shared.wrappedValue?.variantID == nil)
        #expect(await recorder.commands == [])
    }

    @Test("an apply never lands on a different tank")
    func applyRefusedOnAnotherTank() async {
        let tank = Self.morphTank()
        let other = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 3,
            companionSpecies: Self.goldfish,
            companionName: "Splash"
        )
        let shared = Self.isolatedSharedTank(other)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: shared, recorder: recorder) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                entitlement: $0.$entitlement
            )
        }

        await store.send(.morphSheet(.presented(.delegate(.applied(variantID: "sarasa"))))) {
            $0.morphSheet = nil
        }

        await store.finish()
        #expect(shared.wrappedValue?.variantID == nil)
        #expect(await recorder.commands == [])
    }

    @Test("dismissing the morph sheet closes it and changes nothing")
    func dismissClosesTheSheet() async {
        let tank = Self.morphTank()
        let shared = Self.isolatedSharedTank(tank)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.morphStore(tank: tank, shared: shared, recorder: recorder) {
            $0.morphSheet = MorphFeature.State(
                species: Self.goldfish,
                variants: Self.goldfishMorphs,
                entryPoint: .creatureDetail,
                entitlement: $0.$entitlement
            )
        }

        await store.send(.morphSheet(.presented(.delegate(.dismissed)))) {
            $0.morphSheet = nil
        }

        await store.finish()
        #expect(shared.wrappedValue?.variantID == nil)
        #expect(await recorder.commands == [])
    }
}

// MARK: - Memories

extension CreatureDetailFeatureTests {

    private static let memoryTankID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    private static func memoryTank(completedAt: Date? = nil) -> Tank {
        Tank(
            id: memoryTankID,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    /// Every memory has a photo: `900 + id` unless one is given.
    private static func memory(
        _ id: Int, tank: UUID = memoryTankID, stage: Int, caption: String? = nil, photo: Int? = nil
    ) -> TankMemory {
        TankMemory(
            id: UUID(id), tankID: tank, stageIndex: stage,
            createdAt: Date(timeIntervalSince1970: 86_400),
            caption: caption, photoID: UUID(photo ?? 900 + id)
        )
    }

    private static func memoryStore(
        tank: Tank,
        memories: [TankMemory],
        repository: any MemoryPhotoRepository = UnimplementedMemoryPhotoRepository(),
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<CreatureDetailFeature> {
        TestStore(initialState: CreatureDetailFeature.State(
            tank: tank,
            sharedTank: isolatedSharedTank(tank),
            entitlement: Shared(value: .notSubscribed),
            // Value-backed: a persisted file every test would otherwise share.
            tankMemories: Shared(value: memories)
        )) {
            CreatureDetailFeature()
        } withDependencies: {
            $0.variantRepository = BundledVariantRepository()
            $0.memoryPhotoRepository = repository
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
    }

    @Test("the sheet shows this tank's memories only, in the order the creature grew")
    func memoriesAreThisTanksInStageOrder() {
        let state = CreatureDetailFeature.State(
            tank: Self.memoryTank(),
            sharedTank: Self.isolatedSharedTank(),
            tankMemories: Shared(value: [
                Self.memory(1, stage: 1, caption: "Later"),
                Self.memory(2, tank: UUID(999), stage: 0, caption: "Another tank"),
                Self.memory(3, stage: 0, caption: "First"),
            ])
        )
        #expect(state.memories.map(\.caption) == ["First", "Later"])
        #expect(state.showsMemories)
    }

    @Test("a running tank with no memories keeps the section, to say how one is made")
    func runningTankWithoutMemoriesShowsSection() {
        let state = CreatureDetailFeature.State(
            tank: Self.memoryTank(), sharedTank: Self.isolatedSharedTank(), tankMemories: Shared(value: [])
        )
        #expect(state.memories.isEmpty)
        #expect(state.showsMemories)
    }

    @Test("a completed tank shows its frozen memories, and no section when it kept none")
    func completedTankShowsOnlyKeptMemories() {
        let completed = Self.memoryTank(completedAt: Date(timeIntervalSince1970: 172_800))
        let none = CreatureDetailFeature.State(
            tank: completed, sharedTank: Self.isolatedSharedTank(), tankMemories: Shared(value: [])
        )
        #expect(none.showsMemories == false)

        let some = CreatureDetailFeature.State(
            tank: completed, sharedTank: Self.isolatedSharedTank(),
            tankMemories: Shared(value: [Self.memory(1, stage: 1, caption: "Grown")])
        )
        #expect(some.showsMemories)
    }

    #if canImport(UIKit)
    @Test("onLoad reads each photo's thumbnail, in stage order, and reports nothing")
    func onLoadLoadsThumbnails() async throws {
        let recorder = RecordingAnalyticsProvider()
        let repository = InMemoryMemoryPhotoRepository()
        let photo = CapturedPhoto(image: UIImage())
        try await repository.save(photo, id: UUID(10))
        try await repository.save(photo, id: UUID(11))
        let thumbnail = try await repository.loadThumbnail(id: UUID(10))
        let store = Self.memoryStore(
            tank: Self.memoryTank(),
            memories: [
                Self.memory(1, stage: 1, photo: 11),
                Self.memory(3, stage: 0, photo: 10),
            ],
            repository: repository,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(10)] = thumbnail
        }
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(11)] = thumbnail
        }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("a thumbnail that cannot be read leaves the card's placeholder and the other thumbnails")
    func missingThumbnailKeepsPlaceholder() async throws {
        let recorder = RecordingAnalyticsProvider()
        let repository = InMemoryMemoryPhotoRepository()
        try await repository.save(CapturedPhoto(image: UIImage()), id: UUID(11))
        let thumbnail = try await repository.loadThumbnail(id: UUID(11))
        let store = Self.memoryStore(
            tank: Self.memoryTank(),
            memories: [
                // Its file is gone: nothing saved under 10.
                Self.memory(1, stage: 0, photo: 10),
                Self.memory(2, stage: 1, photo: 11),
            ],
            repository: repository,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.onLoad)
        // In stage order: the missing one first, which changes nothing.
        await store.receive(\.thumbnailLoaded)
        await store.receive(\.thumbnailLoaded) {
            $0.thumbnails[UUID(11)] = thumbnail
        }

        await store.finish()
        #expect(Array(store.state.thumbnails.keys) == [UUID(11)])
        #expect(await recorder.commands == [])
    }

    // MARK: Viewer

    @Test("a card opens its memory full screen, reads its photo and reports memory_viewed; closing puts it away")
    func cardOpensViewerAndReadsPhoto() async throws {
        let recorder = RecordingAnalyticsProvider()
        let repository = InMemoryMemoryPhotoRepository()
        try await repository.save(CapturedPhoto(image: UIImage()), id: UUID(10))
        let photo = try await repository.loadPhoto(id: UUID(10))
        let memory = Self.memory(1, stage: 0, caption: "Park", photo: 10)
        let store = Self.memoryStore(tank: Self.memoryTank(), memories: [memory], repository: repository,
                                     recorder: recorder)

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(10)] = photo
        }
        // Shown again: read once only.
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))

        await store.send(.memoryViewerCloseTapped) {
            $0.memoryViewer = nil
            $0.viewedMemoryID = nil
        }
        await store.finish()
        // The tap reports, with the tank's creature context at the memory's stage; the page
        // shown again and the close report nothing. Never the caption.
        #expect(await recorder.commands == [
            .track(.init(id: .memoryViewed, properties: [
                .hasCaption:         .bool(true),
                .source:             .string("creature_detail"),
                .tankId:             .string(Self.memoryTankID.uuidString),
                .speciesId:          .string("goldfish"),
                .journeyId:          .string(Self.memoryTank().journeyID),
                .creatureStage:      .string("hatchling"),
                .creatureStageIndex: .int(0),
            ])),
        ])
    }

    @Test("a swipe to another memory reads that one's photo and reports nothing")
    func swipeReadsNextPhoto() async throws {
        let recorder = RecordingAnalyticsProvider()
        let repository = InMemoryMemoryPhotoRepository()
        try await repository.save(CapturedPhoto(image: UIImage()), id: UUID(10))
        try await repository.save(CapturedPhoto(image: UIImage()), id: UUID(11))
        let firstPhoto = try await repository.loadPhoto(id: UUID(10))
        let secondPhoto = try await repository.loadPhoto(id: UUID(11))
        let first = Self.memory(1, stage: 0, caption: "Park", photo: 10)
        let second = Self.memory(2, stage: 1, photo: 11)
        let store = Self.memoryStore(tank: Self.memoryTank(), memories: [first, second],
                                     repository: repository, recorder: recorder)

        await store.send(.memoryTapped(first.id)) {
            $0.memoryViewer = .init(id: first.id)
            $0.viewedMemoryID = first.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(10)] = firstPhoto
        }
        await store.send(.binding(.set(\.viewedMemoryID, second.id))) {
            $0.viewedMemoryID = second.id
        }
        await store.receive(\.photoLoaded) {
            $0.photos[UUID(11)] = secondPhoto
        }
        await store.finish()
        // Only the tap that opened the viewer.
        #expect(await recorder.commands == [
            .track(.memoryViewed(first, species: Self.species, journeyID: Self.memoryTank().journeyID,
                                 source: .creatureDetail)),
        ])
    }

    @Test("a photo that cannot be read stops the viewer waiting for it, and is not asked for again")
    func unreadablePhotoIsMarked() async {
        let recorder = RecordingAnalyticsProvider()
        // Nothing saved: every read fails.
        let memory = Self.memory(1, stage: 0, photo: 10)
        let store = Self.memoryStore(tank: Self.memoryTank(), memories: [memory],
                                     repository: InMemoryMemoryPhotoRepository(), recorder: recorder)

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.unreadablePhotos = [UUID(10)]
        }
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))
        await store.finish()
        #expect(await recorder.commands == [
            .track(.memoryViewed(memory, species: Self.species, journeyID: Self.memoryTank().journeyID,
                                 source: .creatureDetail)),
        ])
    }

    /// Only iCloud has the full-size photo and the device is offline: the page keeps the
    /// thumbnail and says so, and the next time the photo is shown it is asked for again.
    @Test("a full-size photo out of reach in iCloud is marked offline, and read once it can be")
    func offlinePhotoIsAskedForAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let repository = OfflineMemoryPhotoRepository(photos: [UUID(10): Data([7])])
        let memory = Self.memory(1, stage: 0, photo: 10)
        let store = Self.memoryStore(tank: Self.memoryTank(), memories: [memory],
                                     repository: repository, recorder: recorder)

        await store.send(.memoryTapped(memory.id)) {
            $0.memoryViewer = .init(id: memory.id)
            $0.viewedMemoryID = memory.id
        }
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = [UUID(10)]
        }
        repository.isOnline.setValue(true)
        await store.send(.binding(.set(\.viewedMemoryID, memory.id)))
        await store.receive(\.photoLoaded) {
            $0.offlinePhotos = []
            $0.photos[UUID(10)] = Data([7])
        }
        await store.finish()
        #expect(await recorder.commands == [
            .track(.memoryViewed(memory, species: Self.species, journeyID: Self.memoryTank().journeyID,
                                 source: .creatureDetail)),
        ])
    }

    @Test("a tap naming no memory of this tank opens nothing")
    func unknownMemoryOpensNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = Self.memoryStore(tank: Self.memoryTank(), memories: [], recorder: recorder)
        await store.send(.memoryTapped(UUID(42)))
        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: Share

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// The card the sheet should share for `memory`: its photo and line under the day's steps,
    /// on the tank's water at the memory's stage.
    private static func expectedShare(_ memory: TankMemory, photo: Data, steps: Int?) -> ShareContent {
        let tank = memoryTank()
        return .memory(MemoryShareData(
            photo: photo,
            caption: memory.caption,
            date: memory.createdAt,
            steps: steps,
            theme: species.theme,
            scene: BundledJourneyRepository().scene(
                journeyID: tank.journeyID,
                theme: species.theme,
                progress: MemoryShareData.journeyProgress(species: species, stageIndex: memory.stageIndex)
            )
        ))
    }

    private static func shareStore(
        memories: [TankMemory],
        sharer: any SharingService,
        health: DayStepsHealthKitService = DayStepsHealthKitService(steps: 8_412),
        recorder: RecordingAnalyticsProvider
    ) -> TestStoreOf<CreatureDetailFeature> {
        let store = memoryStore(tank: memoryTank(), memories: memories, recorder: recorder)
        store.dependencies.sharingService = sharer
        store.dependencies.healthKitService = health
        store.dependencies.journeyRepository = BundledJourneyRepository()
        store.dependencies.calendar = utcCalendar
        return store
    }

    @Test("Share in the viewer shares the full-size photo under the day's steps and reports memory_share_tapped")
    func shareSendsFullSizePhoto() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let health = DayStepsHealthKitService(steps: 8_412)
        let memory = Self.memory(1, stage: 1, caption: "Park", photo: 10)
        let store = Self.shareStore(memories: [memory], sharer: sharer, health: health, recorder: recorder)

        await store.send(.thumbnailLoaded(photoID: UUID(10), .success(Data([1])))) {
            $0.thumbnails[UUID(10)] = Data([1])
        }
        await store.send(.photoLoaded(photoID: UUID(10), .success(Data([2])))) {
            $0.photos[UUID(10)] = Data([2])
        }
        await store.send(.memoryShareTapped(memory.id))
        await store.finish()

        // The full size, not the thumbnail standing in for it, under the steps of the memory's
        // whole calendar day (kept 1970-01-02, UTC).
        #expect(await sharer.shared == [Self.expectedShare(memory, photo: Data([2]), steps: 8_412)])
        #expect(await health.windows == [
            Date(timeIntervalSince1970: 86_400)...Date(timeIntervalSince1970: 2 * 86_400),
        ])
        // Never the caption, the steps or the date.
        #expect(await recorder.commands == [
            .track(.init(id: .memoryShareTapped, properties: [
                .hasCaption:         .bool(true),
                .source:             .string("creature_detail"),
                .tankId:             .string(Self.memoryTankID.uuidString),
                .speciesId:          .string("goldfish"),
                .journeyId:          .string(Self.memoryTank().journeyID),
                .creatureStage:      .string("mature"),
                .creatureStageIndex: .int(1),
            ])),
        ])
    }

    @Test("a memory whose full-size photo is out of reach shares its thumbnail; with Health unreadable, no steps")
    func shareFallsBackToThumbnail() async {
        let recorder = RecordingAnalyticsProvider()
        let sharer = RecordingSharingService()
        let memory = Self.memory(1, stage: 0, photo: 10)
        let store = Self.shareStore(memories: [memory], sharer: sharer,
                                    health: DayStepsHealthKitService(steps: nil), recorder: recorder)

        await store.send(.thumbnailLoaded(photoID: UUID(10), .success(Data([1])))) {
            $0.thumbnails[UUID(10)] = Data([1])
        }
        await store.send(.photoLoaded(photoID: UUID(10), .failure(MemoryPhotoError.needsConnection))) {
            $0.offlinePhotos = [UUID(10)]
        }
        await store.send(.memoryShareTapped(memory.id))
        await store.finish()

        #expect(await sharer.shared == [Self.expectedShare(memory, photo: Data([1]), steps: nil)])
        #expect(await recorder.commands == [
            .track(.memoryShareTapped(memory, species: Self.species, journeyID: Self.memoryTank().journeyID,
                                      source: .creatureDetail)),
        ])
    }

    @Test("Share before any of the photo is read, or naming no memory of this tank, shares and reports nothing")
    func shareWithoutPictureDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let health = DayStepsHealthKitService(steps: 8_412)
        let memory = Self.memory(1, stage: 0, photo: 10)
        let store = Self.shareStore(memories: [memory], sharer: UnimplementedSharingService(), health: health,
                                    recorder: recorder)

        await store.send(.memoryShareTapped(memory.id))
        await store.send(.memoryShareTapped(UUID(42)))
        await store.finish()
        #expect(await health.windows == [])
        #expect(await recorder.commands == [])
    }
    #endif
}

/// Full-size photos only iCloud holds: every read throws `needsConnection` until `isOnline`
/// is set, as on a device offline.
private struct OfflineMemoryPhotoRepository: MemoryPhotoRepository {
    let photos: [UUID: Data]
    let isOnline = LockIsolated(false)

    func save(_ photo: CapturedPhoto, id: UUID) async throws {
        Issue.record("The creature detail sheet never saves a memory")
    }
    func loadThumbnail(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    func loadPhoto(id: UUID) async throws -> Data {
        guard isOnline.value else { throw MemoryPhotoError.needsConnection }
        guard let data = photos[id] else { throw MemoryPhotoError.notFound }
        return data
    }
    func remove(id: UUID) async {
        Issue.record("The creature detail sheet never removes a photo")
    }
    func sync(keeping photoIDs: Set<UUID>) async {
        Issue.record("The creature detail sheet never syncs photos")
    }
}
