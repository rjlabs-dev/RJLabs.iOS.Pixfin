import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground
import UIKit

@Reducer
public struct EncyclopediaFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        var sectionsByTheme: [SpeciesTheme: [Species]]
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates). Read for analytics, where
        /// `is_premium` means the standing tier, and with the grace flag below
        /// for whether a biome's section is readable.
        @Shared(.iapEntitlements) var entitlement: Entitlement
        /// Whether this session was let past the hard paywall without paying -
        /// an existing user seeing out the tank they had running. See
        /// `PremiumGate`.
        @Shared(.premiumGrace) var premiumGrace: Bool

        /// Whether every biome's section is readable. See `PremiumGate` - true
        /// for anyone who can see this screen at all, so the locked sections
        /// below are what the catalog draws during the seconds on a fresh
        /// install before StoreKit has answered, and nothing more.
        var unlocksPremium: Bool {
            PremiumGate.unlocksPremium(entitlement: entitlement, graceGranted: premiumGrace)
        }

        public init() {
            self.sectionsByTheme = [:]
        }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(sectionsByTheme)
            hasher.combine(entitlement)
            hasher.combine(premiumGrace)
        }
    }

    public enum Action: Sendable {
        case onLoad

        /// The screen this destination was revealed to again, by a pop above it or a sheet
        /// closing over it, so it re-reports what is on it.
        ///
        /// The hosting stack owns the `$screen` - it is the only thing that can see what a
        /// pop revealed - but not the payload, so the view event comes from here. Without
        /// it the two stop counting the same thing: a device log showed four
        /// `screen: encyclopedia` against a single `encyclopedia_catalog_viewed`, because
        /// opening three species entries revealed the catalog three more times.
        case screenReappeared
        case speciesTapped(Species)
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// A species row was tapped — the navigation stack that hosts the
        /// Encyclopedia pushes the species detail. Carries the tapped species
        /// so the parent builds the detail state without re-resolving it.
        case speciesSelected(Species)
        case dismissed
    }

    @Dependency(\.speciesRepository) var speciesRepository

    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .encyclopediaCatalogViewed,
            properties: [.isPremium: .bool(state.entitlement.isPremium)]
        ))
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad:
                // Catalog lookup is synchronous (pure read-only repository);
                // entitlement gating reads the app-wide @Shared slice, so
                // there's nothing async left to resolve.
                state.sectionsByTheme = Dictionary(
                    grouping: speciesRepository.allSpecies(),
                    by: \.theme
                )
                return .none

            case .screenReappeared:
                return .none

            case let .speciesTapped(species):
                // The detail is owned by the parent navigation stack now (a
                // pushed `SpeciesDetailFeature`), so just announce the tap —
                // the stack appends the detail screen.
                return .send(.delegate(.speciesSelected(species)))

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [.screen(.encyclopedia), Self.viewedCommand(state: state)]

            // The track without the screen: the stack announces that itself, having worked
            // out which destination the pop or the dismissal revealed.
            case .screenReappeared:
                return [Self.viewedCommand(state: state)]

            case let .speciesTapped(species):
                return [.track(.init(
                    id: .encyclopediaSpeciesTapped,
                    properties: [
                        .speciesId: .string(species.id),
                        .theme:     .string(species.theme.analyticsName),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - Localized lookup helper

/// Localized `Text` for a key built at runtime from a species id.
///
/// The key **must** reach `LocalizedStringKey` as a `String` variable. Writing
/// `LocalizedStringKey("Encyclopedia.Species.\(id).Name")` inline passes a
/// string literal containing interpolation, so Swift resolves it through
/// `LocalizedStringKey.StringInterpolation`: the interpolated part becomes `%@`
/// and the lookup asks for `Encyclopedia.Species.%@.Name`, which no species
/// entry matches. The screen then renders the formatted key itself.
///
/// Taking the key as a parameter forces the `init(_ value: String)` overload,
/// which treats the whole string as the key. Resolving through `Text` rather
/// than `String(localized:)` is what makes the value follow the environment
/// locale instead of the process language.
private func speciesText(_ key: String) -> Text {
    Text(LocalizedStringKey(key), bundle: .module)
}

// MARK: - View

public struct EncyclopediaView: View {

    @Bindable var store: StoreOf<EncyclopediaFeature>

    public init(store: StoreOf<EncyclopediaFeature>) {
        self.store = store
    }

    public var body: some View {
        // No self-wrapping `NavigationStack` here — `EncyclopediaView` is
        // designed to be pushed onto a parent stack (Gallery's stack today).
        // Nesting NavigationStacks crashes SwiftUI's path comparison
        // (`AnyNavigationPath.Error.comparisonTypeMismatch`). Consumers
        // that present Encyclopedia as a sheet from a non-stack context
        // should wrap it in their own `NavigationStack` and provide their
        // own dismiss control bound to `store.send(.closeTapped)` — the
        // reducer still emits `.delegate(.dismissed)` for that flow.
        // `.vertical` + `containerRelativeFrame(.horizontal)` pin the list to
        // the viewport width so it can't drift sideways — same guard as
        // SpeciesDetailView. Belt-and-suspenders here: the rows already
        // clamp their own width, but this makes the column the hard ceiling.
        ScrollView(.vertical) {
            EncyclopediaScreenContent(store: store)
                .containerRelativeFrame(.horizontal)
        }
        // Ambient "Kelp Garden" backdrop behind the whole catalog. Mounted on the
        // ScrollView (not the content) so it fills the viewport and stays put while
        // the list scrolls over it. `sceneOverlayBackdrop(brightInLightMode:)` is
        // applied outermost so both the scrolling content AND the navigation title
        // read the same brightness signal — dark chrome in Light mode over the
        // bright scene, white in Dark mode over the deep scene.
        .background {
            EncyclopediaBackground()
                .ignoresSafeArea()
        }
        .accessibilityIdentifier(AccessibilityID.Encyclopedia.root)
        .navigationTitle(Text("Encyclopedia.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.large)
        .sceneOverlayNavigationBarStyle()
        .sceneOverlayBackdrop(brightInLightMode: true)
        .onLoad { store.send(.onLoad) }
    }
}

struct EncyclopediaScreenContent: View {

    @Bindable var store: StoreOf<EncyclopediaFeature>

    var body: some View {
        VStack(spacing: 28) {
            ForEach(SpeciesTheme.allCases, id: \.self) { theme in
                section(for: theme)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    @ViewBuilder
    private func section(for theme: SpeciesTheme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(themeHeaderKey(for: theme), bundle: .module)
                .font(.title3.bold())
                .sceneOverlayForegroundStyle()
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isUnlocked(theme) {
                let species = store.sectionsByTheme[theme] ?? []
                ForEach(species) { item in
                    Button {
                        store.send(.speciesTapped(item))
                    } label: {
                        SpeciesCell(species: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.Encyclopedia.speciesCell(item.id))
                }
            } else {
                // No longer tappable: it opened the paywall while Pixfin was
                // freemium, and nothing inside the app opens one now.
                LockedSectionCell(theme: theme)
                    .accessibilityIdentifier(AccessibilityID.Encyclopedia.lockedSection(theme))
            }
        }
    }

    private func isUnlocked(_ theme: SpeciesTheme) -> Bool {
        !theme.isPremium || store.state.unlocksPremium
    }

    private func themeHeaderKey(for theme: SpeciesTheme) -> LocalizedStringKey {
        switch theme {
        case .freshwater:   return "Encyclopedia.Section.Freshwater"
        case .tropicalReef: return "Encyclopedia.Section.TropicalReef"
        case .deepSea:      return "Encyclopedia.Section.DeepSea"
        case .satoyama:     return "Encyclopedia.Section.Satoyama"
        case .amazon:       return "Encyclopedia.Section.Amazon"
        }
    }
}

// MARK: - Background

/// The Encyclopedia's ambient "Kelp Garden" backdrop — a sunlit green water
/// column (calm rising bubbles + a soft downwelling light shaft) that follows
/// system luminance: pale sunlit jade in Light so dark captions read, deep kelp
/// green in Dark so white captions read.
///
/// Deliberately none of the eight journeys and none of the other standalone
/// scenes (Still Water aqua, Open Water blue). Green is the one hue the scene
/// family lacks, and it reads as the naturalist / field-guide surface the
/// encyclopedia is. Theme-neutral on purpose — the catalog lists species from
/// every biome, so the backdrop belongs to none; the clear-glass species cards
/// sit over it with the scene breathing through.
///
/// Store-less and render-only. There's no live "steps" metric here, so a low
/// constant `progress` keeps the drift a gentle ambience rather than a journey
/// current; Reduce Motion drops the current and clamps particle density inside
/// `TankBackgroundView`. It observes `accessibilityReduceMotion` in the view and
/// mutates no reducer state, so there's no unit/snapshot surface for the motion
/// path — verify it manually with Reduce Motion toggled.
struct EncyclopediaBackground: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Kelp Garden gradient stops (top → bottom), Light + Dark variants in
    /// SharedUI's asset catalog.
    private static let palette: [Color] = (1...4).map {
        Color("Scene.KelpGarden.Stop\($0)", bundle: .sharedUI)
    }

    var body: some View {
        TankBackgroundView(
            palette: Self.palette,
            // Calm, slow rising bubbles — the same particle behaviour as the
            // Gallery "Open Water" and empty-tank "Still Water" scenes.
            // Density rides the unified ramp at this screen's fixed progress; only
            // speed is trimmed, because this is not a tank and a full tank's pace
            // behind static content reads as restless.
            particle: ParticleConfig(kind: .bubbles, speed: 0.2),
            // A soft downwelling shaft — dappled sunlight through the kelp.
            lightRays: .twilight,
            // Gentle ambient drift — no live "steps" metric, so a low constant.
            progress: 0.45,
            reduceMotion: reduceMotion
        )
    }
}

// MARK: - Species cell

private struct SpeciesCell: View {

    let species: Species

    var body: some View {
        HStack(spacing: 16) {
            speciesArt
                .frame(width: 56, height: 56)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.tertiary)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                speciesText("Encyclopedia.Species.\(species.id).Name")
                    .font(.headline)
                    .sceneOverlayForegroundStyle()
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: species.scientificName)
                    .font(.subheadline.italic())
                    .sceneOverlayForegroundStyle(secondary: true)
                ConservationBadge(status: species.conservationStatus)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .sceneOverlayForegroundStyle(secondary: true)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Translucent clear Liquid Glass over the Kelp Garden scene — matches the
        // "Choose a theme" cards + Gallery tiles. A glass fill is render-only, so
        // the `.contentShape` restores a full-card hit region for the wrapping
        // Button (without it only the drawn glyphs would tap).
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true, clear: true)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var speciesArt: some View {
        if let art = species.image(.hero) {
            art
                .resizable()
                .scaledToFit()
                .padding(6)
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
        }
    }
}

// MARK: - Locked-section cell

private struct LockedSectionCell: View {

    let theme: SpeciesTheme

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 56, height: 56)
                .background {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.tertiary)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(titleKey, bundle: .module)
                    .font(.headline)
                    .sceneOverlayForegroundStyle()
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitleKey, bundle: .module)
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Same translucent clear glass as the species cells, with the accent hairline
        // preserved as the "premium" cue. `.contentShape` restores the full-card hit
        // region the render-only glass fill doesn't provide.
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: true, clear: true)
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.5), lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // Freshwater is free, so `isUnlocked` is unconditionally true for it and this
    // cell is never built for that theme (the reducer guards the tap the same way).
    // The case returns an empty key rather than naming copy that doesn't exist, so
    // the unreachable state would render blank instead of a raw key string.
    private var titleKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return ""
        case .tropicalReef: return "Encyclopedia.Locked.TropicalReef.Title"
        case .deepSea:      return "Encyclopedia.Locked.DeepSea.Title"
        case .satoyama:     return "Encyclopedia.Locked.Satoyama.Title"
        case .amazon:       return "Encyclopedia.Locked.Amazon.Title"
        }
    }

    private var subtitleKey: LocalizedStringKey {
        switch theme {
        case .freshwater:   return ""
        case .tropicalReef: return "Encyclopedia.Locked.TropicalReef.Subtitle"
        case .deepSea:      return "Encyclopedia.Locked.DeepSea.Subtitle"
        case .satoyama:     return "Encyclopedia.Locked.Satoyama.Subtitle"
        case .amazon:       return "Encyclopedia.Locked.Amazon.Subtitle"
        }
    }
}

// MARK: - Conservation badge

struct ConservationBadge: View {

    let status: ConservationStatus

    var body: some View {
        Text(labelKey, bundle: .module)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.18), in: Capsule())
            .foregroundStyle(tint)
    }

    private var labelKey: LocalizedStringKey {
        switch status {
        case .leastConcern:         return "Encyclopedia.Conservation.LeastConcern"
        case .nearThreatened:       return "Encyclopedia.Conservation.NearThreatened"
        case .vulnerable:           return "Encyclopedia.Conservation.Vulnerable"
        case .endangered:           return "Encyclopedia.Conservation.Endangered"
        case .criticallyEndangered: return "Encyclopedia.Conservation.CriticallyEndangered"
        case .dataDeficient:        return "Encyclopedia.Conservation.DataDeficient"
        case .notEvaluated:         return "Encyclopedia.Conservation.NotEvaluated"
        }
    }

    private var tint: Color {
        switch status {
        case .leastConcern:                            return .green
        case .nearThreatened:                          return .yellow
        case .vulnerable:                              return .orange
        case .endangered, .criticallyEndangered:       return .red
        case .dataDeficient:                           return .gray
        case .notEvaluated:                            return .secondary
        }
    }
}

