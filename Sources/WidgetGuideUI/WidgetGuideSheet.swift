import Models
import SharedUI
import SwiftUI
import UIKit
import Widgets

/// The how-to sheet: a numbered list of steps for each place in its guide, under the place's
/// name.
///
/// **It lived in Settings**, behind the Help row, with the Home Screen's three steps. The
/// tank presents it too now, once, after the purchase the onboarding tour led to, so it moved
/// to `SharedUI`, where both could reach it, and grew the Lock Screen's steps and the watch
/// app's. It has its own target now, because its pictures draw the real widget and `Widgets`
/// depends on `SharedUI`; what the guide explains, `WidgetGuide`, stays in `SharedUI`, where
/// the placement page and the UI tests read it.
///
/// **A step can carry a picture of the screen it happens on**: an iPhone drawn in code
/// (`PhoneMockup`) around the system screen at that moment, in a card above the step's words.
/// So far the Home Screen's five steps have one each (`HomeScreenMockup`): the apps jiggling
/// under a finger, the paintbrush's menu with the finger on Add Widget, the widget search with
/// the finger on Pixfin, Pixfin's widget sheet with the finger on Add Widget, and the widget on
/// the Home Screen with the finger on the checkmark. A step without a picture keeps its glyph
/// beside its words.
///
/// **The pictures are iOS 27's**, where jiggle mode's two buttons are a paintbrush and a
/// checkmark. iOS 26 labels the same two Edit and Done, so steps 2 and 5 say whichever the
/// reader's iOS shows; the menu behind the first is the same four items on both.
///
/// **The widget in the pictures is the reader's own**: the entry the widget would draw now,
/// read when the sheet appears, off the main thread, since it is two files in the App Group
/// container.
///
/// **It keeps Settings' ids** (`AccessibilityID.Settings.widgetGuideSheet` and its close
/// button), which shipped with it and stay frozen whichever screen opens it.
public struct WidgetGuideSheet: View {

    let guide: WidgetGuide

    @Environment(\.dismiss) private var dismiss

    /// What Pixfin's widget draws right now, for the pictures that show it. `nil` until read.
    @State private var widgetEntry: TankWidgetEntry?

