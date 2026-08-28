import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Creature-naming step in the new-tank flow.
///
/// Pushed onto the parent `NavigationStack` after `SpeciesPickerFeature`
/// emits `.delegate(.speciesSelected)`. The system back chevron handles
/// popping back to the species step. On Confirm this feature emits
/// `.delegate(.confirmed(theme:journey:species:name:))` — the parent
/// collapses the entire new-tank flow off the path and commits the new
/// tank.
///
/// The creature name defaults to the species display name verbatim (e.g.
/// "Goldfish", "Giant squid") so the Confirm button is reachable in one tap.
/// The user is free to edit before tapping.
///
/// `journey` is threaded through state (not currently rendered on the
/// screen) so a future scene-preview header can read it without re-wiring.
@Reducer
public struct CreatureNamingFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme
        public let journey: Journey
        public let species: Species
        var creatureName: String

        public init(theme: SpeciesTheme, journey: Journey, species: Species) {
            self.theme = theme
            self.journey = journey
            self.species = species
            // Verbatim, not re-cased. The catalog stores each locale's own
            // correct casing - English common names are sentence case
            // ("Goldfish", "Giant squid"), and capitalizing per word here
            // would mangle the other eight locales rather than help them.
            // The first letter is already capital in every catalog that
            // capitalizes at all, which is all the prefill needs.
            self.creatureName = species.displayName
            #if DEBUG
            // App Store "meet your fish" capture (02_Meet): show a chosen name rather than the
            // species default, so the frame reads as a personalized creature. The naming
            // ScrollView has no scroll-to-dismiss, so typing the name in the UI test would leave
            // the keyboard covering the Confirm CTA — prefilling here (under the same flag that
            // already suppresses auto-focus) keeps the frame clean and deterministic.
            //
            // Screenshot capture only. The marketing video used to walk this same flow and needed
            // a different name here, but its new-tank beat was cut — the video now opens on a
            // creature mid-growth, so nothing in it reaches this screen.
            if UITestLaunchArgument.screenshotMeet.isEnabled {
                // Matches the dev roster's koi. A real nishikigoi variety name rather than a pet
                // name, which is the point of naming a koi at all — and the flow the capture walks
                // ends on the koi, so this has to move with it if that pick ever changes.
                self.creatureName = "Kohaku"
            }
            #endif
        }

        var canConfirm: Bool {
            !creatureName.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case confirmTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case confirmed(theme: SpeciesTheme, journey: Journey, species: Species, name: String)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                return .none

            case .confirmTapped:
                guard state.canConfirm else { return .none }
                let trimmed = state.creatureName.trimmingCharacters(in: .whitespaces)
                return .send(.delegate(.confirmed(
                    theme: state.theme,
                    journey: state.journey,
                    species: state.species,
                    name: trimmed
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            // Journey rides along on both, and it matters most on the confirm:
            // this is the flow's terminal step, the journey is picked two steps
            // back, and no tank exists yet whose id could join these events to
            // the `tank_created` that does report it. Without it the funnel can
            // count how many people finish, but not which scene they finished
            // with - and the scene is the one axis of the flow the catalog keeps
            // adding to.
            let journeyID: AnalyticsValue = .string(state.journey.id)
            switch action {
            case .onLoad:
                return [
                    .screen(.themePickerNaming),
                    .track(.init(
                        id: .themePickerNamingViewed,
                        properties: [
                            .speciesId: .string(state.species.id),
                            .journeyId: journeyID,
                        ]
                    )),
                ]

            case .confirmTapped:
                guard state.canConfirm else { return [] }
                return [.track(.init(
                    id: .themePickerConfirmed,
                    properties: [
                        .theme:     .string(state.theme.analyticsName),
                        .speciesId: .string(state.species.id),
                        .journeyId: journeyID,
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct CreatureNamingView: View {

    @Bindable var store: StoreOf<CreatureNamingFeature>

    /// Observed here and threaded into the water background so its ambient
    /// particle layer honors Reduce Motion. Render-side only — the backdrop is
    /// decorative, so there's no reducer surface for it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<CreatureNamingFeature>) {
        self.store = store
    }

    public var body: some View {
        // The scene chosen earlier in the flow — rides along in this step's
        // state, and drives both the backdrop and the over-water text color.
        ScrollView {
            CreatureNamingScreenContent(store: store)
        }
        .background {
            NewTankFlowBackground(journey: store.journey, reduceMotion: reduceMotion)
        }
        // Title lives in the content (below) as a `sceneOverlayForegroundStyle`
        // Text — the large nav title can't be recolored over the water. The bar
        // keeps just the back chevron.
        .navigationBarTitleDisplayMode(.inline)
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(journeyID: store.journey.id)
        .onLoad { store.send(.onLoad) }
    }
}

struct CreatureNamingScreenContent: View {

    @Bindable var store: StoreOf<CreatureNamingFeature>

    /// Auto-focuses the name field so the keyboard is up the moment the step opens.
    @FocusState private var isNameFocused: Bool

    var body: some View {
        VStack(spacing: 28) {
            title
            header
            nameField
            confirmButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .onAppear {
            #if DEBUG
            // Screenshot capture ("meet your fish" frame): skip the auto-focus so no keyboard
            // covers the Confirm CTA — the captured shot shows the full hero + name + CTA.
            if UITestLaunchArgument.screenshotMeet.isEnabled { return }
            #endif
            // Focus a beat after the push so the keyboard reliably animates in — setting
            // @FocusState mid-transition is dropped by SwiftUI on a freshly pushed screen.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                isNameFocused = true
            }
        }
    }

    // Screen title moved out of the nav bar so it runs through
    // `sceneOverlayForegroundStyle` (the large nav title couldn't be recolored
    // over the water).
    private var title: some View {
        Text("ThemePicker.Step.Naming.Title", bundle: .module)
            .font(.largeTitle.bold())
            .sceneOverlayForegroundStyle()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var header: some View {
        VStack(spacing: 16) {
            creatureImage
            Text(store.species.scientificName)
                .font(.subheadline.italic())
                .sceneOverlayForegroundStyle(secondary: true)
            Text("ThemePicker.Step.Naming.Subtitle", bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var creatureImage: some View {
        Group {
            if let art = store.species.image(.hero) {
                art
                    .resizable()
                    .scaledToFit()
                    .padding(12)
            } else {
                Image(systemName: store.species.symbolPlaceholder)
                    .font(.system(size: 64, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 120, height: 120)
        .background {
            Circle().fill(.tertiary)
        }
        .accessibilityHidden(true)
    }

    private var nameField: some View {
        // `prompt:` plus a label closure rather than the title parameter — see
        // the note on Feedback's message field: the title overload takes no
        // `bundle:`, `String(localized:)` would read the process language
        // rather than the environment locale, and an empty `""` title gets
        // extracted into the catalog as a junk key.
        TextField(
            text: $store.creatureName,
            prompt: Text("ThemePicker.Naming.Placeholder", bundle: .module)
        ) {
            Text("ThemePicker.Naming.Placeholder", bundle: .module)
        }
        .textFieldStyle(.roundedBorder)
        .font(.title3)
        .multilineTextAlignment(.center)
        .submitLabel(.done)
        .focused($isNameFocused)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameField)
    }

    private var confirmButton: some View {
        // Translucent clear-glass CTA over the water (the style owns the
        // font / width / padding / white label).
        Button {
            store.send(.confirmTapped)
        } label: {
            Text("ThemePicker.CTA.Confirm", bundle: .module)
        }
        .glassButtonStyle()
        .disabled(!store.canConfirm)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameConfirm)
    }
}
