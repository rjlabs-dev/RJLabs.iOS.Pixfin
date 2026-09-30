import Models
import SharedUI
import SwiftUI

/// The tour's thirteenth page: "Where should Pip live?", over the reader's own companion on
/// the real home-screen widget, then a row for each place it can live - the Home Screen, the
/// Lock Screen, the Apple Watch - and one for just the app. The reference app's questions that
/// are really feature tours, made a choice the app acts on: after the purchase, the tank opens
/// the widget how-to for the places ticked here.
///
/// **It replaced the widget page, and draws that page's picture**: the shipped widget view
/// (extra-large on an iPad), four days into a tank, at a stage short of grown - now with the
/// companion the reader chose and named rather than page one's betta. People passed the widget
/// page's pitch in under two seconds; a question cannot be skimmed.
///
/// **Laid out like a question page, with the picture above the rows**: the title at the top
/// leading edge (`OnboardingPageHeader`), then the tile and the rows with the room left shared
/// evenly above the tile, between it and the rows, and under them,
/// scrolling when there is none - which, by estimate, is every phone short of the 6.9-inch
/// ones. The tile takes the page's whole width, as it did on the widget page, and keeps the
/// forward button's margins inside it (`OnboardingPitchArt.canvasSize`).
///
/// **The watch under the tile is drawn only alongside the Apple Watch's row, and only where
/// the whole page fits around it without scrolling.** A watch pictured for somebody who has
/// none, and cannot tick its row, would be a promise the page does not offer.
///
/// **Its Continue is the shell's**, in the pinned bar, disabled until a place is ticked
/// (`OnboardingStepControls`).
struct OnboardingPlacementScreen: View {

    /// The name the tour kept, or `nil`, which the title meets with "your companion".
    let name: String?
    /// The rows the page draws, in its order: no Apple Watch without a watch paired.
    let options: [OnboardingProfile.Placement]
    /// The places ticked, among the rows drawn.
    let selection: OnboardingSelection<OnboardingProfile.Placement>
    /// The height of the whole screen the tour gets, which decides whether the tile is the
    /// extra-large family, on an iPad (`OnboardingPitchArt.Metrics.pictureScale`) - the pitch
    /// pages' rule.
    let screenHeight: CGFloat
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let onTap: (OnboardingProfile.Placement) -> Void

    /// The tank the tile and the watch draw, resolved once rather than on every render, and
    /// with it the day counter.
    @State private var snapshot: WatchTankSnapshot

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum Metrics {
        /// Between the tile and the watch, and between the picture and the rows: the pitch
        /// pages' own gap.
        static let artGap: CGFloat = OnboardingPitchArt.Metrics.pageSpacing
    }

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the shell.
    init(
        companion: Species?,
        name: String?,
        journeyID: Journey.ID?,
        options: [OnboardingProfile.Placement],
        selection: OnboardingSelection<OnboardingProfile.Placement>,
        screenHeight: CGFloat,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        onTap: @escaping (OnboardingProfile.Placement) -> Void
    ) {
        self.name = name
        self.options = options
        self.selection = selection
        self.screenHeight = screenHeight
        self.focusedStep = focusedStep
        self.onTap = onTap
        _snapshot = State(initialValue: OnboardingShowcase.placementSnapshot(
            species: companion,
            name: name,
            journeyID: journeyID,
            now: Date()
        ))
    }

    var body: some View {
        GeometryReader { viewport in
            let pictureScale = OnboardingPitchArt.Metrics.pictureScale(forPageHeight: screenHeight)
            if showsWatch {
                // The page with the watch while the whole of it fits, and the scrolling page
                // without it when it does not. What is measured is the watch at its smallest,
                // so a page that cannot spare that lays out as it would with no watch at all.
                ViewThatFits(in: .vertical) {
                    watchPage(pictureScale: pictureScale)
                    scrollingPage(pictureScale: pictureScale, viewportHeight: viewport.size.height)
                }
            } else {
                scrollingPage(pictureScale: pictureScale, viewportHeight: viewport.size.height)
            }
        }
    }

    /// Whether the page tries the watch at all: beside the Apple Watch's row, which needs a
    /// paired watch, and never at accessibility text sizes, where the pictures are dropped.
    private var showsWatch: Bool {
        options.contains(.watch) && showsPicture
    }

    /// The pitch pages' rule: at accessibility text sizes the rows need the room.
    private var showsPicture: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    /// The page as it lays out almost everywhere: the title, the tile and the rows, scrolling
    /// when they outgrow the page.
    private func scrollingPage(pictureScale: CGFloat, viewportHeight: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                header

                Spacer(minLength: OnboardingQuestionMetrics.headerGap)

                if showsPicture {
                    tile(pictureScale: pictureScale)

                    // A spacer of its own rather than a fixed gap, so the tile is centred in
                    // the water between the title and the rows instead of sitting on the rows
                    // with the spare room all above it, which on an iPad was most of the page.
                    Spacer(minLength: Metrics.artGap)
                }

                rows

                Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
            }
            // At least as tall as the page, so the spacers share out the room left under the
            // title: the same water above the tile, between it and the rows, and under them.
            .frame(minHeight: viewportHeight, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        // The tile pushes the rows down, so on the smaller phones the last of them sits below
        // the pinned bar; this is what says it is there. A page that fits has nothing to flash.
        .scrollIndicatorsFlash(onAppear: true)
    }

    /// The page with the watch under the tile, which only a page with room for the whole of
    /// it draws.
    ///
    /// The tile and the watch are one block that outranks the water around it, so the watch
    /// takes that water, up to its tallest, and the spacers only get what it cannot use - the
    /// widget page's rule for the same watch.
    private func watchPage(pictureScale: CGFloat) -> some View {
        VStack(spacing: 0) {
            header

            Spacer(minLength: OnboardingQuestionMetrics.headerGap)

            VStack(spacing: Metrics.artGap) {
                tile(pictureScale: pictureScale)
                OnboardingWatchArtView(snapshot: snapshot)
            }
            .layoutPriority(1)

            Spacer(minLength: Metrics.artGap)

            rows

            Spacer(minLength: OnboardingQuestionMetrics.bottomGap)
        }
    }

    private var header: some View {
        OnboardingPageHeader(
            title: title,
            subtitle: Text("Onboarding.Placement.Subtitle", bundle: .module),
            step: .placement,
            focusedStep: focusedStep
        )
        .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
        .padding(.top, OnboardingQuestionMetrics.topPadding)
    }

    /// "Where should Pip live?", or where your companion should live with no name kept. The
    /// name is the reader's own text, so it goes in as an argument, never as part of a key.
    private var title: Text {
        guard let name else { return Text("Onboarding.Placement.Title.NoName", bundle: .module) }
        return Text("Onboarding.Placement.Title \(name)", bundle: .module)
    }

    /// The widget tile, on the page's whole width: `OnboardingPitchArtView` keeps the forward
    /// button's margins inside it, and swaps in the extra-large family on an iPad.
    private func tile(pictureScale: CGFloat) -> some View {
        // The tile holds still, as a widget on a home screen does.
        OnboardingPitchArtView(
            art: .widget,
            pictureScale: pictureScale,
            widgetSnapshot: snapshot
        )
    }

    private var rows: some View {
        OnboardingQuestionRows(options: options, selection: selection, onTap: onTap)
            .padding(.horizontal, OnboardingQuestionMetrics.horizontalMargin)
    }
}
