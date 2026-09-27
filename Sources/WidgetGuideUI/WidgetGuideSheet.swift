import Models
import SharedUI
import SwiftUI
import UIKit
import Widgets

/// The how-to sheet: a numbered list of steps for one place in its guide at a time, with a tab
/// for each place when there is more than one.
///
/// **The tabs are a native segmented control, pinned under the navigation bar** in a
/// safe-area bar, so the steps scroll under it and it never scrolls away. It starts on the
/// guide's first place, and changing tabs goes back to the top, where the other place's steps
/// start. With one place there is nothing to pick, so there is no control, and the place's
/// name heads its steps instead; with two tabs that header would repeat the selected tab, so
/// it goes.
///
/// **Three tabs show the places' symbols rather than their names**, and the header stays to
/// name the place. A third of a phone is too narrow for the names in every language, and the
/// control cuts a name short rather than wrapping it: measured at the control's 13 pt,
/// Italian's "Schermata di blocco" and Spanish "Pantalla bloqueada" are wider than a third of
/// even the widest iPhone, and German's "Home-Bildschirm" fits only the widest few. The symbols
/// are the placement page's own, so the tabs read as the places the reader picked there, and
/// VoiceOver still reads each by its name.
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
/// The Home Screen's five steps have one each (`HomeScreenMockup`): the apps jiggling under a
/// finger, the paintbrush's menu with the finger on Add Widget, the widget search with the
/// finger on Pixfin, Pixfin's widget sheet with the finger on Add Widget, and the widget on the
/// Home Screen with the finger on the checkmark. The Lock Screen's six have one each
/// (`LockScreenMockup`): the Lock Screen at 9:41 with a finger holding it, the gallery of
/// wallpapers with the finger on Customize, the editor with the finger on Add Widgets, the list
/// of apps with the finger on Pixfin, Pixfin's sheet with the finger on its rectangular widget,
/// and the editor with that widget in its box and the finger on Done. A step without a picture
/// keeps its glyph beside its words.
///
/// **The pictures and the words are iOS 27's**, and only iOS 27's. On the Home Screen, jiggle
/// mode's two buttons are a paintbrush and a checkmark. On the Lock Screen, Customize opens its
/// editor straight away, the widget lists stay open after a widget is added, and the steps end
/// on Done, which saves the widget; the gallery of wallpapers it returns to needs no telling.
///
/// **The widget in the pictures is the reader's own**: the entry the widget would draw now,
/// read when the sheet appears, off the main thread, since it is two files in the App Group
/// container.
///
/// **It keeps Settings' ids** (`AccessibilityID.Settings.widgetGuideSheet`, its close button
/// and its sections), which shipped with it and stay frozen whichever screen opens it. The
/// tabs' segments cannot carry ids of their own, so a UI test picks one by its index in the
/// control, never by its label.
public struct WidgetGuideSheet: View {

    let guide: WidgetGuide

    @Environment(\.dismiss) private var dismiss

    /// What Pixfin's widget draws right now, for the pictures that show it. `nil` until read.
    @State private var widgetEntry: TankWidgetEntry?

    /// The place whose steps are showing: the guide's first until another tab is picked.
    @State private var selectedPlace: WidgetGuide.Place

    /// Where the steps are scrolled to, so a new tab can start them from the top.
    @State private var scrollPosition = ScrollPosition(edge: .top)

