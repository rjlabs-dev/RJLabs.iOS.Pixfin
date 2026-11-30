import Foundation
import Testing

@testable import Models

/// Covers `PremiumGate`'s free first tank: due only while no tank is on the device, none has
/// been counted, and the Keychain records none - the last is what keeps a reinstall from
/// handing the free tank out a second time.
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

    @Test("the free first tank is due only with no tank, no count and no Keychain record")
    func firstTankDueNeedsAllThree() {
        #expect(PremiumGate.isFirstTankDue(currentTank: nil, tanksStarted: 0, firstTankStarted: false))
        #expect(!PremiumGate.isFirstTankDue(currentTank: nil, tanksStarted: 0, firstTankStarted: true),
                "a reinstall the Keychain remembers")
        #expect(!PremiumGate.isFirstTankDue(currentTank: nil, tanksStarted: 1, firstTankStarted: false),
                "an install from before the Keychain record")
        #expect(!PremiumGate.isFirstTankDue(currentTank: Self.tank(completed: true), tanksStarted: 0, firstTankStarted: false))
    }

    @Test("a new tank needs a finished tank and either premium or the free first tank")
    func newTankNeedsPremiumPastTheFirst() {
        #expect(PremiumGate.allowsNewTank(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: false))
        #expect(!PremiumGate.allowsNewTank(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: true))
        #expect(PremiumGate.allowsNewTank(currentTank: nil, entitlement: .lifetime, tanksStarted: 0, firstTankStarted: true))
        #expect(!PremiumGate.allowsNewTank(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true))
        #expect(PremiumGate.allowsNewTank(currentTank: Self.tank(completed: true), entitlement: .lifetime, tanksStarted: 1, firstTankStarted: true))
        #expect(!PremiumGate.allowsNewTank(currentTank: Self.tank(completed: false), entitlement: .lifetime, tanksStarted: 1, firstTankStarted: true),
                "a running tank is never replaced")
    }

    @Test("walk reminders go to subscribers, a running tank and a free first tank still due, no one else")
    func walkRemindersStopPastTheFreeTank() {
        #expect(PremiumGate.allowsWalkReminders(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 0, firstTankStarted: false),
                "the tour sets its reminder before the free first tank exists")
        #expect(PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: false), entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true),
                "a running tank, the free first one or one under grace")
        #expect(!PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: true), entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true),
                "the free first tank is done and nobody is paying")
        #expect(!PremiumGate.allowsWalkReminders(currentTank: nil, entitlement: .notSubscribed, tanksStarted: 1, firstTankStarted: true))
        #expect(PremiumGate.allowsWalkReminders(currentTank: Self.tank(completed: true), entitlement: .lifetime, tanksStarted: 1, firstTankStarted: true))
    }
}
