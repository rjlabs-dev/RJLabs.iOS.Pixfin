import Analytics
import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground

@Reducer
public struct EncyclopediaFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {
        var sectionsByTheme: [SpeciesTheme: [Species]]
        /// App-wide premium entitlement — written only by
        /// `SubscriptionService` implementations (purchase / restore /
        /// launch reconcile / renewal updates); locked-section gating reads
        /// the same slice every other premium surface does.
        @Shared(.iapEntitlements) var entitlement: Entitlement

        public init() {
            self.sectionsByTheme = [:]
        }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper. Hash the wrapped entitlement value
        // (what the synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(sectionsByTheme)
            hasher.combine(entitlement)
        }
    }

    public enum Action: Sendable {
        case onLoad
        case speciesTapped(Species)
        case lockedSectionTapped(SpeciesTheme)
        case closeTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// A species row was tapped — the navigation stack that hosts the
        /// Encyclopedia pushes the species detail. Carries the tapped species
        /// so the parent builds the detail state without re-resolving it.
        case speciesSelected(Species)
        case subscribePromptTapped(SpeciesTheme)
        case dismissed
    }

    @Dependency(\.speciesRepository) var speciesRepository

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

            case let .speciesTapped(species):
                // The detail is owned by the parent navigation stack now (a
                // pushed `SpeciesDetailFeature`), so just announce the tap —
                // the stack appends the detail screen.
                return .send(.delegate(.speciesSelected(species)))

            case let .lockedSectionTapped(theme):
                guard theme.isPremium else { return .none }
                return .send(.delegate(.subscribePromptTapped(theme)))

            case .closeTapped:
                return .send(.delegate(.dismissed))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
            case .onLoad:
                return [
                    .screen(.encyclopedia),
                    .track(.init(
                        id: .encyclopediaCatalogViewed,
                        properties: [.isPremium: .bool(state.entitlement.isPremium)]
                    )),
                ]

            case let .speciesTapped(species):
                return [.track(.init(
                    id: .encyclopediaSpeciesTapped,
                    properties: [
                        .speciesId: .string(species.id),
                        .theme:     .string(species.theme.analyticsName),
                    ]
                ))]

            case let .lockedSectionTapped(theme):
                guard theme.isPremium else { return [] }
                return [.track(.init(
                    id: .encyclopediaLockedSectionTapped,
                    properties: [.theme: .string(theme.analyticsName)]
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
                Button {
                    store.send(.lockedSectionTapped(theme))
                } label: {
                    LockedSectionCell(theme: theme)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.Encyclopedia.lockedSection(theme))
            }
        }
    }

    private func isUnlocked(_ theme: SpeciesTheme) -> Bool {
        !theme.isPremium || store.entitlement.isPremium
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
        /// is not - a HealthKit background step delivery filling the steps bar,
        /// a water log from the wrist - and a tank can be seated by a CloudKit
        /// restore. A flag captured at push would therefore leave the CTA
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
        case raiseNextTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The user asked to make this species the companion of their next
        /// tank. Named in this screen's own vocabulary - it knows nothing about
        /// tabs or navigation stacks; whoever hosts it decides where that goes.
        case raiseNextRequested(Species)
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .raiseNextTapped:
                // The CTA is replaced while a tank is in flight, but the tank
                // can be seated between render and tap (a wrist log finishing
                // the previous one, a CloudKit restore landing), so the rule is
                // enforced here and not only in the view.
                guard state.canRaiseNext else { return .none }
                return .send(.delegate(.raiseNextRequested(state.species)))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {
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
        // The status strip and the CTA sit *outside* `SpeciesDetailContent` on
        // purpose. That view is reused verbatim by the gallery entry and the
        // creature detail, and it is snapshotted directly across every species
        // and language - so putting anything collection-flavoured inside it
        // would leak this screen's framing into two others and re-record a
        // large baseline set for nothing.
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                SpeciesCollectionStrip(raisedCount: store.raisedCount, species: store.species)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                SpeciesDetailContent(species: store.species)

                RaiseNextCallout(
                    canRaise: store.canRaiseNext,
                    onTap: { store.send(.raiseNextTapped) }
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .containerRelativeFrame(.horizontal)
        }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Encyclopedia.speciesDetail)
        .navigationTitle(speciesText("Encyclopedia.Species.\(store.species.id).Name"))
        .navigationBarTitleDisplayMode(.inline)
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

/// The "raise this one next" CTA and its calm stand-in.
///
/// When a tank is already running the button is **replaced**, not disabled: a
/// greyed-out control reads as a bug the user caused, where a sentence explains
/// the rule - the tank you have is the tank you finish.
///
/// Store-less (a `Bool` and a closure) so both states are directly
/// snapshottable without seating a tank into the shared slice.
struct RaiseNextCallout: View {

    let canRaise: Bool
    let onTap: () -> Void

    var body: some View {
        Group {
            if canRaise {
                Button(action: onTap) {
                    Text("Encyclopedia.Detail.RaiseNext.CTA", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                // The prominent style, not the clear over-water one: this
                // screen is on a plain `.background`, and `glassButtonStyle`
                // draws a white label meant to sit over the water scene.
                .glassProminentButtonStyle()
                .accessibilityIdentifier(AccessibilityID.Encyclopedia.raiseNext)
            } else {
                Text("Encyclopedia.Detail.RaiseNext.Blocked", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier(AccessibilityID.Encyclopedia.raiseNextBlocked)
            }
        }
    }
}

struct SpeciesDetailContent: View {

    let species: Species

    var body: some View {
        VStack(spacing: 24) {
            hero
            SpeciesInfoSections(species: species)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }

    @ViewBuilder
    private var heroArt: some View {
        if let art = species.encyclopediaPhoto() {
            art
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                // Negative inset cancels SpeciesDetailContent's .padding(.horizontal, 20)
                // so the photo bleeds to both screen edges.
                .padding(.horizontal, -20)
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 160, height: 160)
                .background {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.tertiary)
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

    public init(species: Species) {
        self.species = species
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
        }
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

    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Encyclopedia.Detail.DidYouKnow", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            speciesText("Encyclopedia.Species.\(species.id).Description")
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(1...3, id: \.self) { index in
                FactBullet(speciesID: species.id, index: index)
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

    let speciesID: String
    let index: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "sparkle")
                .font(.footnote)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            speciesText("Encyclopedia.Species.\(speciesID).Fact\(index)")
                .font(.body)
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
