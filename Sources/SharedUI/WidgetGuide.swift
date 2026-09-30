import Foundation
import Models

/// What the how-to sheet explains: the places the reader wants Pixfin outside the app, a
/// section of steps each.
///
/// **Here rather than beside the sheet.** The sheet, `WidgetGuideSheet`, has a target of its
/// own, `WidgetGuideUI`, because its pictures draw the real widget; this stays in `SharedUI`,
/// where the tank decides which guide to open and the UI tests name its sections.
///
/// **Two ways in.** The Widgets section at the top of Settings opens it on every place on an
/// iPhone (`everyPlace`) and on both kinds of widget on an iPad (`widgets`), and the tank opens
/// it once, after the purchase the onboarding tour led to, on the places the reader picked on
/// the tour's placement page (`init(placements:)`) - which is what that page's "We'll show you
/// how" promises.
public struct WidgetGuide: Hashable, Identifiable, Sendable {

    /// A place Pixfin can live outside the app, declared in the order the sheet explains
    /// them, which is the placement page's order.
    ///
    /// **"Just in the app" is not one**, so it has no case: a reader who picked it is shown
    /// no sheet at all.
    public enum Place: String, CaseIterable, Hashable, Sendable {
        case homeScreen = "home_screen"
        case lockScreen = "lock_screen"
        case watch

        /// The place's name in accessibility ids: its raw value, hyphenated
        /// (`home-screen`), the placement page's option id.
        public var accessibilityName: String {
            rawValue.replacingOccurrences(of: "_", with: "-")
        }
    }

    /// The sheet's sections, in `Place.allCases` order. Never empty.
    public let places: [Place]

    public var id: [Place] { places }

    /// Settings' guide on an iPhone: both kinds of widget and the watch app, since Settings is
    /// where a reader who paired a watch after the tour, or passed it by there, finds how to put
    /// Pixfin on it.
    ///
    /// **Not only when a watch is paired**, as the tour's placement page offers it: that page
    /// asks where Pixfin should live, and offering a watch there promises a how-to for it,
    /// where this is reference, and the simulator, which never reports a paired watch, could
    /// not show it at all.
    public static let everyPlace = WidgetGuide(places: Place.allCases)

    /// Settings' guide on an iPad, which has no Watch app: both kinds of widget.
    public static let widgets = WidgetGuide(places: [.homeScreen, .lockScreen])

    /// The guide for the places a reader picked on the tour's placement page, with the watch
    /// app's install step when they picked the Apple Watch. `nil` when they picked none of
    /// them: "Just in the app", which the page lets stand only on its own.
    public init?(placements: Set<OnboardingProfile.Placement>) {
        let places = Place.allCases.filter { place in
            switch place {
            case .homeScreen: placements.contains(.homeScreen)
            case .lockScreen: placements.contains(.lockScreen)
            case .watch:      placements.contains(.watch)
            }
        }
        guard !places.isEmpty else { return nil }
        self.places = places
    }

    private init(places: [Place]) {
        self.places = places
    }

    /// Whether the sheet explains the watch app as well as widgets, which is what its title
    /// says.
    public var includesWatch: Bool {
        places.contains(.watch)
    }
}
