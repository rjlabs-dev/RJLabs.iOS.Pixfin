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
/// In v1 a free user only reaches this step via the Freshwater theme (both
/// Freshwater journeys are free), so the locked-card UX is effectively dead
/// code — it's kept so v1.1+ can introduce premium journeys under a free
/// theme without re-wiring the feature. The paywall handoff mirrors
/// `ThemePickerFeature`'s `.subscribePromptTapped` flow exactly.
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
        @Shared(.iapEntitlements) var entitlement: Entitlement

        public init(
            theme: SpeciesTheme,
            selectedJourney: Journey? = nil
        ) {
            self.theme = theme
            self.availableJourneys = []
            self.selectedJourney = selectedJourney
        }

        var canContinue: Bool { selectedJourney != nil }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(theme)
            hasher.combine(availableJourneys)
            hasher.combine(selectedJourney)
            hasher.combine(entitlement)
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
                if journey.isPremium && !state.entitlement.isPremium {
                    return .send(.delegate(.subscribePromptTapped(journey: journey)))
                }
                state.selectedJourney = journey
                return .none

            case .continueTapped:
                guard let journey = state.selectedJourney else { return .none }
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
                if journey.isPremium && !state.entitlement.isPremium {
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
                guard let journey = state.selectedJourney else { return [] }
                return [.track(.init(
                    id: .themePickerJourneyContinued,
                    properties: [
                        .theme:     .string(state.theme.analyticsName),
                        .journeyId: .string(journey.id),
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
        // chrome live. Falls back to the theme's default before a selection
        // resolves (the parent seeds it, so this is defensive).
        let journey = store.selectedJourney ?? NewTankFlowScene.journey(forTheme: store.theme)
        return ScrollView {
            JourneyPickerScreenContent(store: store)
        }
        .background {
            NewTankFlowBackground(journey: journey, reduceMotion: reduceMotion)
        }
        // Title lives in the content (below) as a `sceneOverlayForegroundStyle`
        // Text — the large nav title can't be recolored over the water. The bar
        // keeps just the back chevron.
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
            continueButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        // Screen title moved out of the nav bar so it runs through
        // `sceneOverlayForegroundStyle` (the large nav title couldn't be
        // recolored over the water).
        VStack(spacing: 12) {
            Text("JourneyPicker.Title", bundle: .module)
                .font(.largeTitle.bold())
                .sceneOverlayForegroundStyle()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text("JourneyPicker.Subtitle", bundle: .module)
                .font(.body)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
    }

    private var journeyList: some View {
        VStack(spacing: 12) {
            ForEach(store.availableJourneys, id: \.id) { journey in
                JourneyCell(
                    journey: journey,
                    isSelected: store.selectedJourney?.id == journey.id,
                    isLocked: journey.isPremium && !store.entitlement.isPremium,
                    onTap: { store.send(.journeyTapped(journey)) }
                )
            }
        }
    }

    private var continueButton: some View {
        // Translucent clear-glass CTA over the water (the style owns the
        // font / width / padding / white label).
        Button {
            store.send(.continueTapped)
        } label: {
            Text("JourneyPicker.CTA.Continue", bundle: .module)
        }
        .glassButtonStyle()
        .disabled(!store.canContinue)
        .accessibilityIdentifier(AccessibilityID.CreateTank.journeyContinue)
    }
}

// MARK: - Journey cell

private struct JourneyCell: View {

    let journey: Journey
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                journeyIcon
                    .frame(width: 56, height: 56)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.tertiary)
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
            .foregroundStyle(.tint)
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
