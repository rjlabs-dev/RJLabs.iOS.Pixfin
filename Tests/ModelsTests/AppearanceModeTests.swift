import Testing

@testable import Models

/// `AppearanceMode`'s raw values are the persisted `@Shared(.appStorage)` keys
/// and the analytics `mode` parameter's values, so they're a shipped contract —
/// these pin the spelling, the case set, and the order (System first) so a
/// rename or reorder can't slip through unnoticed.
struct AppearanceModeTests {

    @Test("raw values are the stable persisted keys")
    func rawValuesAreStable() {
        #expect(AppearanceMode.system.rawValue == "system")
        #expect(AppearanceMode.light.rawValue == "light")
        #expect(AppearanceMode.dark.rawValue == "dark")
    }

    @Test("all cases in a stable order, System first")
    func allCasesOrder() {
        #expect(AppearanceMode.allCases == [.system, .light, .dark])
    }

    @Test("round-trips from its raw value; unknown values are rejected")
    func roundTripsFromRawValue() {
        for mode in AppearanceMode.allCases {
            #expect(AppearanceMode(rawValue: mode.rawValue) == mode)
        }
        #expect(AppearanceMode(rawValue: "nonsense") == nil)
    }

    @Test("id equals the raw value")
    func idEqualsRawValue() {
        #expect(AppearanceMode.dark.id == "dark")
    }
}