    public init(guide: WidgetGuide) {
        self.guide = guide
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(guide.places, id: \.self) { place in
                        WidgetGuideSection(place: place, widgetEntry: widgetEntry)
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
        .task {
            widgetEntry = await Task.detached(priority: .userInitiated) {
                TankWidgetProvider.currentEntry()
            }.value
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
    let widgetEntry: TankWidgetEntry?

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
                if let picture = step.picture {
                    WidgetGuideStepCard(
                        number: index + 1,
                        picture: picture,
                        textKey: step.textKey,
                        widgetEntry: widgetEntry
                    )
                } else {
                    WidgetGuideStep(number: index + 1, icon: step.icon, textKey: step.textKey)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

/// A step with a picture of the screen it happens on: the phone above the step's words, in a
/// card with the step's number in its corner.
///
/// **The phone takes 46% of the sheet's width, at most 240 pt**: about the share of the screen
/// the guides this one follows give theirs, which keeps a Home Screen's icons recognisable, and
/// no wider on an iPad, where a wider phone would only be a bigger picture of the same thing.
private struct WidgetGuideStepCard: View {

    let number: Int
    let picture: WidgetGuide.Place.Picture
    let textKey: LocalizedStringKey
    let widgetEntry: TankWidgetEntry?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether any of the card is on screen: a picture that moves holds still while it is
    /// scrolled out of sight.
    @State private var isOnScreen = true

    var body: some View {
        // The number comes first so VoiceOver reads it first, as it does on the other steps.
        ZStack(alignment: .topLeading) {
            WidgetGuideStepNumber(number: number)
                .padding(16)

            VStack(spacing: 20) {
                PhoneMockup(visibleRange: picture.visibleRange) {
                    picture.screen(moving: !reduceMotion && isOnScreen, widgetEntry: widgetEntry)
                }
                .containerRelativeFrame(.horizontal) { length, _ in
                    min(length * 0.46, 240)
                }

                Text(textKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .onScrollVisibilityChange(threshold: 0.01) { isOnScreen = $0 }
        // One element, read like the other steps: "1, <instruction>". The phone is hidden.
        .accessibilityElement(children: .combine)
    }
}

/// A step's number, in a circle of the tint.
private struct WidgetGuideStepNumber: View {

    let number: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(.tint.opacity(0.15))
                .frame(width: 40, height: 40)
            Text(verbatim: "\(number)")
                .font(.headline)
                .foregroundStyle(.tint)
        }
    }
}

private struct WidgetGuideStep: View {

    let number: Int
    let icon: String
    let textKey: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            WidgetGuideStepNumber(number: number)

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

    /// One step: a glyph above it, and what to do, or a picture of the screen it happens on in
    /// place of the glyph where one has been drawn.
    struct Step {
        let icon: String
        let textKey: LocalizedStringKey
        var picture: Picture? = nil
    }

    /// A picture of the screen a step happens on.
    enum Picture {
        /// The Home Screen with its apps jiggling, a finger holding an empty spot.
        case homeScreenHolding
        /// The paintbrush's menu open over the jiggling Home Screen, a finger on Add Widget.
        case homeScreenEditMenu
        /// The sheet Add Widget opens, Pixfin searched for, a finger on the result.
        case homeScreenWidgetSearch
        /// Pixfin's widget sheet, the widget between the other sizes, a finger on Add Widget.
        case homeScreenWidgetSizes
        /// The widget added to the Home Screen, a finger on the checkmark that ends jiggle mode.
        case homeScreenWidgetAdded

        /// The stretch of the phone's height the picture keeps, as shares of it from the top:
        /// the part of the screen the step is about, and the same share of the phone on every
        /// step, so the cards are all one height.
        ///
        /// The Home Screen's pictures stop below the third row of apps' place, which holds the
        /// finger in the first, clears the menu in the second, the search result in the third
        /// and the added widget and the row under it in the last, with the fade under all of
        /// it. Pixfin's widget sheet keeps the bottom of the phone instead, from just above the
        /// widget, since its Add Widget is at the sheet's foot; its shorter top fade ends above
        /// the widget.
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .homeScreenHolding, .homeScreenEditMenu, .homeScreenWidgetSearch, .homeScreenWidgetAdded: 0...0.58
            case .homeScreenWidgetSizes: 0.42...1
            }
        }

        /// The screen, moving or held still, with Pixfin's widget drawn from `widgetEntry` where
        /// the screen shows it.
        @MainActor @ViewBuilder
        func screen(moving: Bool, widgetEntry: TankWidgetEntry?) -> some View {
            switch self {
            case .homeScreenHolding:
                HomeScreenMockup(moment: .holding, jiggles: moving)
            case .homeScreenEditMenu:
                HomeScreenMockup(moment: .editMenu, jiggles: moving)
            case .homeScreenWidgetSearch:
                HomeScreenMockup(moment: .widgetSearch, jiggles: moving)
            case .homeScreenWidgetSizes:
                HomeScreenMockup(moment: .widgetSizes, jiggles: moving, widget: widgetEntry)
            case .homeScreenWidgetAdded:
                HomeScreenMockup(moment: .widgetAdded, jiggles: moving, widget: widgetEntry)
            }
        }
    }

    /// Step 2's words: the paintbrush on iOS 27 and later, and Edit on iOS 26, which labels the
    /// same button with the word. Both open the same menu, so the picture serves either.
    static var homeScreenEditStepKey: LocalizedStringKey {
        if #available(iOS 27, *) {
            return "WidgetGuide.HomeScreen.Step2.Paintbrush"
        }
        return "WidgetGuide.HomeScreen.Step2"
    }

    /// Step 5's words: the checkmark on iOS 27 and later, and Done on iOS 26, where the same
    /// button in the same corner carries the word.
    static var homeScreenDoneStepKey: LocalizedStringKey {
        if #available(iOS 27, *) {
            return "WidgetGuide.HomeScreen.Step5.Checkmark"
        }
        return "WidgetGuide.HomeScreen.Step5"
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
                Step(icon: "hand.tap", textKey: "WidgetGuide.HomeScreen.Step1", picture: .homeScreenHolding),
                Step(icon: "pencil", textKey: Self.homeScreenEditStepKey, picture: .homeScreenEditMenu),
                Step(icon: "magnifyingglass", textKey: "WidgetGuide.HomeScreen.Step3", picture: .homeScreenWidgetSearch),
                Step(icon: "plus.app", textKey: "WidgetGuide.HomeScreen.Step4", picture: .homeScreenWidgetSizes),
                Step(icon: "checkmark.circle", textKey: Self.homeScreenDoneStepKey, picture: .homeScreenWidgetAdded),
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
