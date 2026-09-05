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
            //
            // Clamped for the same reason a typed name is. Today no localized
            // species name comes close - the longest is 25 Characters against a
            // 32 limit - so this never fires; it is here so a future species
            // with a long name in some locale can't hand the user a prefill the
            // field would then refuse to extend.
            self.creatureName = String(species.displayName.prefix(Tank.companionNameMaxLength))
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

        /// Internal - shortens `creatureName` to the cap. Dispatched by the
        /// binding case as an *effect* rather than clamping inline, and that
        /// indirection is the whole fix: see the note there.
        case enforceNameLimit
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
            // Over-long input is let INTO state and shortened one turn later,
            // rather than clamped inline here. That looks like the long way
            // round and is the only thing that works.
            //
            // Clamping inline runs re-entrantly inside the `TextField`'s own
            // setter: `BindingReducer()` is applying the write the field just
            // made, so shortening the value there mutates it underneath a field
            // that has not finished committing its text and will overwrite it
            // when the call returns. The state ends up correct and the field
            // does not, which is exactly what shipped - a counter reading 32/32
            // above a field holding forty-odd characters. The net state change
            // is also 32 -> 33 -> 32 within one transaction, so observation sees
            // no change and nothing re-renders to correct it either.
            //
            // Hopping through `.run` puts the shortening in a later transaction,
            // after the setter's stack has unwound, so the field is between
            // edits and takes the new value. The over-long character exists for
            // one turn - not a frame the user sees, but it is why the commit
            // paths clamp defensively too: a paste followed immediately by
            // Confirm can outrun this.
            case .binding(\.creatureName):
                guard state.creatureName != Tank.sanitizedCompanionName(state.creatureName) else {
                    return .none
                }
                return .run { send in await send(.enforceNameLimit) }

            // Length is counted in Characters (grapheme clusters), so an emoji or
            // a flag costs the user one, which is what they see on screen.
            // Newlines go too: the field wraps, so its return key inserts one.
            case .enforceNameLimit:
                state.creatureName = Tank.sanitizedCompanionName(state.creatureName)
                return .none

            case .binding:
                return .none

            case .onLoad:
                return .none

            case .confirmTapped:
                guard state.canConfirm else { return .none }
                // Clamped again here, not just trusted from the binding path:
                // the shortening above lands a turn later, so a paste followed
                // straight away by Confirm can commit before it runs. Prefix
                // first, then trim, so the committed name is what the field was
                // showing rather than a longer string trimmed down to the cap.
                let trimmed = Tank.sanitizedCompanionName(state.creatureName)
                    .trimmingCharacters(in: .whitespaces)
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
            VStack(spacing: 6) {
                nameField
                characterCount
            }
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
            prompt: Text("ThemePicker.Naming.Placeholder", bundle: .module),
            // Vertical, so the field WRAPS instead of scrolling - the same fix
            // the rename field needed, for the same reason. At `.title3` a
            // 32-character name is ~350 pt against ~337 of field, so it only
            // just overflows on one line; the point is that it never hides the
            // tail behind a cursor.
            axis: .vertical
        ) {
            Text("ThemePicker.Naming.Placeholder", bundle: .module)
        }
        .lineLimit(1...3)
        .textFieldStyle(.roundedBorder)
        .font(.title3)
        .multilineTextAlignment(.center)
        // Matching the rename field, which has always set both. A creature name
        // is a proper noun, so autocorrect has nothing useful to offer and a lot
        // to mangle - and with a hard cap in play it is worse than useless, since
        // a correction can swap the text wholesale for something a different
        // length while the field is mid-edit.
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled(true)
        // The key reads "Done" rather than the bare return arrow a wrapping field
        // gets by default. It does not submit - see `dismissesOnReturn` below for
        // what actually happens when it is pressed.
        .submitLabel(.done)
        .focused($isNameFocused)
        .dismissesOnReturn(text: store.creatureName, focus: $isNameFocused)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameField)
    }

    /// Says why the keyboard stops responding at 32 characters. The reducer
    /// clamps the binding, so typing past the cap is already a no-op - which is
    /// correct and, without this, indistinguishable from a stuck field.
    ///
    /// Trailing-aligned under a centered field, which is the usual place for one
    /// and keeps it out of the way of the name itself.
    private var characterCount: some View {
        CharacterCountLabel(
            count: store.creatureName.count,
            limit: Tank.companionNameMaxLength
        )
        // The naming step renders over the water scene, so the counter takes the
        // same adaptive treatment as this screen's other supporting text rather
        // than a plain `.secondary`, which is unreadable on the bright journeys.
        .sceneOverlayForegroundStyle(secondary: true)
        .frame(maxWidth: .infinity, alignment: .trailing)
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
