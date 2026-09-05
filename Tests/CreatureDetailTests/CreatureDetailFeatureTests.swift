import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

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

    @Test("waterLogsSoFar = lifetime logs at/after the tank's startedAt")
    func waterLogsSoFarCountsEntries() {
        let tank = Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: Self.species,
            companionName: "Goldie"
        )
        // 7 lifetime logs, all dated after the tank's start.
        let logs = (0..<7).map { i in
            HydrationEntry(loggedAt: Date(timeIntervalSince1970: TimeInterval(i + 1) * 3_600))
        }
        let state = CreatureDetailFeature.State(
            tank: tank,
            hydrationLog: Shared(value: logs)
        )
        #expect(state.waterLogsSoFar == 7)
    }

    @Test("waterLogsSoFar is 0 for a fresh tank")
    func waterLogsSoFarStartsAtZero() {
        let state = CreatureDetailFeature.State(
            tank: Self.makeTank(),
            hydrationLog: Shared(value: [])
        )
        #expect(state.waterLogsSoFar == 0)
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
}
