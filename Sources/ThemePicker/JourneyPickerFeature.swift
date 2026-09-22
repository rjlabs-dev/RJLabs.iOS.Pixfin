import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Journey-selection step in the new-tank flow.
///
/// Pushed onto the parent `NavigationStack` after `ThemePickerFeature` emits
/// `.delegate(.themeSelected)`. The system back chevron handles popping back
/// to the theme step. On Continue this feature emits
/// `.delegate(.journeySelected(theme:journey:))` carrying both values through
/// so the parent can construct the next step (`SpeciesPickerFeature`)
/// without walking the path back to find them.
///
/// The locked-card UX is dead code today and kept deliberately, so v1.1+ can
/// introduce premium journeys under a free theme without re-wiring the feature.
/// Two things make it unreachable: opening the flow at all requires premium
/// (`PremiumGate.allowsNewTank`), and premium unlocks every journey. It mirrors
/// `ThemePickerFeature`'s `.subscribePromptTapped` flow exactly - including
/// where that delegate now goes, which is nowhere: the navigation stack handles
/// both as explicit no-ops, since there is no longer a paywall inside the app to
/// hand off to.
@Reducer
public struct JourneyPickerFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        public let theme: SpeciesTheme
        var availableJourneys: [Journey]
        var selectedJourney: Journey?
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates). Reading the shared slice
        /// means a paywall purchase unlocks this picker in place, with no
        /// parent plumbing and no per-screen StoreKit read.
        ///
        /// Read for analytics, where `is_premium` means the standing tier, and
        /// with the grace flag below for whether a journey is pickable.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Whether this session was let past the hard paywall without paying -
        /// an existing user seeing out the tank they had running. See
        /// `PremiumGate`.
        @Shared(.premiumGrace) var premiumGrace: Bool

        /// Whether every journey is pickable. See `ThemePickerFeature.State`'s
        /// twin of this for why it reads the gate rather than the entitlement,
        /// which matters more here than there: this step is the one designed to
        /// grow a locked card that a *free-theme* user can meet, so the day it
        /// stops being dead code is the day the distinction becomes load-bearing.
        var unlocksPremium: Bool {
            PremiumGate.unlocksPremium(entitlement: entitlement, graceGranted: premiumGrace)
        }

        /// Set when Continue is tapped with no scene chosen, cleared by the next
        /// choice. See `ThemePickerFeature.State.selectionMissing` for why this
        /// is a message rather than a disabled button.
        var selectionMissing: Bool = false

        public init(
            theme: SpeciesTheme,
            selectedJourney: Journey? = nil
        ) {
            self.theme = theme
            self.availableJourneys = []
            self.selectedJourney = selectedJourney
        }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(theme)
            hasher.combine(availableJourneys)
            hasher.combine(selectedJourney)
            hasher.combine(selectionMissing)
            hasher.combine(entitlement)
            hasher.combine(premiumGrace)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case journeyTapped(Journey)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case journeySelected(theme: SpeciesTheme, journey: Journey)
        case subscribePromptTapped(journey: Journey)
    }

    @Dependency(\.journeyRepository) var journeyRepository

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                // Repository lookup is synchronous (pure read-only catalog);
                // entitlement gating reads the app-wide @Shared slice, so
                // there's nothing async left to resolve.
                state.availableJourneys = journeyRepository.journeys(in: state.theme)
                return .none

            case let .journeyTapped(journey):
                if journey.isPremium && !state.unlocksPremium {
                    return .send(.delegate(.subscribePromptTapped(journey: journey)))
                }
                state.selectedJourney = journey
                // A refused tap leaves it standing, for the reason the theme
                // step's does: nothing Continue could act on has been chosen.
                state.selectionMissing = false
                return .none

            case .continueTapped:
                guard let journey = state.selectedJourney else {
                    state.selectionMissing = true
                    return .none
                }
                state.selectionMissing = false
                return .send(.delegate(.journeySelected(
                    theme: state.theme,
                    journey: journey
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.themePickerJourney),
                    .track(.init(
                        id: .themePickerJourneyViewed,
                        properties: [
                            .theme:     .string(state.theme.analyticsName),
                            .isPremium: .bool(state.entitlement.isPremium),
                        ]
                    )),
                ]

            case let .journeyTapped(journey):
                // Mirrors the reducer's gate, so a tap can never select a journey
                // and report itself locked. `is_premium` below is a different
                // question and stays the standing tier - see `ThemePickerFeature`.
                if journey.isPremium && !state.unlocksPremium {
                    return [.track(.init(
                        id: .themePickerJourneyLocked,
                        properties: [
                            .theme:     .string(state.theme.analyticsName),
                            .journeyId: .string(journey.id),
                        ]
                    ))]
                }
                return [.track(.init(
                    id: .themePickerJourneySelected,
                    properties: [
                        .theme:     .string(state.theme.analyticsName),
                        .journeyId: .string(journey.id),
                        .isPremium: .bool(state.entitlement.isPremium),
                    ]
                ))]

            case .continueTapped:
                guard let journey = state.selectedJourney else {
                    // The price of dropping this step's seed, counted - see the
                    // theme step's own blocked event. It carries `theme` because
                    // that is the one thing already decided when it fires, and
                    // scene rosters differ in size: three journeys to choose from
                    // is a different ask from eight.
                    return [.track(.init(
                        id: .themePickerJourneyContinueBlocked,
                        properties: [
                            .theme:     .string(state.theme.analyticsName),
                            .isPremium: .bool(state.entitlement.isPremium),
                        ]
                    ))]
                }
                // The tier on the step's exit as well as its entry, so the step's own
                // drop-off splits by tier (see `ThemePickerFeature`'s continue).
                return [.track(.init(
                    id: .themePickerJourneyContinued,
                    properties: [
                        .theme:     .string(state.theme.analyticsName),
                        .journeyId: .string(journey.id),
                        .isPremium: .bool(state.entitlement.isPremium),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct JourneyPickerView: View {

    @Bindable var store: StoreOf<JourneyPickerFeature>

    /// Observed here and threaded into the water background so its ambient
    /// particle layer honors Reduce Motion. Render-side only — the backdrop is
    /// decorative, so there's no reducer surface for it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<JourneyPickerFeature>) {
        self.store = store
    }

    public var body: some View {
        // The *selected* scene, resolved once for both the backdrop and the
        // text-color decision — tapping a scene swaps the water AND re-tints the
        // chrome live.
        //
        // **Before a scene is chosen it shows the chosen theme's default water,
        // deliberately - not the Still Water the theme step falls back to.** The
        // two steps differ in what the user has actually decided: on the theme
        // step nothing is settled, so neutral water is the only honest backdrop,
        // while here a biome *is* settled, so its water is both honest and what
        // keeps the flow reading as one continuous journey. The rows still
        // preview each scene individually; the backdrop says which biome you are
        // in, and the rows say which part of it.
        let journey = store.selectedJourney ?? NewTankFlowScene.journey(forTheme: store.theme)
        return VStack(spacing: 0) {
            ScrollView {
                JourneyPickerScreenContent(store: store)
            }
            JourneyPickerContinueBar(store: store)
        }
        .background {
            NewTankFlowBackground(journey: journey, reduceMotion: reduceMotion)
        }
        // Inline nav title, never a large one: `toolbarColorScheme` recolors an
        // *inline* title together with the back chevron - which is what
        // `sceneOverlayNavigationBarStyle` below drives - while a large title
        // ignores it and stays black over dark water. The title used to live in
        // the content for exactly that reason, and it cost a ~53pt largeTitle
        // block on a screen whose content already overflows every phone. Inline
        // buys that back and puts the title where the HIG expects it.
        .navigationTitle(Text("JourneyPicker.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(journeyID: journey.id)
        .onLoad { store.send(.onLoad) }
    }
}

struct JourneyPickerScreenContent: View {

    @Bindable var store: StoreOf<JourneyPickerFeature>

    var body: some View {
        VStack(spacing: 28) {
            header
            journeyList
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        // Only the subtitle now - the screen title is the inline nav title (see
        // the view above). `ThemePickerScreenContent.header` carries the why.
        Text("JourneyPicker.Subtitle", bundle: .module)
            .font(.body)
            .sceneOverlayForegroundStyle(secondary: true)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var journeyList: some View {
        VStack(spacing: 12) {
            ForEach(store.availableJourneys, id: \.id) { journey in
                JourneyCell(
                    journey: journey,
                    isSelected: store.selectedJourney?.id == journey.id,
                    isLocked: journey.isPremium && !store.state.unlocksPremium,
                    onTap: { store.send(.journeyTapped(journey)) }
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
struct JourneyPickerContinueBar: View {

    @Bindable var store: StoreOf<JourneyPickerFeature>

    var body: some View {
        VStack(spacing: 10) {
            if store.selectionMissing {
                NewTankFlowValidationLabel(
                    key: "JourneyPicker.Validation.NoScene",
                    accessibilityID: AccessibilityID.CreateTank.journeyValidation
                )
            }
            // Translucent clear-glass CTA over the water (the style owns the
            // font / width / padding / white label).
            Button {
                store.send(.continueTapped)
            } label: {
                Text("JourneyPicker.CTA.Continue", bundle: .module)
            }
            // Accent-tinted, like every other CTA carrying the attention pulse. A clear
            // capsule takes its colour from what is behind it, and behind this is the
            // water - so the one control moving the screen forward ended up with no
            // colour of its own. The two travel together now: if it pulses, it is tinted.
            .glassButtonStyle(tint: .accentColor)
            // Live rather than `.disabled`, for the reason the theme step's is.
            .accessibilityIdentifier(AccessibilityID.CreateTank.journeyContinue)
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

// MARK: - Journey cell

private struct JourneyCell: View {

    let journey: Journey
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void

    /// Read here rather than inherited through `sceneOverlayForegroundStyle`,
    /// because the tile's glyph decides against the tile's own water - see
    /// `glyphColor`.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // This scene's own water, at the same fixed progress the flow's backdrop
        // renders - so the row previews what picking it produces. The theme step
        // does the same thing one level up; here the journey is the row, so
        // there is nothing to resolve.
        let keyframe = journey.keyframe(atProgress: NewTankFlowScene.progress)

        return Button(action: onTap) {
            HStack(spacing: 16) {
                journeyIcon
                    .frame(width: 56, height: 56)
                    // The scene swatch. It matters more here than on the theme
                    // step: within one theme the rows differ *only* by scene, and
                    // two of them can share a palette outright - Freshwater's
                    // `freshwater-drift` and `quiet-pond` both draw the theme
                    // gradient and are told apart by their hue ramp alone, which
                    // is why the keyframe's `hueShiftDegrees` rides along rather
                    // than being dropped as decoration. Without it those two
                    // tiles would be identical.
                    .background {
                        TankWaterGradient(
                            palette: NewTankFlowScene.swatchPalette(keyframe),
                            hueShiftDegrees: keyframe.hueShiftDegrees
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(journey.displayNameKey), bundle: .sharedUI)
                        .font(.headline)
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text(LocalizedStringKey(journey.descriptionKey), bundle: .sharedUI)
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isLocked {
                        Text("JourneyPicker.Locked.Subtitle", bundle: .module)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.top, 2)
                    }
                }

                // Radio / lock lives in the outer HStack (not the title row) so
                // it's vertically centered against the whole card rather than
                // pinned to the title. The description's `maxWidth: .infinity`
                // keeps the text column filling the width, pushing this to the
                // trailing edge; the HStack's default `.center` alignment centers it.
                trailingIndicator
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The same water as the tile, at wash strength. The card carries its
            // label on the tint and the tile does not, which is the whole reason
            // one is a wash and the other is the scene at full strength - see
            // `SpeciesTheme.underTextTintOpacity`.
            //
            // Deliberately NOT dimmed for a locked scene: the premium journeys
            // are the pitch, and a picker that greys out the thing it is selling
            // is selling it worse.
            .background {
                TankWaterGradient(
                    palette: NewTankFlowScene.swatchPalette(keyframe),
                    hueShiftDegrees: keyframe.hueShiftDegrees
                )
                .opacity(SpeciesTheme.underTextTintOpacity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            // Translucent clear Liquid Glass (iOS 26) over the water — matches
            // the tank's bars/pills so the scene reads through the card; the
            // selection stroke overlay below still marks the chosen scene.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true, clear: true)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            }
            // Full-card hit region — the glass fill (unlike the old opaque
            // material background) isn't hit-testable across the empty part of
            // the full-width frame, so a tap off the text would otherwise miss.
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.CreateTank.journey(journey.id))
    }

    private var journeyIcon: some View {
        Image(systemName: symbolName)
            .font(.system(size: 28, weight: .regular))
            // Decided against this row's own water rather than accent-tinted:
            // the tile underneath is the scene itself, and accent-blue on
            // `deep-sea-descent`'s navy or `tropical-reef-swim`'s turquoise is
            // the glyph disappearing into its own swatch.
            .foregroundStyle(glyphColor)
            .symbolRenderingMode(.hierarchical)
            .opacity(isLocked ? 0.6 : 1.0)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var trailingIndicator: some View {
        if isLocked {
            Image(systemName: "lock.fill")
                .font(.title3)
                .foregroundStyle(.tint)
        } else if isSelected {
            Image(systemName: "circle.inset.filled")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
        } else {
            // Unselected radio adapts to the scene like the over-water text —
            // white over the dark scenes, dark over the bright ones.
            Image(systemName: "circle")
                .font(.title2)
                .sceneOverlayForegroundStyle(secondary: true)
        }
    }

    /// Dark-vs-white for the tile's glyph, decided from **this row's** water.
    /// `SceneOverlay.isBrightInLightMode` is the app's existing answer for that
    /// journey, already validated against the same water rendered full-screen -
    /// and here it has to be per-row, because a theme's scenes are not all the
    /// same brightness (the reef ships a bright daytime swim and a moonlit
    /// night in the same list).
    ///
    /// Deliberately **not** `sceneOverlayForegroundStyle()`, which is the right
    /// tool for chrome sitting on *glass*: it forces the dark treatment whenever
    /// the glass fallback is showing, because that fallback is an opaque light
    /// panel. This tile is a gradient and renders identically either way, so
    /// borrowing that rule would put a dark glyph on the night scenes for every
    /// Reduce Transparency user in Light mode.
    private var glyphColor: Color {
        colorScheme == .light && SceneOverlay.isBrightInLightMode(journeyID: journey.id)
            ? .primary
            : .white
    }

    private var strokeColor: Color {
        if isSelected { return .accentColor }
        if isLocked   { return .accentColor.opacity(0.5) }
        return .secondary.opacity(0.2)
    }

    private var strokeWidth: CGFloat {
        isSelected ? 2 : (isLocked ? 1 : 0.5)
    }

    /// Particle-kind hint icon — gives the journey card a quick visual cue
    /// for the kind of ambient layer the user is choosing (bubbles vs.
    /// baitfish vs. bioluminescence). Falls back to a generic wave symbol
    /// if a future journey ships with no particle layer.
    ///
    /// **It reads the *last* keyframe rather than the first.** Every shipped
    /// journey holds one particle kind end to end, so today the two are the
    /// same lookup and this is a no-op. It was not always: `dragon-gate` briefly
    /// opened on a still pond drifting `.pollen` before switching to the falls,
    /// which made the ends disagree — `first` advertised the quiet opening,
    /// `last` the payoff the card is selling. That opening was cut, but reading
    /// the payoff end is still the right rule for whatever ships next.
    ///
    /// Symbols are kept distinct from their nearest neighbour rather than
    /// merely apt, and *neighbour* means within one picker, which only ever
    /// shows a single theme's journeys: `.duckweed` takes the *circled* leaf so
    /// it cannot be confused with `.leaves`, and `.snow` takes the weather cloud
    /// while `.marineSnow` keeps the bare flake — which is the real distinction
    /// between those two kinds anyway. `.lilypetal` is the one deliberate near-
    /// duplicate: `camera.macro` is the symbol set's only flower and `.petals`
    /// has it, so Amazon's petal takes the circled variant. The two are petals
    /// in different themes and never share a picker.
    private var symbolName: String {
        JourneyParticleSymbol.name(for: journey.keyframes.last?.particleConfig?.kind)
    }
}

/// Particle-kind → SF Symbol for the journey card's hint icon.
///
/// Lifted out of the cell and left non-private **so it can be tested**. A name
/// that is not a real SF Symbol renders as nothing at all: no crash, no warning,
/// just a blank square on the card. `sunset-reef` shipped exactly that with a
/// guessed `chain.fill`, which does not exist. `JourneyPickerSymbolTests` now
/// resolves every case, so the next guess fails a test instead of a screen.
///
/// Symbols are kept distinct from their nearest neighbour rather than merely
/// apt, and *neighbour* means within one picker, which only ever shows a single
/// theme's journeys.
///
/// **Keyed by particle kind, but a kind that belongs to one scene may take that
/// scene's icon rather than a description of itself.** `.moonlight` set the
/// precedent with `moon.stars.fill` — the night, not a glint — and `.salpChain`
/// follows it with `sunset.fill`. The card is selling a scene, and an icon that
/// names the drifting animal tells the user nothing they were choosing between.
/// It also completes the reef trio as a time of day: fish, sunset, moon.
///
/// The cost is worth stating: if a second journey ever adopts one of these
/// kinds, the icon inherits a scene it does not belong to. Both are currently
/// single-journey kinds and were built for those journeys, so the trade is only
/// live for whoever reuses one.
enum JourneyParticleSymbol {

    static func name(for kind: ParticleKind?) -> String {
        switch kind {
        case .bubbles:          return "bubbles.and.sparkles.fill"
        case .combJelly:        return "rainbow"
        case .salpChain:        return "sunset.fill"
        case .duckweed:         return "leaf.circle.fill"
        case .bioluminescence:  return "sparkles"
        case .moonlight:        return "moon.stars.fill"
        case .marineSnow:       return "snowflake"
        case .fireflies:        return "sparkle"
        case .petals:           return "camera.macro"
        case .leaves:           return "tree.fill"
        case .snow:             return "cloud.snow.fill"
        case .whitewater:       return "drop.fill"
        case .baitfish:         return "fish.fill"
        case .seedfall:         return "leaf.arrow.trianglehead.clockwise"
        case .rainstrike:       return "cloud.heavyrain.fill"
        case .eyeshine:         return "eye.fill"
        case .lilypetal:        return "camera.macro.circle.fill"
        // Shares `.baitfish`'s symbol, which is safe only because this kind is
        // on no journey — it is the empty-tank scene's layer and never reaches
        // the picker. The per-theme uniqueness test below is what would catch it
        // if that ever changed.
        case .driftingCreatures: return "fish.fill"
        case .none:             return "water.waves"
        }
    }
}

#Preview("JourneyPicker") {
    NavigationStack {
        JourneyPickerView(
            store: Store(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
                JourneyPickerFeature()
            }
        )
    }
}
