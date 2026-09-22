import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Species-selection step in the new-tank flow.
///
/// Pushed onto the parent `NavigationStack` after `JourneyPickerFeature`
/// emits `.delegate(.journeySelected)`. The system back chevron handles
/// popping back to the journey step. On Continue this feature emits
/// `.delegate(.speciesSelected(theme:journey:species:))` carrying the theme
/// and journey through so the parent can construct the next step
/// (`CreatureNamingFeature`) without walking the path back to find them.
@Reducer
public struct SpeciesPickerFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme
        public let journey: Journey
        var availableSpecies: [Species]
        var selectedSpecies: Species?
        /// App-wide premium entitlement, read for analytics only: nothing on this step is
        /// locked, since the theme was chosen a step back. Every step of the new-tank flow
        /// reports the tier, so the funnel can be read per tier end to end.
        @Shared(.iapEntitlements) var entitlement: Entitlement

        /// `preselectedSpecies` seeds the selection from outside the flow -
        /// the Gallery's "raise this one next" CTA carries a species across the
        /// tab boundary, and it should be the one already checked when the user
        /// arrives here. Defaulted so every existing call site is unaffected.
        ///
        /// An out-of-theme species is dropped rather than trusted: this screen
        /// lists `species(in: theme)`, so keeping it would check a row that is
        /// not on screen and could hand the naming step a theme and a species
        /// that do not belong together. Falling through to `nil` leaves the step
        /// on no selection, which is where it opens for everybody who did not
        /// arrive carrying a creature.
        public init(
            theme: SpeciesTheme,
            journey: Journey,
            preselectedSpecies: Species? = nil
        ) {
            self.theme = theme
            self.journey = journey
            self.availableSpecies = []
            self.selectedSpecies = preselectedSpecies.flatMap { $0.theme == theme ? $0 : nil }
        }

        /// Set when Continue is tapped with no creature chosen, cleared by the
        /// next choice. See `ThemePickerFeature.State.selectionMissing` for why
        /// this is a message rather than a disabled button.
        var selectionMissing: Bool = false

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize `Hashable` through the
        // wrapper. Hash the wrapped entitlement value (what the synthesized `==` already
        // compares) with the rest - same shape as `JourneyPickerFeature.State`.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(theme)
            hasher.combine(journey)
            hasher.combine(availableSpecies)
            hasher.combine(selectedSpecies)
            hasher.combine(selectionMissing)
            hasher.combine(entitlement)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case speciesLoaded([Species])
        case speciesTapped(Species)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case speciesSelected(theme: SpeciesTheme, journey: Journey, species: Species)
    }

    @Dependency(\.speciesRepository) var speciesRepository

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                let species = speciesRepository.species(in: state.theme)
                return .send(.speciesLoaded(species))

            case let .speciesLoaded(species):
                state.availableSpecies = species
                // **No fallback to the first row.** It used to end `?? species.first`
                // so Continue was reachable in one tap, and that is the same trade
                // the theme and scene steps made: an answer the app supplies on the
                // user's behalf, checked and highlighted, indistinguishable at a
                // glance from one they chose. It mattered most here - this is the
                // step where the creature is picked, and the creature is the whole
                // product. A tap through without reading adopted whichever animal
                // happens to lead the roster.
                //
                // What survives is the *re-resolution*, which is a different job:
                // it drops a preselection the catalog no longer contains (a stale
                // id would otherwise stay selected with no row on screen to show
                // it), keeps a tap that landed before the list resolved, and
                // normalises to the catalog's own instance rather than the
                // caller's copy.
                state.selectedSpecies = state.selectedSpecies
                    .flatMap { selected in species.first { $0.id == selected.id } }
                return .none

            case let .speciesTapped(species):
                state.selectedSpecies = species
                state.selectionMissing = false
                return .none

            case .continueTapped:
                guard let species = state.selectedSpecies else {
                    state.selectionMissing = true
                    return .none
                }
                state.selectionMissing = false
                return .send(.delegate(.speciesSelected(
                    theme: state.theme,
                    journey: state.journey,
                    species: species
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            // The journey was picked one step back and is carried in state, so
            // every step from here on names it. It is the one selection in this
            // flow that nothing downstream can recover: theme is derivable from
            // species at query time, but a theme holds two to five journeys, and
            // no tank exists yet whose id could join these events to the
            // `tank_created` that does report the journey. Dropping it here is
            // what makes per-journey drop-off unanswerable.
            let journeyID: AnalyticsValue = .string(state.journey.id)
            // The tier rides every step for the same reason, and is read off the shared slice
            // rather than inferred from the theme: Freshwater is picked from both tiers.
            let isPremium: AnalyticsValue = .bool(state.entitlement.isPremium)
            switch action {
            case .onLoad:
                return [
                    .screen(.themePickerSpecies),
                    .track(.init(
                        id: .themePickerSpeciesViewed,
                        properties: [
                            .theme:     .string(state.theme.analyticsName),
                            .journeyId: journeyID,
                            .isPremium: isPremium,
                        ]
                    )),
                ]

            case let .speciesTapped(species):
                return [.track(.init(
                    id: .themePickerSpeciesSelected,
                    properties: [
                        .speciesId: .string(species.id),
                        .journeyId: journeyID,
                        .isPremium: isPremium,
                    ]
                ))]

            case .continueTapped:
                guard let species = state.selectedSpecies else {
                    // The price of dropping this step's fallback, counted - see the
                    // theme step's own blocked event. It carries the journey like
                    // every other step here, so a refusal is readable against the
                    // scene the reader is looking at.
                    return [.track(.init(
                        id: .themePickerSpeciesContinueBlocked,
                        properties: [
                            .theme:     .string(state.theme.analyticsName),
                            .journeyId: journeyID,
                            .isPremium: isPremium,
                        ]
                    ))]
                }
                return [.track(.init(
                    id: .themePickerSpeciesContinued,
                    properties: [
                        .speciesId: .string(species.id),
                        .journeyId: journeyID,
                        .isPremium: isPremium,
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct SpeciesPickerView: View {

    @Bindable var store: StoreOf<SpeciesPickerFeature>

    /// Observed here and threaded into the water background so its ambient
    /// particle layer honors Reduce Motion. Render-side only — the backdrop is
    /// decorative, so there's no reducer surface for it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<SpeciesPickerFeature>) {
        self.store = store
    }

    public var body: some View {
        // The scene chosen earlier in the flow — rides along in this step's
        // state, and drives both the backdrop and the over-water text color.
        VStack(spacing: 0) {
            ScrollView {
                SpeciesPickerScreenContent(store: store)
            }
            SpeciesPickerContinueBar(store: store)
        }
        .background {
            NewTankFlowBackground(journey: store.journey, reduceMotion: reduceMotion)
        }
        // Inline nav title, never a large one: `toolbarColorScheme` recolors an
        // *inline* title together with the back chevron - which is what
        // `sceneOverlayNavigationBarStyle` below drives - while a large title
        // ignores it and stays black over dark water. The title used to live in
        // the content for exactly that reason, and it cost a ~53pt largeTitle
        // block on a screen whose content already overflows every phone. Inline
        // buys that back and puts the title where the HIG expects it.
        .navigationTitle(Text("ThemePicker.Step.Species.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(journeyID: store.journey.id)
        .onLoad { store.send(.onLoad) }
    }
}

struct SpeciesPickerScreenContent: View {

    @Bindable var store: StoreOf<SpeciesPickerFeature>

    var body: some View {
        VStack(spacing: 28) {
            header
            speciesList
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        // Only the subtitle now - the screen title is the inline nav title (see
        // the view above). `ThemePickerScreenContent.header` carries the why.
        Text("ThemePicker.Step.Species.Subtitle", bundle: .module)
            .font(.body)
            .sceneOverlayForegroundStyle(secondary: true)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var speciesList: some View {
        VStack(spacing: 12) {
            ForEach(store.availableSpecies, id: \.id) { species in
                SpeciesCell(
                    species: species,
                    isSelected: store.selectedSpecies?.id == species.id,
                    onTap: { store.send(.speciesTapped(species)) }
                )
            }
        }
    }

}

/// The step's primary action, pinned to the bottom safe area rather than sitting
/// at the end of the scroll, with the step's validation line above it.
/// `ThemePickerContinueBar` carries the reasoning - why pinned rather than a
/// nav-bar item, why the scroll view ends here instead of running under it, why
/// the message belongs in the bar, and why it is a view of its own rather than
/// an inline closure.
struct SpeciesPickerContinueBar: View {

    @Bindable var store: StoreOf<SpeciesPickerFeature>

    var body: some View {
        VStack(spacing: 10) {
            if store.selectionMissing {
                NewTankFlowValidationLabel(
                    key: "ThemePicker.Step.Species.Validation.NoSpecies",
                    accessibilityID: AccessibilityID.CreateTank.speciesValidation
                )
            }
            // Translucent clear-glass CTA over the water (the style owns the
            // font / width / padding / white label).
            Button {
                store.send(.continueTapped)
            } label: {
                Text("ThemePicker.CTA.SpeciesContinue", bundle: .module)
            }
            // Accent-tinted, like every other CTA carrying the attention pulse. A clear
            // capsule takes its colour from what is behind it, and behind this is the
            // water - so the one control moving the screen forward ended up with no
            // colour of its own. The two travel together now: if it pulses, it is tinted.
            .glassButtonStyle(tint: .accentColor)
            // Live rather than `.disabled`, for the reason the theme step's is. The
            // comment here used to call this "the one step that arrives disabled",
            // which was true for a frame and then not: the load ended
            // `?? species.first`, so a creature checked itself the moment the roster
            // resolved. Now nothing does, and the button says what it wants instead.
            .accessibilityIdentifier(AccessibilityID.CreateTank.speciesContinue)
        }
        .padding(.horizontal, 20)
        // Asymmetric on purpose: above is the scroll view's clipped edge, which
        // wants only enough of a gap to read as a separation, while below is the
        // tab bar's floating capsule - at 8pt the CTA and the tab bar looked like
        // one stacked control. 20 matches the flow's horizontal inset, so the
        // button sits in the same margin on three sides.
        .padding(.top, 12)
        .padding(.bottom, 20)
    }
}

// MARK: - Species cell

private struct SpeciesCell: View {

    let species: Species
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                creatureThumbnail
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    species.displayNameText
                        .font(.headline)
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text(species.scientificName)
                        .font(.subheadline.italic())
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Radio lives in the outer HStack (not the title row) so it's
                // vertically centered against the whole card. The scientific-name
                // line's `maxWidth: .infinity` keeps the text column filling the
                // width, pushing this to the trailing edge; the HStack's default
                // `.center` alignment centers it. Unselected adapts to the scene
                // like the over-water text (white over dark scenes, dark over the
                // bright ones); selected stays the accent tint.
                Group {
                    if isSelected {
                        Image(systemName: "circle.inset.filled")
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Image(systemName: "circle")
                            .sceneOverlayForegroundStyle(secondary: true)
                    }
                }
                .font(.title2)
                .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The species' own tint, as a wash over the glass rather than a fill.
            // This step is the one where the water cannot differentiate anything
            // - theme and journey are both already picked, so every row shares
            // one scene - so the colour has to come from the species. See
            // `Species.rowTint` for how the 32 colours are picked, and why they
            // are authored rather than sampled from the art.
            //
            // Translucent, and that is the requirement rather than a compromise:
            // the whole flow is built on water the user can see moving, and a
            // solid row is a hole punched in it. `Species.rowTintOpacity` is the
            // strength; the tint sits between the glass and the content so the
            // particles still drift through.
            .background {
                species.rowTint
                    .opacity(Species.rowTintOpacity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            // Translucent clear Liquid Glass (iOS 26) over the water — matches
            // the tank's bars/pills so the scene reads through the card; the
            // selection stroke overlay below still marks the chosen species.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true, clear: true)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                        lineWidth: isSelected ? 2 : 0.5
                    )
            }
            // Full-card hit region — the glass fill (unlike an opaque material
            // background) isn't hit-testable across the empty part of the
            // full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.CreateTank.species(species.id))
    }

    @ViewBuilder
    private var creatureThumbnail: some View {
        Group {
            if let art = species.image(.hero) {
                art
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 56, height: 56)
    }
}
