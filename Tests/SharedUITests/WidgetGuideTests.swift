import Models
import Testing

@testable import SharedUI

/// Which sections the widget how-to explains, for the two ways it opens: the Widgets section at
/// the top of Settings, and the tank after the purchase the onboarding tour led to, on the
/// places the reader picked on the tour's placement page. The sheet itself holds no state; what
/// could be undone without a baseline noticing is which places it explains, and in what order.
struct WidgetGuideTests {

    @Test("the places picked on the tour's placement page become the guide's sections, in the page's order")
    func placementsBecomeSections() throws {
        let homeAndWatch = try #require(WidgetGuide(placements: [.watch, .homeScreen]))
        #expect(homeAndWatch.places == [.homeScreen, .watch])
        #expect(homeAndWatch.includesWatch)

        let lockOnly = try #require(WidgetGuide(placements: [.lockScreen]))
        #expect(lockOnly.places == [.lockScreen])
        #expect(!lockOnly.includesWatch)

        let everywhere = try #require(WidgetGuide(placements: [.homeScreen, .lockScreen, .watch]))
        #expect(everywhere.places == WidgetGuide.Place.allCases)
    }

    /// "Just in the app" asks for no how-to, and the placement page lets it stand only on its
    /// own, so a reader who picked it is shown none - nor is an answer holding no place at all.
    @Test("Just in the app, or no place at all, is no guide")
    func appOnlyIsNoGuide() {
        #expect(WidgetGuide(placements: [.appOnly]) == nil)
        #expect(WidgetGuide(placements: []) == nil)
    }

    /// On an iPad, which has no Watch app to install the watch app from, Settings' guide is both
    /// kinds of widget and never the watch app's install step.
    @Test("Settings' guide on an iPad is both kinds of widget, without the watch")
    func settingsGuideIsTheWidgets() {
        #expect(WidgetGuide.widgets.places == [.homeScreen, .lockScreen])
        #expect(!WidgetGuide.widgets.includesWatch)
    }

    /// A place's raw value is the placement answer's own, and its name in accessibility ids is
    /// the placement page's option id, so a section and the row that asked for it read the same
    /// in XCUITest.
    @Test("a section is named for the placement answer that asked for it")
    func sectionsAreNamedForTheirAnswers() {
        #expect(WidgetGuide.Place.allCases.map(\.rawValue) == ["home_screen", "lock_screen", "watch"])
        #expect(WidgetGuide.Place.allCases.map(\.accessibilityName) == ["home-screen", "lock-screen", "watch"])
        for place in WidgetGuide.Place.allCases {
            #expect(OnboardingProfile.Placement(rawValue: place.rawValue) != nil, "\(place) answers no placement")
        }
        #expect(AccessibilityID.Settings.widgetGuideSection(WidgetGuide.Place.homeScreen.accessibilityName)
            == "settings.widget-guide-sheet.section.home-screen")
    }
}
