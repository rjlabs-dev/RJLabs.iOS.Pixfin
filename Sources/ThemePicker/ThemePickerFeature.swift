import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI

/// Theme-selection step.
///
/// Two consumers, both push this onto an enclosing `NavigationStack` so the
/// system back chevron handles dismissal at the root. The view supplies *no*
/// custom back button:
///  - **Settings → Appearance row** pushes via `.navigationDestination(item:)`
///    and consumes `.delegate(.themeSelected(theme))` by writing
///    `@Shared(.preferredTheme)` and clearing its presentation slot.
///  - **Tank's new-tank flow** pushes via `TankNavigationStackFeature`'s
///    `Path` and consumes the same delegate by appending the next step
///    (`SpeciesPickerFeature`) onto the path. Each step is its own pushed
///    destination so `NavigationStack` provides the back chevron between them.
@Reducer
public struct ThemePickerFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        var selectedTheme: SpeciesTheme?
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates). Reading the shared slice
        /// means a paywall purchase unlocks this picker in place, with no
        /// parent plumbing and no per-screen StoreKit read.
        ///
        /// Read for analytics, where `is_premium` means the standing tier, and
        /// with the grace flag below for whether a biome is pickable.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Whether this session was let past the hard paywall without paying -
        /// an existing user seeing out the tank they had running. See
        /// `PremiumGate`.
        @Shared(.premiumGrace) var premiumGrace: Bool

        /// Whether every biome is pickable. See `PremiumGate`: **anyone who can
        /// see this screen has everything**, so today this is true for everybody
        /// who reaches the step at all - opening the flow requires premium, and a
        /// user inside their grace cannot open one.
        ///
        /// It reads the gate rather than the entitlement anyway, and that is the
        /// point rather than ceremony: the entitlement alone would refuse a
        /// grace user the moment `PremiumGate.allowsNewTank` ever admits one,
        /// which is a plausible relaxation - grace is meant to unlock the lot, so
        /// a flow it could start must not then lock four of its five cards. The
        /// invariant holds here by construction instead of by nobody relaxing the
        /// other rule.
        var unlocksPremium: Bool {
            PremiumGate.unlocksPremium(entitlement: entitlement, graceGranted: premiumGrace)
        }

        /// Set when Continue is tapped with nothing chosen, cleared by the next
        /// choice. The step opens on no selection, so this is the only thing
        /// standing between the user and a screen whose one control appears to
        /// do nothing.
        ///
        /// **A flag rather than a disabled button, and that is the reversal.**
        /// Every step of this flow used to arrive preselected so Continue was
        /// reachable in one tap, with `.disabled` covering the case that could
        /// then only happen if something cleared the seed. With the seed gone,
        /// "nothing chosen" is where every user starts, and a dead grey button
        /// is a worse answer there than a button that tells you what it wants.
        var selectionMissing: Bool = false

        public init(selectedTheme: SpeciesTheme? = nil) {
            self.selectedTheme = selectedTheme
        }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(selectedTheme)
            hasher.combine(selectionMissing)
            hasher.combine(entitlement)
            hasher.combine(premiumGrace)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        case themeTapped(SpeciesTheme)
        case continueTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case themeSelected(SpeciesTheme)
        case subscribePromptTapped(SpeciesTheme)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .onLoad:
                // Analytics hook only — entitlement gating reads the
                // app-wide @Shared slice, no per-screen StoreKit read.
                return .none

            case let .themeTapped(theme):
                if theme.isPremium && !state.unlocksPremium {
                    return .send(.delegate(.subscribePromptTapped(theme)))
                }
                state.selectedTheme = theme
                // A refused tap leaves it standing, deliberately: the user has
                // still not chosen anything Continue could act on, so taking the
                // line away would be answering a question they did not ask.
                state.selectionMissing = false
                return .none

            case .continueTapped:
                guard let theme = state.selectedTheme else {
                    state.selectionMissing = true
                    return .none
                }
                state.selectionMissing = false
                return .send(.delegate(.themeSelected(theme)))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.themePicker),
                    .track(.init(
                        id: .themePickerViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case let .themeTapped(theme):
                // The branch mirrors the reducer's gate, so a tap can never
                // select a theme and report itself locked. The `is_premium`
                // property below is a different question and stays the standing
                // tier: a grace user is not premium, and an event that quietly
                // started meaning "was let in" would be unreadable against every
                // row recorded before it.
                if theme.isPremium && !state.unlocksPremium {
                    return [.track(.init(
                        id: .themePickerLocked,
                        properties: [.theme: .string(theme.analyticsName)]
                    ))]
                }
                return [.track(.init(
                    id: .themePickerSelected,
                    properties: [
                        .theme:     .string(theme.analyticsName),
                        .isPremium: .bool(state.entitlement.isPremium),
                    ]
                ))]

            case .continueTapped:
                guard let theme = state.selectedTheme else {
                    // The price of dropping the preselection, counted. The step
                    // used to arrive with Freshwater already chosen so Continue
                    // was reachable in one tap; it now demands a choice, and the
                    // only way to know whether that costs starts is to count the
                    // taps it refuses. Read it against `theme_picker_viewed`, per
                    // tier - a free user meeting four locked biomes is exactly
                    // who is most likely to tap Continue hoping it means "the
                    // free one".
                    return [.track(.init(
                        id: .themePickerContinueBlocked,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    ))]
                }
                // `is_premium` on every step, not only the view and the tap above: the flow
                // is a funnel read per tier - does a free user who meets four locked biomes
                // still start a tank? - and a step without the tier leaves that funnel with a
                // split denominator and a merged numerator. `theme` cannot stand in for it,
                // since Freshwater is picked from both tiers.
                return [.track(.init(
                    id: .themePickerContinued,
                    properties: [
                        .theme:     .string(theme.analyticsName),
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

public struct ThemePickerView: View {

    @Bindable var store: StoreOf<ThemePickerFeature>

    /// Observed here and threaded into the water background so its ambient
    /// particle layer honors Reduce Motion. Render-side only — the backdrop is
    /// decorative, so there's no reducer surface for it.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<ThemePickerFeature>) {
        self.store = store
    }

    public var body: some View {
        // The chosen theme's scene (Freshwater → freshwater-drift, Tropical Reef
        // → tropical-reef-swim, Deep Sea → deep-sea-descent), resolved once and
        // used for both the backdrop and the over-water text-color decision, so
        // tapping a theme swaps the water AND re-tints the chrome live.
        //
        // `nil` until one is chosen, which draws Still Water - the app's
        // "nothing picked yet" water, and the same scene the first onboarding
        // page opens on. The step used to fall back to Freshwater's, which meant
        // a screen selling four paid biomes arrived painted in the free one's.
        let journey = NewTankFlowScene.journey(forSelectedTheme: store.selectedTheme)
        return VStack(spacing: 0) {
            ScrollView {
                ThemePickerScreenContent(store: store)
            }
            // The step's root anchor. On the `ScrollView` rather than the
            // surrounding stack: an identifier on a bare container propagates
            // down and overrides every descendant's, which would rewrite the
            // theme cells' ids to this one.
            .accessibilityIdentifier(AccessibilityID.CreateTank.themeRoot)
            ThemePickerContinueBar(store: store)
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
        .navigationTitle(Text("ThemePicker.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sceneOverlayNavigationBarStyle()
        // Outside the nav-style modifier so the chevron reads the same backdrop
        // as the content.
        .sceneOverlayBackdrop(brightInLightMode: NewTankFlowScene.isBrightInLightMode(journey: journey))
        .onLoad { store.send(.onLoad) }
    }
}

struct ThemePickerScreenContent: View {

    @Bindable var store: StoreOf<ThemePickerFeature>

    var body: some View {
        VStack(spacing: 28) {
            header
            themeList
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    private var header: some View {
        // Only the subtitle now - the screen title is the inline nav title (see
        // the view above), which is what won the ~53pt this block used to spend
        // on a largeTitle. Still called `header` because it is still the block
        // above the list.
        //
        // The count comes from the same source the list below renders from, so
        // the sentence can never claim a number the screen does not show. It
        // rides in the subtitle rather than on a line of its own because the
        // header is the one part of this screen always above the fold, and a
        // count that costs a line is a count that pushes a card under it.
        Text("ThemePicker.Subtitle \(SpeciesTheme.allCases.count)", bundle: .module)
            .font(.body)
            .sceneOverlayForegroundStyle(secondary: true)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private var themeList: some View {
        VStack(spacing: 12) {
            ForEach(SpeciesTheme.allCases, id: \.self) { theme in
                ThemeCell(
                    theme: theme,
                    isSelected: store.selectedTheme == theme,
                    isLocked: theme.isPremium && !store.state.unlocksPremium,
                    onTap: { store.send(.themeTapped(theme)) }
                )
            }
        }
    }

}

/// The step's primary action, pinned to the bottom safe area rather than sitting
/// at the end of the scroll.
///
/// It used to be the last thing inside `ThemePickerScreenContent`, which put it
/// below the fold on every phone: the theme step's content runs ~877pt against
/// ~670pt of visible height on a 6.1", so advancing meant scrolling past every
/// card first, every time. Pinned, it is always on screen and always in the
/// thumb zone.
///
/// **Not a navigation-bar item**, which is the other way to keep it visible and
/// costs no vertical space at all. Three reasons it lost: top-right on a 6.9"
/// phone is the least reachable point on the screen, so it trades "scroll down"
/// for "stretch up" rather than removing the effort; back-left plus
/// confirm-right is Cancel/Done grammar, which is right for a modal edit and
/// wrong for a linear four-step flow; and a bar item cannot carry the tinted
/// `glassButtonStyle(tint:)` capsule, so this step's primary action would stop
/// looking like every other primary action in the app. (The Encyclopedia's "Raise this one"
/// CTA *is* a bar item - the difference is that it is secondary to reading the
/// entry, so quiet is correct there.)
///
/// **The scroll view ends at this bar's top edge rather than running under it**,
/// which is why the flow composes a `VStack` here instead of reaching for
/// `.safeAreaInset(edge: .bottom)`. The inset was the first cut and is the more
/// idiomatic modifier, but its whole purpose is to let content scroll *behind*
/// the pinned control - and this CTA is clear glass over live water, so a card
/// sliding under it showed through the button as doubled, mirrored text. The two
/// ways out are an opaque scrim behind the bar, which puts a hard band across
/// the water the entire flow is built on, or ending the scroll view where the
/// bar begins. The second keeps the water unbroken and costs only that the last
/// row can no longer peek under the button.
///
/// **It carries the step's validation line too**, above the button, which is
/// what makes this view rather than the screen content the right home for it: a
/// message raised by a control the user cannot scroll away from must not itself
/// be scrollable. The bar is also what the snapshot suites compose against, so
/// anything here has a baseline and anything between the scroll view and the bar
/// does not.
///
/// It is a view of its own rather than an inline closure so the snapshot suites
/// can still render it: they render `*ScreenContent` directly, because a
/// `ScrollView` has no intrinsic height to snapshot against.
struct ThemePickerContinueBar: View {

    @Bindable var store: StoreOf<ThemePickerFeature>

    var body: some View {
        VStack(spacing: 10) {
            if store.selectionMissing {
                NewTankFlowValidationLabel(
                    key: "ThemePicker.Validation.NoTheme",
                    accessibilityID: AccessibilityID.CreateTank.themeValidation
                )
            }
            // Translucent clear-glass CTA over the water (the style owns the
            // font / width / padding / white label), matching the tank bars and the
            // completed-tank / onboarding CTAs.
            Button {
                store.send(.continueTapped)
            } label: {
                Text("ThemePicker.CTA.Continue", bundle: .module)
            }
            // Accent-tinted, like every other CTA carrying the attention pulse. A clear
            // capsule takes its colour from what is behind it, and behind this is the
            // water - so the one control moving the screen forward ended up with no
            // colour of its own. The two travel together now: if it pulses, it is tinted.
            .glassButtonStyle(tint: .accentColor)
            // **Deliberately not `.disabled` any more.** The step used to arrive
            // preselected, so a dead button meant "something cleared the seed",
            // which nobody ever saw. Now that nothing is preselected, it would be
            // the state every user starts in - and a grey control that does not
            // answer a tap is the least informative way to ask for a choice. It
            // stays live and says what it wants instead.
            .accessibilityIdentifier(AccessibilityID.CreateTank.themeContinue)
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

// MARK: - Theme cell

private struct ThemeCell: View {

    let theme: SpeciesTheme
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void

    /// Read here rather than inherited through `sceneOverlayForegroundStyle`,
    /// because the tile's glyph decides against the tile's own water - see
    /// `glyphColor(journeyID:)`.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // The water this row will actually produce: the theme's default journey
        // at the same fixed progress the flow's own backdrop renders, so tapping
        // a row fills the screen with the colour the row was already showing.
        let journey = NewTankFlowScene.journey(forTheme: theme)
        let keyframe = journey.keyframe(atProgress: NewTankFlowScene.progress)

        return Button(action: onTap) {
            HStack(spacing: 16) {
                themeIcon(journeyID: journey.id)
                    .frame(width: 56, height: 56)
                    // The row's biome swatch, and the part that actually makes a
                    // row recognisable as its theme. Nothing but the glyph sits
                    // on it, so unlike the card below it runs at full strength -
                    // it is the real water, not a tint of it.
                    //
                    // Deliberately NOT the `Theme.<Biome>.Stop*` gallery palette
                    // (and not `ThemeBackdrop`, which pins that palette's dark
                    // stops). Three of the five themes render a *dedicated
                    // journey* palette here - Tropical Reef's vivid turquoise,
                    // Deep Sea Descent's cyan-to-navy, Dragon Gate's green - so
                    // the gallery identity colour is a different colour from the
                    // one tapping the row produces. Reef is the clearest case:
                    // its gallery palette opens on coral.
                    .background {
                        TankWaterGradient(
                            palette: NewTankFlowScene.swatchPalette(keyframe),
                            hueShiftDegrees: keyframe.hueShiftDegrees
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(nameKey, bundle: .module)
                        .font(.headline)
                        .sceneOverlayForegroundStyle()
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitleKey, bundle: .module)
                        .font(.subheadline)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isLocked {
                        Text("ThemePicker.Locked.Subtitle", bundle: .module)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.top, 2)
                    }
                }

                // Radio / lock lives in the outer HStack (not the title row) so
                // it's vertically centered against the whole card rather than
                // pinned to the title. The subtitle's `maxWidth: .infinity` keeps
                // the text column filling the width, pushing this to the trailing
                // edge; the HStack's default `.center` alignment centers it.
                trailingIndicator
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The biome's own colour, as a wash rather than a fill. Five cards
            // in identical glass read as one product with a brightness slider,
            // which is the failure the paywall's band tile already exists to
            // avoid. Full strength is not available on a card that carries its
            // label on the tint - see `SpeciesTheme.underTextTintOpacity`, which
            // carries the measurements - so this stays a wash and the saturated
            // version lives on the icon tile above.
            //
            // The same water as the tile, so the card previews the row's scene
            // rather than a second, unrelated colour.
            //
            // Deliberately NOT dimmed for a locked theme: four of the five cards
            // are locked, so dimming them would leave the feature helping only
            // Freshwater, and the paid roster is the pitch (the Gallery's locked
            // cells keep their names and silhouettes for the same reason).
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
            // selection stroke overlay below still marks the chosen theme.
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
        .accessibilityIdentifier(AccessibilityID.CreateTank.theme(theme))
    }

    private func themeIcon(journeyID: String) -> some View {
        Image(systemName: symbolName)
            .font(.system(size: 28, weight: .regular))
            // Decided per row rather than accent-tinted: the tile underneath is
            // that journey's real water, and accent-blue on Tropical Reef's
            // turquoise or Deep Sea's navy is the glyph disappearing into its
            // own swatch.
            .foregroundStyle(glyphColor(journeyID: journeyID))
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

    /// Dark-vs-white for the tile's glyph, decided from **this row's** water
    /// rather than the screen's - four of the five tiles are bright in Light
    /// mode and Deep Sea's is not, so one screen-wide answer cannot serve them.
    /// `SceneOverlay.isBrightInLightMode` is the app's existing answer for that
    /// journey, already validated against the same water rendered full-screen.
    ///
    /// Deliberately **not** `sceneOverlayForegroundStyle()`, which is the right
    /// tool for chrome sitting on *glass*: it forces the dark treatment whenever
    /// the glass fallback is showing, because that fallback is an opaque light
    /// panel. This tile is a gradient and renders identically either way, so
    /// borrowing that rule would put a dark glyph on Deep Sea's navy at 1.79:1
    /// for every Reduce Transparency user in Light mode.
    private func glyphColor(journeyID: String) -> Color {
        colorScheme == .light && SceneOverlay.isBrightInLightMode(journeyID: journeyID)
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

    private var symbolName: String {
        switch theme {
        case .freshwater:   return "fish.fill"
        case .tropicalReef: return "circle.hexagongrid.fill"
        case .deepSea:      return "circle.dotted"
        // Not another aquatic glyph: Satoyama is the non-ocean theme, and a
        // leaf is the only symbol in the set that says so at a glance.
        case .satoyama:     return "leaf.fill"
        // A tree, not another leaf: Amazon is the second non-ocean theme, so it
        // needs to say "not the sea" the way Satoyama's leaf does *and* stay
        // distinct from it. A flooded forest is the one thing a tree standing in
        // water says on its own.
        case .amazon:       return "tree.fill"
        }
    }

    private var nameKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Name"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Name"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Name"
        case .satoyama:     return "ThemePicker.Theme.Satoyama.Name"
        case .amazon:       return "ThemePicker.Theme.Amazon.Name"
        }
    }

    private var subtitleKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return "ThemePicker.Theme.Freshwater.Subtitle"
        case .tropicalReef: return "ThemePicker.Theme.TropicalReef.Subtitle"
        case .deepSea:      return "ThemePicker.Theme.DeepSea.Subtitle"
        case .satoyama:     return "ThemePicker.Theme.Satoyama.Subtitle"
        case .amazon:       return "ThemePicker.Theme.Amazon.Subtitle"
        }
    }
}

#Preview("ThemePicker") {
    NavigationStack {
        ThemePickerView(
            store: Store(initialState: ThemePickerFeature.State()) {
                ThemePickerFeature()
            }
        )
    }
}
