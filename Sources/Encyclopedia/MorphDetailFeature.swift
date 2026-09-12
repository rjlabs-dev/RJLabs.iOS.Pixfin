import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI
import UIKit

extension CreatureVariant {

    /// The morph's encyclopedia prose where it has been written, and its
    /// one-line blurb where it has not.
    ///
    /// The probe is an **existence check only** - the value it resolves is
    /// thrown away, and the chosen key is still rendered through
    /// `Text(LocalizedStringKey:)`, so the prose the reader sees follows the
    /// environment locale rather than the process language. That distinction is
    /// what makes an eager lookup safe here: a key is in the catalog for every
    /// localization or for none, so asking the default bundle whether it exists
    /// answers for all nine.
    ///
    /// Shared by the Varieties list's own "did you know" swap and by the morph
    /// entry below, so the two can never describe one variety two ways.
    var encyclopediaProseKey: String {
        let sentinel = "\u{1}pixfin.missing"
        let probe = Bundle.sharedUI.localizedString(
            forKey: descriptionKey,
            value: sentinel,
            table: nil
        )
        return probe == sentinel ? blurbKey : descriptionKey
    }
}

// MARK: - Feature

/// The entry for one colour morph - **pushed** from a Varieties row on the
/// species entry or the archived-creature entry, one level below the species
/// it is a variety of.
///
/// It exists because the content did already and had nowhere to be read. Every
/// morph carries a provenance line, two paragraphs of prose and three facts,
/// and until this screen the prose rendered on exactly one surface (a creature
/// you already owned that was wearing it) and the facts on exactly two - that
/// one, and the offer sheet. So the reference content for a morph lived on the
/// sale screen, which is the inverse of the rule the Varieties list states in
/// its own doc comment.
///
/// **Everything species-level is deliberately absent.** A morph is pigment and
/// pattern only, so the habitat, diet, behaviour, size, lifespan, range and
/// conservation status of a Shubunkin *are* the goldfish's; repeating them here
/// would be the species entry with a different title, and the species entry is
/// one back-tap away. What this page has that nothing else does is the morph
/// developing across the growth stages - near-invisible at hatching,
/// unmistakable at maturity - which is the thing the $0.99 actually buys.
@Reducer
public struct MorphDetailFeature {

    public init() {}

    @ObservableState
    public struct State: Hashable {

        public let species: Species
        public let variant: CreatureVariant

        /// The active tank, read **live** rather than snapshotted at push time,
        /// for the reason the species entry reads it live: a tank can complete
        /// while this screen is up and the Tank tab is not (a background step
        /// delivery filling the steps bar, a water log from the wrist), and one
        /// can be seated by a CloudKit restore. A flag captured at push would
        /// leave the CTA stale in both directions until the user popped and
        /// came back.
        @Shared(.currentTank) var currentTank: Tank?

        public init(species: Species, variant: CreatureVariant) {
            self.species = species
            self.variant = variant
        }

        /// Whether this variety can be put on a creature right now, and if not,
        /// why - because the answer is worth a sentence rather than a greyed
        /// button.
        public enum WearState: Hashable, Sendable {
            /// A tank of this species is running and is not already wearing it.
            case wearable
            /// The creature in the tank is wearing this very variety.
            case worn
            /// A tank is running, but of some other species. Mid-tank
            /// abandonment is forbidden, so there is nothing to do but say so.
            case otherSpecies
            /// No tank, or a completed one. A finished tank freezes its morph
            /// at archival, so it takes no more colours either.
            case noTank

            /// The analytics value. Spelled out rather than derived from the
            /// case name so a rename cannot silently re-label a funnel.
            var analyticsName: String {
                switch self {
                case .wearable:     return "wearable"
                case .worn:         return "worn"
                case .otherSpecies: return "other_species"
                case .noTank:       return "no_tank"
                }
            }
        }

