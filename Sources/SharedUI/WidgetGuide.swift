import Models
import SwiftUI

/// What the how-to sheet explains: the places the reader wants Pixfin outside the app, a
/// section of steps each.
///
/// **Two ways in.** Settings' Help row opens it on both kinds of widget (`widgets`), and the
/// tank opens it once, after the purchase the onboarding tour led to, on the places the
/// reader picked on the tour's placement page (`init(placements:)`) - which is what that
/// page's "We'll show you how" promises.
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

    /// Settings' guide: both kinds of widget. No watch section, since installing the watch
    /// app is not adding a widget, and the row reads "How to add a widget".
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

// `#if os(iOS)` rather than a capability check, for `CompanionNameField`'s reason: SwiftUI
// imports on watchOS too, and the watch build links `SharedUI`. Only Settings and the tank
// present this sheet.
#if os(iOS)

/// The how-to sheet: a numbered list of steps for each place in its guide, under the place's
/// name.
///
/// **It lived in Settings**, behind the Help row, with the Home Screen's three steps. The
/// tank presents it too now, once, after the purchase the onboarding tour led to, so it moved
/// here, where both can reach it, and grew the Lock Screen's steps and the watch app's.
///
/// **It keeps Settings' ids** (`AccessibilityID.Settings.widgetGuideSheet` and its close
/// button), which shipped with it and stay frozen whichever screen opens it.
public struct WidgetGuideSheet: View {

    let guide: WidgetGuide

    @Environment(\.dismiss) private var dismiss

    public init(guide: WidgetGuide) {
        self.guide = guide
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(guide.places, id: \.self) { place in
                        WidgetGuideSection(place: place)
                            .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideSection(place.accessibilityName))
                    }
                }
                .padding(20)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideSheet)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideClose)
                }
            }
        }
    }

    /// "Add a Pixfin widget", or with the watch app's step as well, a title that covers a
    /// watch too.
    private var title: Text {
        guide.includesWatch
            ? Text("WidgetGuide.Title.Watch", bundle: .module)
            : Text("WidgetGuide.Title", bundle: .module)
    }
}

/// One place's steps under its name, numbered from 1.
///
/// **A container of its own**, for the section's id: an identifier on a plain stack would be
/// handed down to every element inside it.
private struct WidgetGuideSection: View {

    let place: WidgetGuide.Place

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label {
                Text(place.titleKey, bundle: .module)
            } icon: {
                Image(systemName: place.symbol)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .accessibilityAddTraits(.isHeader)

            ForEach(Array(place.steps.enumerated()), id: \.offset) { index, step in
                WidgetGuideStep(number: index + 1, icon: step.icon, textKey: step.textKey)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

private struct WidgetGuideStep: View {

    let number: Int
    let icon: String
    let textKey: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.15))
                    .frame(width: 40, height: 40)
                Text(verbatim: "\(number)")
                    .font(.headline)
                    .foregroundStyle(.tint)
            }

            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
                Text(textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Read each step as one element ("1, <instruction>") rather than number + icon + text.
        .accessibilityElement(children: .combine)
    }
}

private extension WidgetGuide.Place {

    /// One step: a glyph above it, and what to do.
    struct Step {
        let icon: String
        let textKey: LocalizedStringKey
    }

    /// The section's name, the place as the system names it.
    var titleKey: LocalizedStringKey {
        switch self {
        case .homeScreen: "WidgetGuide.Section.HomeScreen"
        case .lockScreen: "WidgetGuide.Section.LockScreen"
        case .watch:      "WidgetGuide.Section.Watch"
        }
    }

    /// The glyph beside the section's name: the placement page's own for the place, so the
    /// sheet reads as the answer to that page.
    var symbol: String {
        switch self {
        case .homeScreen: "apps.iphone"
        case .lockScreen: "lock.fill"
        case .watch:      "applewatch"
        }
    }

    /// The steps, in order. The watch has one: installing the watch app, which is all a
    /// watch needs before the tank reaches it.
    var steps: [Step] {
        switch self {
        case .homeScreen:
            [
                Step(icon: "hand.tap", textKey: "WidgetGuide.HomeScreen.Step1"),
                Step(icon: "pencil", textKey: "WidgetGuide.HomeScreen.Step2"),
                Step(icon: "plus.app", textKey: "WidgetGuide.HomeScreen.Step3"),
            ]
        case .lockScreen:
            [
                Step(icon: "hand.tap", textKey: "WidgetGuide.LockScreen.Step1"),
                Step(icon: "rectangle.dashed", textKey: "WidgetGuide.LockScreen.Step2"),
                Step(icon: "plus.circle", textKey: "WidgetGuide.LockScreen.Step3"),
            ]
        case .watch:
            [
                Step(icon: "applewatch", textKey: "WidgetGuide.Watch.Step1"),
            ]
        }
    }
}

#endif