    public init(guide: WidgetGuide) {
        self.guide = guide
        // A guide always has a place; the fallback only keeps this free of a force unwrap.
        _selectedPlace = State(initialValue: guide.places.first ?? .homeScreen)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                WidgetGuideSection(place: selectedPlace, showsHeader: !tabsNamePlaces, widgetEntry: widgetEntry)
                    .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideSection(selectedPlace.accessibilityName))
                    // A new place is a new list of steps, not the last one's cards relabelled.
                    .id(selectedPlace)
                    .padding(20)
            }
            .scrollPosition($scrollPosition)
            .onChange(of: selectedPlace) {
                scrollPosition.scrollTo(edge: .top)
            }
            .background(.background)
            .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideSheet)
            .safeAreaBar(edge: .top, spacing: 0) {
                if showsTabs {
                    tabs
                }
            }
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

    /// Whether the guide has more than one place, and so a tab for each.
    private var showsTabs: Bool {
        guide.places.count > 1
    }

    /// Whether the tabs name their places in words: two tabs do, three show symbols instead.
    private var tabsShowNames: Bool {
        guide.places.count <= 2
    }

    /// Whether a tab already names the place whose steps are showing, which is when the
    /// section's own header would only repeat it.
    private var tabsNamePlaces: Bool {
        showsTabs && tabsShowNames
    }

    /// A segment for each place, in the guide's order: its name, as its header names it, or
    /// its symbol when there are three.
    ///
    /// **No label**: a segmented control shows none, and VoiceOver reads each segment by its
    /// place, its position and whether it is selected, as it does a UIKit one.
    private var tabs: some View {
        Picker(selection: $selectedPlace) {
            ForEach(guide.places, id: \.self) { place in
                tabLabel(place)
                    .tag(place)
            }
        } label: {
            EmptyView()
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier(AccessibilityID.Settings.widgetGuideTabs)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    /// A place's segment: its name, or its symbol alone, as an icon-only label whose title is
    /// the name VoiceOver reads.
    @ViewBuilder
    private func tabLabel(_ place: WidgetGuide.Place) -> some View {
        if tabsShowNames {
            Text(place.titleKey, bundle: .module)
        } else {
            Label {
                Text(place.titleKey, bundle: .module)
            } icon: {
                Image(systemName: place.symbol)
            }
            .labelStyle(.iconOnly)
        }
    }
}

/// One place's steps, numbered from 1, under the place's name when no tab names it.
///
/// **A container of its own**, for the section's id: an identifier on a plain stack would be
/// handed down to every element inside it.
private struct WidgetGuideSection: View {

    let place: WidgetGuide.Place

    /// Whether the place's name heads the steps: only when no tab says it, which is with no
    /// tabs at all or with three, whose tabs show symbols.
    let showsHeader: Bool

    let widgetEntry: TankWidgetEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if showsHeader {
                Label {
                    Text(place.titleKey, bundle: .module)
                } icon: {
                    Image(systemName: place.symbol)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            }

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
        /// The Lock Screen at 9:41, a finger holding an empty spot below the clock.
        case lockScreenHolding
        /// The gallery of wallpapers, the Lock Screen as a card, a finger on Customize.
        case lockScreenGallery
        /// The Lock Screen's editor, the date and the clock in boxes, a finger on Add Widgets
        /// in the box under them.
        case lockScreenEditor
        /// The list of apps Add Widgets opens, scrolled down to Pixfin, a finger on its row.
        case lockScreenWidgetList
        /// Pixfin's sheet in the Lock Screen's widget gallery, a finger on its rectangular
        /// widget.
        case lockScreenWidgetSheet
        /// The editor with Pixfin's rectangular widget in its box, a finger on Done.
        case lockScreenWidgetAdded

        /// The stretch of the phone's height the picture keeps, as shares of it from the top:
        /// the part of the screen the step is about, and the same share of the phone on every
        /// step, so the cards are all one height.
        ///
        /// The Home Screen's pictures stop below the third row of apps' place, which holds the
        /// finger in the first, clears the menu in the second, the search result in the third
        /// and the added widget and the row under it in the last, with the fade under all of
        /// it. Pixfin's widget sheet keeps the bottom of the phone instead, from just above the
        /// widget, since its Add Widget is at the sheet's foot; its shorter top fade ends above
        /// the widget. The Lock Screen's first keeps the same top as the Home Screen's, which
        /// holds the status bar, the date, the clock and the finger below it, clear of the fade.
        /// The gallery keeps the bottom, since Customize is at the foot of the screen: the lower
        /// half of the card with its Focus button, the page dots and Customize beside its +.
        /// The editor keeps the top again: Cancel and Done, the boxes round the date and the
        /// clock, and the widgets' box under them with the finger on Add Widgets. The list of
        /// apps keeps the bottom, which its sheet fills from the top of the window down, and so
        /// does Pixfin's sheet, with its head just below the window's top fade. The editor with
        /// the widget added keeps the top, with Done and the widget in its box.
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .homeScreenHolding, .homeScreenEditMenu, .homeScreenWidgetSearch, .homeScreenWidgetAdded: 0...0.58
            case .homeScreenWidgetSizes: 0.42...1
            case .lockScreenHolding, .lockScreenEditor, .lockScreenWidgetAdded: 0...0.58
            case .lockScreenGallery, .lockScreenWidgetList, .lockScreenWidgetSheet: 0.42...1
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
            case .lockScreenHolding:
                LockScreenMockup(moment: .holding)
            case .lockScreenGallery:
                LockScreenMockup(moment: .gallery)
            case .lockScreenEditor:
                LockScreenMockup(moment: .editor)
            case .lockScreenWidgetList:
                LockScreenMockup(moment: .widgetList)
            case .lockScreenWidgetSheet:
                LockScreenMockup(moment: .widgetSheet, widget: widgetEntry)
            case .lockScreenWidgetAdded:
                LockScreenMockup(moment: .widgetAdded, widget: widgetEntry)
            }
        }
    }

    /// The section's name, the place as the system names it.
    var titleKey: LocalizedStringKey {
        switch self {
        case .homeScreen: "WidgetGuide.Section.HomeScreen"
        case .lockScreen: "WidgetGuide.Section.LockScreen"
        case .watch:      "WidgetGuide.Section.Watch"
        }
    }

    /// The glyph beside the section's name, and on the place's tab when there are three: the
    /// placement page's own for the place, so the sheet reads as the answer to that page.
    var symbol: String {
        switch self {
        case .homeScreen: "apps.iphone"
        case .lockScreen: "lock.fill"
        case .watch:      "applewatch"
        }
    }

    /// The steps, in order. The Lock Screen's are iOS 27's, one action each. The watch has one:
    /// installing the watch app, which is all a watch needs before the tank reaches it.
    var steps: [Step] {
        switch self {
        case .homeScreen:
            [
                Step(icon: "hand.tap", textKey: "WidgetGuide.HomeScreen.Step1", picture: .homeScreenHolding),
                Step(icon: "pencil", textKey: "WidgetGuide.HomeScreen.Step2", picture: .homeScreenEditMenu),
                Step(icon: "magnifyingglass", textKey: "WidgetGuide.HomeScreen.Step3", picture: .homeScreenWidgetSearch),
                Step(icon: "plus.app", textKey: "WidgetGuide.HomeScreen.Step4", picture: .homeScreenWidgetSizes),
                Step(icon: "checkmark.circle", textKey: "WidgetGuide.HomeScreen.Step5", picture: .homeScreenWidgetAdded),
            ]
        case .lockScreen:
            [
                Step(icon: "hand.tap", textKey: "WidgetGuide.LockScreen.Step1", picture: .lockScreenHolding),
                Step(icon: "paintbrush", textKey: "WidgetGuide.LockScreen.Step2", picture: .lockScreenGallery),
                Step(icon: "plus.circle", textKey: "WidgetGuide.LockScreen.Step3", picture: .lockScreenEditor),
                Step(icon: "list.bullet", textKey: "WidgetGuide.LockScreen.Step4", picture: .lockScreenWidgetList),
                Step(icon: "widget.small.badge.plus", textKey: "WidgetGuide.LockScreen.Step5", picture: .lockScreenWidgetSheet),
                Step(icon: "checkmark.circle", textKey: "WidgetGuide.LockScreen.Step6", picture: .lockScreenWidgetAdded),
            ]
        case .watch:
            [
                Step(icon: "applewatch", textKey: "WidgetGuide.Watch.Step1"),
            ]
        }
    }
}