        var wearState: WearState {
            guard let tank = currentTank, !tank.isCompleted else { return .noTank }
            guard tank.companionSpecies.id == species.id else { return .otherSpecies }
            return tank.variantID == variant.id ? .worn : .wearable
        }

        var canWear: Bool { wearState == .wearable }

        // `@Shared` isn't `Hashable`, so `Hashable` can't be synthesized through
        // the wrapper. Hash the wrapped value, which is what the synthesized
        // `==` already compares.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(species)
            hasher.combine(variant)
            hasher.combine(currentTank)
        }
    }

    /// System back (drawn by the parent `NavigationStack`) pops the screen, so
    /// there is no close action and no `dismissed` delegate, per the
    /// pushed-screen convention.
    public enum Action: Sendable {
        case onLoad
        /// This entry is on screen again because something above it went away.
        ///
        /// Sent by the navigation stack, which is the only thing that can see
        /// which destination a pop or a tab return uncovered. It re-reports the
        /// view event and deliberately NOT the screen: the stack has already
        /// announced that.
        case screenReappeared
        case wearTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Put this variety on the creature in the tank. Named in this screen's
        /// own vocabulary - it knows nothing about tabs, sheets or StoreKit;
        /// whoever hosts it routes to the tank, where the offer sheet is owned
        /// and where a purchase can outlive this screen.
        ///
        /// It carries the species as well as the id because the receiver has to
        /// check the tank is still of this species before opening anything, and
        /// an id alone cannot say which animal it belongs to.
        case wearRequested(species: Species, variantID: String)
    }

    /// The entry's impression, shared by the first arrival and every reveal so the
    /// two can never describe a view differently.
    ///
    /// `wear_state` is what makes `encyclopedia_wear_morph_tapped` divisible: the
    /// Wear button exists in exactly one of the four states, so a view that could
    /// never have converted must not be pooled into the rate. That is also why
    /// this event has to fire on a reveal - it is the denominator, and one that
    /// under-counts biases the rate up.
    static func viewedCommand(state: State) -> AnalyticsCommand {
        .track(.init(
            id: .morphDetailViewed,
            properties: [
                .speciesId: .string(state.species.id),
                .theme:     .string(state.species.theme.analyticsName),
                .variantId: .string(state.variant.id),
                .wearState: .string(state.wearState.analyticsName),
            ]
        ))
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad, .screenReappeared:
                return .none

            case .wearTapped:
                // The button is removed in every other state, but the tank can
                // change between the render that drew it and the tap that gets
                // here - a wrist log completing it, a step delivery, a restore -
                // so the rule is enforced here and not only in the view.
                guard state.canWear else { return .none }
                return .send(.delegate(.wearRequested(
                    species: state.species,
                    variantID: state.variant.id
                )))

            case .delegate:
                return .none
            }
        }
        .analytics { state, action in
            switch action {

            // The entry announces a screen of its own, so `$screen_name` stops
            // reading `species_detail` for the whole time somebody is reading a
            // variety - the same gap the species entry itself had against
            // `gallery`.
            //
            // `wear_state` rides along because it is what makes
            // `encyclopedia_wear_morph_tapped` divisible. The button exists in
            // exactly one of the four states, so a view without it could never
            // have converted, and pooling those in understates the rate by
            // however many people read a variety with no tank running - which,
            // between tanks, is most of them.
            case .onLoad:
                return [.screen(.morphDetail), Self.viewedCommand(state: state)]

            // A reveal: a pop or a tab return put this entry back on screen. The
            // stack announces the screen, so this reports only the impression -
            // and it has to report one, or `$screen` out-counts
            // `morph_detail_viewed` and the browse-to-wear rate it is the
            // denominator for reads high.
            //
            // The state is re-read rather than replayed, which is the point of a
            // shared command: `wear_state` can genuinely differ between two views
            // of one entry, because a tank can start, finish or change species
            // while the user is away from the tab.
            case .screenReappeared:
                return [Self.viewedCommand(state: state)]

            // The browse-to-wear conversion, and the head of a third morph
            // funnel: everything downstream of it carries
            // `morph_entry_point: encyclopedia`, so reading a variety and buying
            // it is separable from the naming step and from the tank button.
            //
            // So this head carries it too, and it is constant because nothing
            // else emits this event. The alternative is a rate whose numerator
            // names its surface while its denominator does not, computable only
            // by someone who already knows which feature file emits which
            // event - the hidden mapping every other property on this funnel
            // exists to avoid.
            case .wearTapped:
                guard state.canWear else { return [] }
                return [.track(.init(
                    id: .encyclopediaWearMorphTapped,
                    properties: [
                        .morphEntryPoint: .string(MorphOfferEntryPoint.encyclopedia.rawValue),
                        .speciesId: .string(state.species.id),
                        .theme:     .string(state.species.theme.analyticsName),
                        .variantId: .string(state.variant.id),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct MorphDetailView: View {

    let store: StoreOf<MorphDetailFeature>

    public init(store: StoreOf<MorphDetailFeature>) {
        self.store = store
    }

    public var body: some View {
        // No self-wrapping `NavigationStack` and no close button: pushed onto
        // the parent stack, so SwiftUI supplies the system back chevron. The
        // `.vertical` axis and `containerRelativeFrame` mirror the species
        // entry, and for the same reason - the hero's edge-to-edge negative
        // inset must not widen the scrollable region and let the screen drift
        // sideways.
        ScrollView(.vertical) {
            MorphDetailContent(
                species: store.species,
                variant: store.variant,
                wearState: store.wearState
            )
            .containerRelativeFrame(.horizontal)
        }
        .onLoad { store.send(.onLoad) }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Encyclopedia.morphDetail)
        .navigationTitle(Text(LocalizedStringKey(store.variant.displayNameKey), bundle: .sharedUI))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Removed rather than disabled in the other three states: a
            // greyed-out control reads as a bug the user caused, where the line
            // in the entry explains which of the three it is. Same treatment
            // the species entry gives "Raise this one next".
            //
            // No button style, deliberately - iOS draws every bar item on its
            // own glass capsule already, and `glassProminentButtonStyle` would
            // render a filled accent pill beside the back chevron's clear one.
            if store.canWear {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { store.send(.wearTapped) } label: {
                        Text("Encyclopedia.Morph.Wear.Short", bundle: .module)
                    }
                    .accessibilityLabel(Text("Encyclopedia.Morph.Wear.CTA", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Encyclopedia.morphWear)
                }
            }
        }
    }
}

/// The entry's scrolling column, split from `MorphDetailView` so the snapshot
/// suites can render it through `.image(layout: .sizeThatFits)` without
/// fighting `ScrollView`'s lack of intrinsic height - and store-less, so they
/// seat no tank into the shared slice to reach all four wear states.
struct MorphDetailContent: View {

    let species: Species
    let variant: CreatureVariant
    let wearState: MorphDetailFeature.State.WearState

    /// The inset the column sits at, cancelled by the hero's negative padding
    /// when a photograph bleeds. Matches the species entry so the two read as
    /// the same kind of screen.
    private static let contentPadding: CGFloat = 20

    var body: some View {
        VStack(spacing: 24) {
            hero
            if let statusKey {
                MorphWearStatusNote(textKey: statusKey)
            }
            didYouKnow
            pigmentNote
        }
        .padding(.horizontal, Self.contentPadding)
        .padding(.vertical, 24)
    }

    // MARK: Hero

    /// The photograph where one has shipped, and the morph's own terminal-stage
    /// sprite where it has not.
    ///
    /// The sprite is the placeholder rather than the species' photograph on
    /// purpose: a picture of an orange common goldfish under the word "Black
    /// Moor" contradicts the page. The sprite is guaranteed present - the whole
    /// morph is gated on its art - and is unambiguously this variety, so the
    /// page is never headed by the wrong animal while the photographs are
    /// outstanding.
    @ViewBuilder
    private var heroArt: some View {
        if let photo = species.encyclopediaPhotoImage(variant: variant.id) {
            EncyclopediaPhotoHero(photo: photo, contentPadding: Self.contentPadding)
        } else {
            EncyclopediaHeroPlate {
                MorphStageArt(species: species, variant: variant, stage: species.growthStages.last)
                    .padding(16)
            }
        }
    }

    /// Species above, variety large, scientific name below.
    ///
    /// The species name is an eyebrow rather than a subtitle so the hierarchy
    /// is unambiguous in one read - a Shubunkin is a kind of goldfish, not the
    /// other way round. It is a **bare name with no preposition or article**,
    /// which is not a stylistic choice: "a variety of the goldfish" needs a
    /// gendered article in German, Italian and Portuguese, and the catalog
    /// carries no gender per species. The same trap is why the Varieties badge
    /// says "Yours" about the variety rather than about the animal.
    private var hero: some View {
        VStack(spacing: 16) {
            heroArt
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                species.displayNameText
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verbatim: species.scientificName)
                    .font(.body.italic())
                    .foregroundStyle(.secondary)
            }
            // Species, variety and scientific name read as one identity phrase.
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Status

    private var statusKey: LocalizedStringKey? {
        switch wearState {
        // Nothing: the bar button is on screen and says it better than a
        // sentence would.
        case .wearable:     return nil
        case .worn:         return "Encyclopedia.Morph.Status.Worn"
        case .otherSpecies: return "Encyclopedia.Morph.Status.OtherSpecies"
        case .noTank:       return "Encyclopedia.Morph.Status.NoTank"
        }
    }

    // MARK: Prose

    /// Provenance, prose and three facts - the morph's own, in the same slots
    /// and the same order the species entry gives the species'.
    ///
    /// The provenance line is how rarity is conveyed without a rarity tier: a
    /// morph is rare because it is a specific cultivated variety with a
    /// history, and saying so is both truer and more interesting than a star
    /// rating would be. Tiers are the first brick of the gacha economy this app
    /// is defined against.
    private var didYouKnow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Encyclopedia.Detail.DidYouKnow", bundle: .module)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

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
                MorphFactBullet(key: variant.factKey(index))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Footer

    /// Why this entry is shorter than a species entry, said once rather than
    /// left for the reader to notice as an omission.
    private var pigmentNote: some View {
        Text("Encyclopedia.Morph.PigmentNote", bundle: .module)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The line that stands in for the bar button in the three states where there
/// is nothing to wear this variety onto.
///
/// Store-less so it renders without seating a tank, and leading-aligned to read
/// as a status rather than as a banner - the same treatment
/// `RaiseNextBlockedNote` gets on the species entry.
struct MorphWearStatusNote: View {

    let textKey: LocalizedStringKey

    var body: some View {
        Text(textKey, bundle: .module)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.Encyclopedia.morphWearStatus)
    }
}

/// The morph at one growth stage, or the species' SF Symbol where the art has
/// not shipped.
///
/// The hero's placeholder is its only caller, drawing the terminal stage while
/// the morph photographs are outstanding. The fallback branch is unreachable
/// for anything the app actually offers - a morph is gated on every stage
/// resolving - but a `nil` image with no branch would be a blank plate.
struct MorphStageArt: View {

    let species: Species
    let variant: CreatureVariant
    let stage: GrowthStage?

    var body: some View {
        if let stage, let art = species.image(.stage(stage), variant: variant.id) {
            art.resizable().scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 20, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
        }
    }
}

/// A morph fact, out of `SharedUI`'s catalog.
///
/// A second bullet type rather than a reach into the species entry's private
/// one: that one is `private` to `EncyclopediaFeature.swift` and takes its
/// species facts from this target's bundle, so sharing it would mean exporting
/// a view whose whole job is two lines of layout.
struct MorphFactBullet: View {

    let key: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "sparkle")
                .font(.footnote)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(key), bundle: .sharedUI)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