// MARK: - Species detail

/// The species detail screen - **pushed** onto the navigation stack that hosts
/// the Encyclopedia (Gallery's stack today) rather than presented as a sheet.
///
/// Mostly a display surface. The one thing it *does* is offer to make this
/// species the companion of the user's next tank: it cannot start the tank -
/// that flow lives on another tab - so it announces the intent and lets the
/// stack above it route.
///
/// Reached from two places with one shape: the Encyclopedia catalog, and a
/// not-yet-raised cell in the Gallery's species grid.
@Reducer
public struct SpeciesDetailFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        public let species: Species

        /// The active tank and the archived roster, read **live** rather than
        /// snapshotted by the parent at push time.
        ///
        /// A tank can complete while this screen is on screen and the Tank tab
        /// is not - a HealthKit background step delivery filling the steps bar -
        /// and a tank can be seated by a CloudKit restore. A flag captured at push would therefore leave the CTA
        /// stale in both directions (dead after the tank finished, or live into
        /// a jump the Tank side then refuses) until the user popped and
        /// re-pushed. Reading the slices also means the two push sites need no
        /// coordination: `init(species:)` stays a one-argument call.
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]

        public init(species: Species) {
            self.species = species
        }

        /// How many creatures of this species the user has raised. Drives the
        /// status strip, which is what tells a Gallery visitor that this cell
        /// is one of the empty ones.
        var raisedCount: Int {
            galleryRecords.filter { $0.species.id == species.id }.count
        }

        /// Pixfin forbids mid-tank abandonment, so the CTA is live only between
        /// tanks. Same predicate the Tank tab's own flow guards on.
        var canRaiseNext: Bool { Tank.allowsNewTank(currentTank: currentTank) }

        // `@Shared` isn't `Hashable`, so `Hashable` can't be synthesized through
        // the wrapper. Hash the wrapped values - which is what the synthesized
        // `==` already compares. (A pushed element's hash can therefore change
        // while it sits in `StackState`; navigation is keyed on
        // `StackElementID`, not the hash, so that is inert - and
        // `ThemePickerFeature.State` has had the same property since it shipped.)
        public func hash(into hasher: inout Hasher) {
            hasher.combine(species)
            hasher.combine(currentTank)
            hasher.combine(galleryRecords)
        }
    }

    /// System back (drawn by the parent `NavigationStack`) pops the screen, so
    /// there is no close action and no `dismissed` delegate, per the
    /// pushed-screen convention.
    public enum Action: Sendable {
        case onLoad
        /// The screen this entry was revealed to again, by a pop above it, so it
        /// re-reports what is on it.
        ///
        /// Nothing was pushed above a species entry when it shipped, which is
        /// why it went without one; the colour-morph entry is pushed from its
        /// own Varieties list, so popping one reveals this screen. The hosting
        /// stack owns the `$screen` - it is the only thing that can see what a
        /// pop revealed - but not the payload, so the view event comes from
        /// here. Without it the two stop counting the same thing: a device log
        /// showed nine `screen: species_detail` against five
        /// `species_detail_viewed`, the difference being four morph entries
        /// opened and backed out of.
        case screenReappeared
        case raiseNextTapped
        /// A row in the Varieties list. Carries the variant rather than its id
        /// so the stack above can build the entry without re-resolving the
        /// catalog - the row already held the value.
        case varietyTapped(CreatureVariant)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The user asked to make this species the companion of their next
        /// tank. Named in this screen's own vocabulary - it knows nothing about
        /// tabs or navigation stacks; whoever hosts it decides where that goes.
        case raiseNextRequested(Species)
        /// A variety row was tapped. Carries the species too, because the entry
        /// behind it is about a variety *of* something and the variant alone
        /// holds only an id.
        case varietySelected(species: Species, variant: CreatureVariant)
    }

    /// `species_detail_viewed`'s payload, shared by the push report and the
    /// reveal one so the two can never describe the same screen differently.
    ///
    /// `can_raise_next` rides along because it is what makes
    /// `encyclopedia_raise_next_tapped` divisible. The CTA is removed mid-tank
    /// rather than disabled, so a view without it could never have converted,
    /// and pooling those in would understate the rate by however many people
    /// browse between tanks.
    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .speciesDetailViewed,
            properties: [
                .speciesId:    .string(state.species.id),
                .theme:        .string(state.species.theme.analyticsName),
                .raisedCount:  .int(state.raisedCount),
                .canRaiseNext: .bool(state.canRaiseNext),
            ]
        ))
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad, .screenReappeared:
                return .none

            case .raiseNextTapped:
                // The CTA is replaced while a tank is in flight, but the tank
                // can be seated between render and tap (a wrist log finishing
                // the previous one, a CloudKit restore landing), so the rule is
                // enforced here and not only in the view.
                guard state.canRaiseNext else { return .none }
                return .send(.delegate(.raiseNextRequested(state.species)))

            case let .varietyTapped(variant):
                return .send(.delegate(.varietySelected(
                    species: state.species,
                    variant: variant
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            // The entry announces a screen of its own, so `$screen_name` stops
            // reading `gallery` (or `encyclopedia`) for the whole time someone
            // is reading one - every event fired here used to be attributed to
            // whichever list pushed it. A pop back onto this screen is the
            // `screenReappeared` case below: the hosting stack works out which
            // destination the pop revealed and announces the screen, and this
            // re-reports the payload, which only this feature owns.
            case .onLoad:
                return [.screen(.speciesDetail), Self.viewedCommand(state: state)]

            // The track without the screen: the stack announces that itself.
            case .screenReappeared:
                return [Self.viewedCommand(state: state)]

            case .raiseNextTapped:
                guard state.canRaiseNext else { return [] }
                // The browse-to-create conversion. Without it there is no way
                // to tell whether surfacing un-raised species made anyone
                // actually raise one.
                return [.track(.init(
                    id: .encyclopediaRaiseNextTapped,
                    properties: [
                        .speciesId: .string(state.species.id),
                        .theme:     .string(state.species.theme.analyticsName),
                    ]
                ))]

            // The denominator for `morph_detail_viewed`, and the only measure of
            // whether the Varieties list is a list anyone reads *past*. It sat
            // under a life-stage list at the bottom of a long entry with nothing
            // to tap, so "does anyone get there" was unanswerable either way.
            case let .varietyTapped(variant):
                return [.track(.init(
                    id: .encyclopediaVarietyTapped,
                    properties: [
                        .speciesId: .string(state.species.id),
                        .theme:     .string(state.species.theme.analyticsName),
                        .variantId: .string(variant.id),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

public struct SpeciesDetailView: View {

    let store: StoreOf<SpeciesDetailFeature>

    public init(store: StoreOf<SpeciesDetailFeature>) {
        self.store = store
    }

    public var body: some View {
        // No self-wrapping `NavigationStack` and no close button: this screen is
        // pushed onto the parent stack, so SwiftUI supplies the system back
        // chevron as the dismissal affordance (per the pushed-screen
        // convention). `.vertical` blocks horizontal panning at the gesture
        // layer; `containerRelativeFrame(.horizontal)` pins the content to the
        // scroll container's width so the hero photo's edge-to-edge negative
        // inset can't widen the scrollable region and let the screen drift
        // sideways. Mirrors CreatureDetailView.
        //
        // The status strip sits *outside* `SpeciesDetailContent` on purpose.
        // That view's inner half, `SpeciesInfoSections`, is reused verbatim by
        // the gallery entry and the creature detail, and the whole of it is
        // snapshotted directly across five species and every language - so
        // folding anything collection-flavoured into it would leak this
        // screen's framing into two other screens and re-record a large
        // baseline set for nothing.
        //
        // The raise-next action is a *bar* item rather than anything in the
        // entry. Inside the entry it had nowhere good to go: a filled capsule
        // above the hero read as a promo banner butted against a full-bleed
        // photo, and an entry runs to a hero, a quick-facts row, the fact
        // bullets, three prose sections and a life-stage list, so a button
        // after all of that is one nobody scrolls to. A bar item is neither in
        // the way nor unreachable - it costs the entry no vertical space and
        // stays on screen the whole way down, which matters because this is
        // where the gallery sends someone who has *not* raised the species.
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                SpeciesCollectionStrip(raisedCount: store.raisedCount, species: store.species)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                // Mid-tank, the bar button is gone and this says why. It reads
                // as a second line of the strip's own status rather than as a
                // notice of its own, so it shares the strip's leading edge and
                // sits close under it.
                if !store.canRaiseNext {
                    RaiseNextBlockedNote()
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                }

                SpeciesDetailContent(
                    species: store.species,
                    onVarietySelected: { store.send(.varietyTapped($0)) }
                )
            }
            .containerRelativeFrame(.horizontal)
        }
        .onLoad { store.send(.onLoad) }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Encyclopedia.speciesDetail)
        .navigationTitle(speciesText("Encyclopedia.Species.\(store.species.id).Name"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Removed rather than disabled while a tank runs: a greyed-out
            // control reads as a bug the user caused, where the note above
            // explains the rule - the tank you have is the tank you finish.
            if store.canRaiseNext {
                ToolbarItem(placement: .topBarTrailing) {
                    RaiseNextButton { store.send(.raiseNextTapped) }
                }
            }
        }
    }
}

/// Where this species sits in the user's collection: raised N times, or not
/// yet - in which case it says how many growth stages are waiting, which is the
/// concrete thing an un-raised species has to offer.
///
/// Store-less so both states snapshot without seeding a roster.
struct SpeciesCollectionStrip: View {

    let raisedCount: Int
    let species: Species

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: raisedCount > 0 ? "checkmark.seal.fill" : "sparkles")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(raisedCount > 0 ? Color.accentColor : Color.secondary)
                .accessibilityHidden(true)

            if raisedCount > 0 {
                Text("Encyclopedia.Detail.Collection.Raised \(raisedCount)", bundle: .module)
            } else {
                Text("Encyclopedia.Detail.Collection.NotRaised \(species.stageCount)", bundle: .module)
            }

            Spacer(minLength: 0)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The "raise this one next" action, as it appears in the navigation bar.
///
/// The label is short because a bar item has to be, and the full sentence is
/// the accessibility label, so VoiceOver still hears *which* raise this is
/// rather than a bare verb.
///
/// **It carries no button style, and that is what makes it Liquid Glass.** iOS
/// draws every bar item on its own glass capsule already - the same capsule the
/// back chevron sits in one item away - so a style here can only make it match
/// the bar less well. Neither of the two on offer is right: `.glassProminent`
/// is the accent-*tinted* variant, which renders a filled pill beside that
/// clear circle and is the reason this button read as a blue slab when it lived
/// in the entry; and `glassButtonStyle` is not a bar style at all, but the
/// full-width white-labelled CTA meant to sit over the water scene, which would
/// be wrong here in every dimension. The name invites the mistake - don't.
///
/// Watch this in the long locales. The bar is a fixed canvas holding this
/// label, the back chevron and a centre-aligned species name, so a long pair -
/// German "Großziehen" beside "Schneeflocken-Muräne" - is what would truncate
/// the title. There is no navigation-bar snapshot in the suite to catch it, so
/// it is a manual check.
///
/// Store-less (a closure) so it snapshots without seating a tank.
struct RaiseNextButton: View {

    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text("Encyclopedia.Detail.RaiseNext.Short", bundle: .module)
        }
        .accessibilityLabel(Text("Encyclopedia.Detail.RaiseNext.CTA", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Encyclopedia.raiseNext)
    }
}

/// What stands in for the bar button while a tank is already running.
///
/// The button is **removed**, not disabled: a greyed-out control reads as a bug
/// the user caused, where a sentence explains the rule - the tank you have is
/// the tank you finish. It lives in the entry rather than the bar because a bar
/// has no room for a sentence, and it is leading-aligned to read as a second
/// line of the status strip it sits under. (It was centred while it stood in
/// for a full-width button; that button is gone.)
///
/// Store-less so it renders without seating a tank into the shared slice.
struct RaiseNextBlockedNote: View {

    var body: some View {
        Text("Encyclopedia.Detail.RaiseNext.Blocked", bundle: .module)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.Encyclopedia.raiseNextBlocked)
    }
}

struct SpeciesDetailContent: View {

    let species: Species

    /// Passed straight through to `SpeciesInfoSections`; see there for why a
    /// closure and not a store. Defaulted so the snapshot suites, which render
    /// this view directly, keep constructing it with a species alone.
    var onVarietySelected: ((CreatureVariant) -> Void)? = nil

    var body: some View {
        VStack(spacing: 24) {
            hero
            SpeciesInfoSections(species: species, onVarietySelected: onVarietySelected)
        }
        .padding(.horizontal, Self.contentPadding)
        .padding(.vertical, 24)
    }

    /// The inset this entry's column sits at, which the bleeding hero has to
    /// cancel. Named so the two cannot drift apart.
    static let contentPadding: CGFloat = 20

    @ViewBuilder
    private var heroArt: some View {
        if let photo = species.encyclopediaPhotoImage() {
            EncyclopediaPhotoHero(photo: photo, contentPadding: Self.contentPadding)
        } else {
            EncyclopediaHeroPlate {
                Image(systemName: species.symbolPlaceholder)
                    .font(.system(size: 96, weight: .light))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 16) {
            heroArt
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                speciesText("Encyclopedia.Species.\(species.id).Name")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: species.scientificName)
                    .font(.body.italic())
                    .foregroundStyle(.secondary)
            }
            // Name + scientific name read as one identity phrase.
            .accessibilityElement(children: .combine)
        }
    }
}

/// The species facts shown beneath a hero: conservation/theme badges, the
/// Size·Lifespan·Range quick-facts row, the "did you know" overview + fact
/// bullets, the Habitat/Diet/Behavior sections, and the life-stage list.
///
/// Extracted from `SpeciesDetailContent` so the gallery's creature detail can
/// reuse the exact same content. It must live in the Encyclopedia target
/// because every string resolves against this target's `Bundle.module`.
public struct SpeciesInfoSections: View {

    let species: Species

    /// The morph the creature on this page is actually wearing, where there is
    /// a creature - the tank's own, or the one frozen into an archived record.
    ///
    /// `nil` on the Encyclopedia's species page, which describes the species
    /// rather than any one animal, so that screen keeps the plain roster it had.
    /// Both other callers already had this and were already drawing the hero
    /// art with it; the reference block underneath was the one part still
    /// describing a generic goldfish to somebody looking at their Shubunkin.
    let variantID: String?

    /// Resolved here rather than passed in, on the precedent
    /// `HostedWebPageLinkPolicy` sets for a `@Dependency` outside a reducer.
    /// The three screens that mount this view - the species page, the creature
    /// detail sheet and the gallery entry - all describe the same species the
    /// same way, so which varieties it has is a fact about the species rather
    /// than something a caller should be able to get wrong. Threading it
    /// through would also have made two of those callers resolve a repository
    /// they otherwise have no use for.
    @Dependency(\.variantRepository) private var variantRepository

    /// What to do when a variety row is tapped, or `nil` to leave the rows as
    /// plain reference lines.
    ///
    /// A closure rather than a store because this view is store-less and reused
    /// verbatim by three screens, only two of which can push. The Gallery tab's
    /// two hosts - the species entry and the archived-creature entry - pass one
    /// and get the morph entry; the tank's creature-detail sheet passes nothing,
    /// because there the tank's own morph button is the way to change colours
    /// and a page offering to do it again from inside a modal is a second door
    /// to the same room.
    ///
    /// **The chevron follows this, not the other way round.** A row that looks
    /// tappable and is not is the failure this app has been caught by four
    /// times, so the disclosure indicator appears only where a tap goes
    /// somewhere.
    var onVarietySelected: ((CreatureVariant) -> Void)?

    public init(
        species: Species,
        variantID: String? = nil,
        onVarietySelected: ((CreatureVariant) -> Void)? = nil
    ) {
        self.species = species
        self.variantID = variantID
        self.onVarietySelected = onVarietySelected
    }

    public var body: some View {
        VStack(spacing: 24) {
            metadata
            quickFacts
            facts
            infoSection("Encyclopedia.Detail.Habitat", field: "Habitat")
            infoSection("Encyclopedia.Detail.Diet", field: "Diet")
            infoSection("Encyclopedia.Detail.Behavior", field: "Behavior")
            stageSection
            if !varieties.isEmpty {
                varietySection
            }
        }
    }

    /// The cultivated varieties this species has, gated on their art the same
    /// way the offer is - so the reference can never name a variety it cannot
    /// draw, and a delivery of sprites lights up both surfaces at once.
    ///
    /// Gating matters more here than it looks: `image(_:variant:)` falls back
    /// to the canonical sprite, so an ungated row would put a plain orange
    /// goldfish next to the word "Shubunkin", which reads as wrong rather than
    /// as pending.
    private var varieties: [CreatureVariant] {
        variantRepository
            .variants(forSpeciesID: species.id)
            .filter { species.resolvesEveryStage(variant: $0.id) }
    }

    /// The variety this page's creature is wearing, if it is wearing one that
    /// this build can draw.
    ///
    /// Resolved out of `varieties` rather than the repository directly, so it
    /// inherits the art gate: a morph whose sprites have not shipped leaves the
    /// page species-level instead of retitling it after a variety it cannot
    /// show. Same rule the offer is under.
    private var wornVariety: CreatureVariant? {
        guard let variantID else { return nil }
        return varieties.first { $0.id == variantID }
    }

    private var metadata: some View {
        HStack(spacing: 8) {
            ConservationBadge(status: species.conservationStatus)
            Text(themeKey, bundle: .module)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.tertiary, in: Capsule())
                .foregroundStyle(.secondary)
        }
    }

    /// The page's did-you-know block, which belongs to **whichever animal the
    /// reader is actually looking at**.
    ///
    /// On a creature wearing a morph that is the morph: its provenance, its
    /// description and its three facts, in place of the species'. Somebody
    /// raising a Shubunkin opening this sheet was being told that goldfish were
    /// domesticated in China - true, and not what they came for. The species'
    /// own facts are not lost, they are on the Encyclopedia's species page,
    /// which is the screen about the species.
    ///
    /// Everything else on this page stays species-level on purpose. A morph is
    /// pigment, so the habitat, diet, behaviour, size, lifespan, range and
    /// conservation status of a Shubunkin *are* the goldfish's, and there is no
    /// morph-specific version of any of them to swap in.
    @ViewBuilder
    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Encyclopedia.Detail.DidYouKnow", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            if let variant = wornVariety {
                Text(LocalizedStringKey(variant.originKey), bundle: .sharedUI)
                    .font(.caption)
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.tint)

                Text(LocalizedStringKey(variant.encyclopediaProseKey), bundle: .sharedUI)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(1...CreatureVariant.factCount, id: \.self) { index in
                    FactBullet(morphFactKey: variant.factKey(index))
                }
            } else {
                speciesText("Encyclopedia.Species.\(species.id).Description")
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(1...3, id: \.self) { index in
                    FactBullet(speciesID: species.id, index: index)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quickFacts: some View {
        HStack(alignment: .top, spacing: 0) {
            quickFact("Encyclopedia.Detail.Size", field: "Size")
            quickFactDivider
            quickFact("Encyclopedia.Detail.Lifespan", field: "Lifespan")
            quickFactDivider
            quickFact("Encyclopedia.Detail.Range", field: "Range")
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        }
    }

    private var quickFactDivider: some View {
        Divider().frame(height: 38)
    }

    private func quickFact(_ labelKey: LocalizedStringKey, field: String) -> some View {
        VStack(spacing: 4) {
            Text(labelKey, bundle: .module)
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            speciesText("Encyclopedia.Species.\(species.id).\(field)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        // Label + value read as one fact ("Size, Up to 30 cm") rather than two stops.
        .accessibilityElement(children: .combine)
    }

    private func infoSection(_ titleKey: LocalizedStringKey, field: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titleKey, bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            speciesText("Encyclopedia.Species.\(species.id).\(field)")
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stageSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Encyclopedia.Detail.Stages", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 8) {
                // Iterates the species's own stage list (variable per
                // species — a 5-stage goldfish renders 5 rows, a future
                // 6-stage jellyfish renders 6) instead of a fixed
                // CreatureStage enum. Stage names are localization keys
                // resolved against the SharedUI bundle (not Encyclopedia's),
                // so a single species's growth-stage strings work across
                // every feature that lists them.
                ForEach(Array(species.growthStages.enumerated()), id: \.element.id) { (index, stage) in
                    HStack(spacing: 12) {
                        Text(verbatim: "\(index + 1).")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.tertiary)
                        Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    // Ordinal + stage name read as one row ("1. Hatchling").
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The species' named cultivated varieties, under its life stages: two
    /// lists of the forms one animal takes, the first by age and the second by
    /// breeding.
    ///
    /// Deliberately priceless. A row shows no cost and never opens the offer
    /// sheet, because this is the reference surface and a variety is a thing
    /// that exists in the world rather than a thing for sale - the same
    /// reasoning that keeps a price off the tank's morph button. Where a morph
    /// is bought is the offer sheet; this is where you read about one.
    ///
    /// It is no longer read-*only*: where the host can push, a row opens the
    /// variety's own entry (`MorphDetailFeature`). Nothing about that is a
    /// sale - the entry is a page of prose, art and facts, and the one action
    /// on it hands the tank a morph the user may already own.
    ///
    /// Name, provenance and description are the morph's own strings, resolved
    /// from `SharedUI` exactly as the growth-stage names above are, so the
    /// offer sheet and the encyclopedia can never describe one variety two
    /// ways. The three "did you know" facts are left to the row's own entry: at
    /// five varieties they would put fifteen more bullets on a page that
    /// already carries three, and this section is a list of what exists with a
    /// door on each line rather than an entry per variety.
    private var varietySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Encyclopedia.Detail.Varieties", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(varieties) { variant in
                    if let onVarietySelected {
                        Button {
                            onVarietySelected(variant)
                        } label: {
                            varietyRow(variant, isWorn: variant.id == variantID, isTappable: true)
                        }
                        // `.plain` so the row keeps its own colours: the accent
                        // tint a bordered style applies would repaint the
                        // provenance line, the name and the badge in one
                        // colour, which is most of what the row says.
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(AccessibilityID.Encyclopedia.varietyRow(variant.id))
                    } else {
                        varietyRow(variant, isWorn: variant.id == variantID, isTappable: false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One variety: a thumbnail, a name, a provenance and a line, marked when
    /// the creature on this page is wearing it.
    ///
    /// **The chevron is conditional on the row actually going somewhere.** It
    /// is not decoration - three times over this app has found an unlabelled
    /// control to be one nobody uses, and the inverse is worse: a row that
    /// advertises a destination it does not have. So the indicator tracks
    /// `onVarietySelected` exactly.
    ///
    /// The morph's full prose and its three facts live on the entry behind the
    /// row rather than in it. Where a page's own creature *is* wearing one, the
    /// "did you know" block above has already swapped to that morph's - so the
    /// depth is where the creature is either way, and this stays a roster.
    private func varietyRow(_ variant: CreatureVariant, isWorn: Bool, isTappable: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            varietyThumbnail(variant, isWorn: isWorn)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    if isWorn {
                        // The ring alone would be an unlabelled marker, which
                        // this app has been caught by three times. The word is
                        // deliberately about the *variety* rather than the
                        // animal: a possessive agreeing with a species name
                        // would need a gender per species in German, Italian
                        // and Portuguese, where one agreeing with the fixed
                        // noun "variety" is invariant in every catalog.
                        Text("Encyclopedia.Detail.Varieties.Yours", bundle: .module)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: Capsule())
                    }
                }

                // Same treatment the offer sheet gives it, so the provenance
                // line reads as one piece of content across the two screens
                // rather than two.
                Text(LocalizedStringKey(variant.originKey), bundle: .sharedUI)
                    .font(.caption2)
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.tint)

                Text(LocalizedStringKey(variant.blurbKey), bundle: .sharedUI)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isTappable {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    // Centred against the whole row, not against the name.
                    //
                    // The stack is `.top`-aligned so the disc lines up with the
                    // name, which is right for those two and wrong for the
                    // disclosure indicator - a chevron pinned to the top of a
                    // three-line block reads as belonging to the first line
                    // rather than to the row. `maxHeight: .infinity` makes this
                    // the one flexible child, so it takes the height the text
                    // block sets and centres inside it. **Not a `.padding`
                    // nudge**, which is what it was: a fixed offset is only
                    // correct for one row height, and these rows vary by name
                    // length, locale and Dynamic Type.
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        // Name, provenance and description read as one entry, the way the stage
        // rows above read as one row each. Combining also gives the enclosing
        // button a name, which it has none of otherwise.
        .accessibilityElement(children: .combine)
    }

    /// The variety's **hero** art in a disc, smaller than the offer sheet's
    /// strip because this is a line in a list rather than a thing being chosen
    /// between. The worn one takes that strip's ring, so the mark means the
    /// same thing on both screens.
    ///
    /// **Hero rather than the terminal-stage sprite, for the shape reason the
    /// tank's morph button is under.** A fish in profile is roughly 3:1, so
    /// fitting one into a circle leaves a thin band of colour and a lot of
    /// empty disc - and colour is the entire subject of this row. The hero is
    /// the simplified, near-square card art drawn to read at exactly this size.
    ///
    /// The `image(_:variant:)` fallback to the canonical hero is bounded by the
    /// same thing the morph button and the naming step's sheet already depend
    /// on: every shipped morph has one. Note the art gate above probes *stages*,
    /// so it does not itself prove a hero exists - if a morph ever ships without
    /// one it would draw a plain orange goldfish beside the word "Shubunkin" on
    /// three surfaces at once, and the gate is where that gets fixed.
    private func varietyThumbnail(_ variant: CreatureVariant, isWorn: Bool) -> some View {
        Group {
            if let art = species.image(.hero, variant: variant.id) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.system(size: 18, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 44, height: 44)
        .padding(5)
        .background { Circle().fill(Color(uiColor: .secondarySystemBackground)) }
        .overlay { Circle().strokeBorder(.tint, lineWidth: isWorn ? 2 : 0) }
        .accessibilityHidden(true)
    }

    private var themeKey: LocalizedStringKey {
        switch species.theme {
        case .freshwater:   return "Encyclopedia.Section.Freshwater"
        case .tropicalReef: return "Encyclopedia.Section.TropicalReef"
        case .deepSea:      return "Encyclopedia.Section.DeepSea"
        case .satoyama:     return "Encyclopedia.Section.Satoyama"
        case .amazon:       return "Encyclopedia.Section.Amazon"
        }
    }
}

private struct FactBullet: View {

    private let text: Text
    private let font: Font

    /// A species fact, out of this target's own catalog.
    init(speciesID: String, index: Int) {
        text = speciesText("Encyclopedia.Species.\(speciesID).Fact\(index)")
        font = .body
    }

    /// A morph fact, out of `SharedUI`'s. It takes the assembled key rather
    /// than a variant id because the two catalogs have different key shapes and
    /// live in different bundles - the bullet is what the two share, so that is
    /// what this type owns. Same size as a species fact, because on a creature
    /// wearing a morph these stand in the same slot.
    init(morphFactKey: String) {
        text = Text(LocalizedStringKey(morphFactKey), bundle: .sharedUI)
        font = .body
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "sparkle")
                .font(.footnote)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            text
                .font(font)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview("Encyclopedia") {
    EncyclopediaView(
        store: Store(initialState: EncyclopediaFeature.State()) {
            EncyclopediaFeature()
        }
    )
}
