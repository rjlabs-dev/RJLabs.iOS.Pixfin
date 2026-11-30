import Foundation
import Testing

@testable import Models

/// Covers `PremiumGate`'s free tanks: the first two are free, counted by whichever says more of
/// the tank count and the Keychain's two records - the records are what keep a reinstall from
/// handing the free tanks out again.
struct PremiumGateTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    private static func tank(completed: Bool) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSinceReferenceDate: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie",
            completedAt: completed ? Date(timeIntervalSinceReferenceDate: 86_400) : nil
        )
    }

    private static func due(_ tank: Tank?, _ count: Int, _ first: Bool, _ second: Bool) -> Bool {
        PremiumGate.isFreeTankDue(currentTank: tank, tanksStarted: count, firstTankStarted: first, secondTankStarted: second)
    }

    @Test("a free tank is due while fewer than two were started and none is running")
    func freeTankDueForTheFirstTwo() {
        #expect(Self.due(nil, 0, false, false), "a fresh install's first tank")
        #expect(Self.due(Self.tank(completed: true), 1, true, false), "the second tank, once the first is done")
        #expect(Self.due(nil, 0, true, false), "a reinstall the Keychain remembers one tank for")
        #expect(Self.due(nil, 1, false, false), "an install from before the Keychain records, one tank in")
        #expect(!Self.due(Self.tank(completed: false), 1, true, false), "a running tank is never replaced")
        #expect(!Self.due(Self.tank(completed: true), 2, true, true), "both free tanks spent")
        #expect(!Self.due(nil, 0, true, true), "a reinstall the Keychain remembers both tanks for")
        #expect(!Self.due(nil, 2, true, false), "an install from before the second record, two tanks in")
    }

    @Test("a new tank needs a finished tank and either premium or a free tank")
    func newTankNeedsPremiumPastTheFreeTanks() {
        #expect(PremiumGate.allowsNewTank(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: false, secondTankStarted: false))
        #expect(PremiumGate.allowsNewTank(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true, secondTankStarted: false),
                "the second tank is free too")
        #expect(!PremiumGate.allowsNewTank(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true))
        #expect(!PremiumGate.allowsNewTank(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: true, secondTankStarted: true))
        #expect(PremiumGate.allowsNewTank(currentTank: nil, entitlement: .lifetime, tanksStarted: 0, firstTankStarted: true, secondTankStarted: true))
        #expect(PremiumGate.allowsNewTank(currentTank: Self.tank(completed: true), entitlement: .lifetime, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true))
        #expect(!PremiumGate.allowsNewTank(currentTank: Self.tank(completed: false), entitlement: .lifetime, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true),
                "a running tank is never replaced")
    }

    @Test("walk reminders go to subscribers, a running tank and a free tank still due, no one else")
    func walkRemindersStopPastTheFreeTanks() {
        #expect(PremiumGate.allowsWalkReminders(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: false, secondTankStarted: false),
                "the tour sets its reminder before the first free tank exists")
        #expect(PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true, secondTankStarted: false),
                "the first tank is done and the second is still free")
        #expect(PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: false), entitlement: .notSubscribed, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true),
                "a running tank, a free one or one under grace")
        #expect(!PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true),
                "both free tanks are done and nobody is paying")
        #expect(!PremiumGate.allowsWalkReminders(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true))
        #expect(PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: true), entitlement: .lifetime, tanksStarted: 2, firstTankStarted: true, secondTankStarted: true))
    }
}
