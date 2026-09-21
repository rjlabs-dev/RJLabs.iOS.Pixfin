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

        /// An unspent morph credit. Read live from shared state rather than
        /// handed back by a delegate: the offer sheet lives on `TankFeature`,
        /// and the credit it writes is the channel - exactly as a completed
        /// subscription reaches the pickers through `@Shared(.iapEntitlements)`
        /// rather than being fanned out to them.
        @Shared var pendingMorph: PendingMorph?

        /// Carried on the offer's impression event so the offer can be read per
        /// tank ordinal, and so subscribers can be separated from free users -
        /// the offer is shown to everyone, and whether that was right is one of
        /// the things this is meant to answer.
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        @Shared var entitlement: Entitlement

        /// The colour morph on offer for this species, or `nil` when the
        /// species has none or its art has not shipped. Re-derived on every
        /// load from `species` rather than remembered, because the user may
        /// have gone back and chosen a different creature.
        var offers: [CreatureVariant] = []

        /// Which morph the user picked in the sheet, or `nil` for canonical.
        ///
        /// Carried here rather than derived from the credit, because a
        /// subscriber applies a morph without any credit existing - so once a
        /// species offers more than one, the credit cannot be the only record
        /// of which was chosen.
        var chosenVariantID: String?

        /// StoreKit's localized price for the morph. `nil` hides the row: a
        /// price that will not load is a reason not to offer, not a reason to
        /// interrupt someone who came here to name a fish.
        var morphPrice: String?

        public init(
            theme: SpeciesTheme,
            journey: Journey,
            species: Species,
            // Injectable so a test gets an isolated credit rather than whatever
            // the on-disk slice happens to hold - and so writing one in a test
            // cannot leak into the next.
            pendingMorph: Shared<PendingMorph?> = Shared(wrappedValue: nil, .pendingMorph),
            // Injectable alongside the credit: together they decide whether the
            // morph is free, so a test has to own both.
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements)
        ) {
            self._pendingMorph = pendingMorph
            self._entitlement = entitlement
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
            // Screenshot capture only. The marketing video takes used to walk this same flow and
            // needed a different name here; none of them reaches this screen any more.
            if UITestLaunchArgument.screenshotMeet.isEnabled {
                // Matches the dev roster's betta, the same fixture-bookkeeping rule that puts
                // "Sunny" on the clownfish and "Seraph" on the angelfish: one name per species
                // across every fixture, so a creature is never called two things in one deck.
                // (It briefly did double duty as continuity with 03_Completed, which was a betta
                // too; that frame is an Amazon angelfish now, so this name stands on its own.)
                //
                // A plain pet name, deliberately - where the koi this used to walk took a real
                // nishikigoi variety name ("Kohaku"), because naming a koi by its variety is the
                // point of naming one at all. On a betta that move backfires: the colour-morph row
                // sits directly under this field offering five *named* varieties, so a fish called
                // Marble or Nemo would read as a label for the row rather than as a name the user
                // chose.
                self.creatureName = "Ember"
            }
            #endif
        }

        var canConfirm: Bool {
            !creatureName.trimmingCharacters(in: .whitespaces).isEmpty
        }

        /// Whether an unspent credit is in hand.
        var hasCredit: Bool { pendingMorph != nil }

        /// Whether this morph costs the user nothing.
        ///
        /// Two ways to get there, and they are not the same thing. A
        /// **subscriber** gets every morph on every tank, forever - it is part
        /// of what premium buys, so nothing is spent and no credit is touched.
        /// A **free user** gets one because they bought a credit and have not
        /// spent it yet.
        var morphIsFree: Bool { entitlement.isPremium || hasCredit }

        /// The ordinal the tank about to be created will carry, matching what
        /// `beginNewTank` assigns.
        var tankOrdinal: Int { lifetimeTanksStarted + 1 }

        // `@Shared` isn't `Hashable`, so the compiler can't synthesize
        // `Hashable` through the wrapper - and this State has to stay Hashable
        // because it is a `TankNavigationStackFeature.Path` element, like the
        // three picker states before it. Hash the wrapped values (what the
        // synthesized `==` already compares) with the rest.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(theme)
            hasher.combine(journey)
            hasher.combine(species)
            hasher.combine(creatureName)
            hasher.combine(offers)
            hasher.combine(chosenVariantID)
            hasher.combine(morphPrice)
            hasher.combine(pendingMorph)
            hasher.combine(lifetimeTanksStarted)
            hasher.combine(entitlement)
        }

        /// Whether the row is on screen at all. A price is only needed by
        /// someone who would have to pay one.
        var showsMorphRow: Bool { !offers.isEmpty && (morphPrice != nil || morphIsFree) }

        /// The morph the row previews: whichever the user picked, else the
        /// first on offer.
        var previewVariant: CreatureVariant? {
            offers.first { $0.id == chosenVariantID } ?? offers.first
        }

        /// The morph the tank is actually created with.
        ///
        /// Only ever one the user explicitly chose in the sheet. Being premium
        /// makes a morph free; it does not silently pick one for them.
        var confirmedVariantID: String? {
            guard morphIsFree else { return nil }
            return chosenVariantID
        }

        /// Applied when the sheet reports a confirmed morph. The parent calls
        /// this rather than writing the field, per the parent-to-child rule.
        public mutating func reduce(chosenVariantID: String?) {
            self.chosenVariantID = chosenVariantID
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
        case morphProductResponse(String?)
        case morphRowTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case confirmed(
            theme: SpeciesTheme,
            journey: Journey,
            species: Species,
            name: String,
            variantID: String?
        )
        /// Ask the parent to present the morph sheet. Deliberately not
        /// presented from here: this screen is a navigation-stack element, and
        /// confirming a tank collapses that stack, which cancels the in-flight
        /// effects of every element removed. A purchase running at that moment
        /// would be cancelled after StoreKit had already charged. `TankFeature`
        /// owns the sheet and outlives the stack, which is the same reason a
        /// locked-theme tap presents the paywall there rather than here.
        case morphOfferRequested(species: Species, variants: [CreatureVariant])
    }

    @Dependency(\.variantRepository) var variantRepository
    @Dependency(\.morphPurchaseService) var morphPurchaseService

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
                // Re-derived from the species on every load rather than kept,
                // because the user can go back and pick a different creature.
                //
                // Gated on the art actually being on disk, which is what lets
                // the morph catalog ship ahead of its sprites: nothing is ever
                // offered that cannot be drawn, and the art delivery turns the
                // offer on by itself with no code change.
                state.offers = variantRepository
                    .variants(forSpeciesID: state.species.id)
                    .filter { state.species.resolvesEveryStage(variant: $0.id) }
                guard !state.offers.isEmpty else { return .none }
                // Nothing to price for someone who is not being charged - a
                // subscriber and a credit alike get the row with no price on it.
                guard !state.morphIsFree else {
                    return .send(.morphProductResponse(nil))
                }
                // Captured explicitly: a `.run` body is `@Sendable`, and
                // naming the dependency bare would capture `self` - the reducer
                // - which is not Sendable.
                return .run { [morphPurchaseService] send in
                    let info = try? await morphPurchaseService.product()
                    await send(.morphProductResponse(info?.displayPrice))
                }

            case let .morphProductResponse(price):
                state.morphPrice = price
                return .none

            case .morphRowTapped:
                guard !state.offers.isEmpty else { return .none }
                return .send(.delegate(.morphOfferRequested(
                    species: state.species,
                    variants: state.offers
                )))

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
                    name: trimmed,
                    variantID: state.confirmedVariantID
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
                            // Tier on both the step's view and its confirm, like every
                            // other step of the flow, so the terminal rate splits by it.
                            .isPremium: .bool(state.entitlement.isPremium),
                        ]
                    )),
                ]

            case let .morphProductResponse(price):
                // Fired here rather than on `.onLoad` because the analytics
                // closure runs before the base reducer, so at load time the
                // offer has not been resolved yet. And only when the row will
                // actually be on screen: a price that failed to load hides it,
                // and an impression nobody saw is not one.
                //
                // `morph_entry_point` is constant here - this event is emitted
                // from nowhere else - and it rides along for exactly the reason
                // every other step of the funnel carries it: this is the
                // *denominator* the naming step's `morph_offer_opened` is read
                // against, and a rate whose numerator names its surface while
                // its denominator does not can only be computed by someone who
                // already knows which feature file emits which event. An event
                // that needs a hidden mapping to be read is one that rots.
                //
                // No `variant_id`, on the rule the tank's own head keeps: a funnel
                // head names a morph only when the creature already has one, and
                // this impression fires on the first load, before anything can
                // have been chosen. It used to send the row's preview instead,
                // which is the species' first variety by construction - so every
                // naming impression in the app piled onto whichever variety leads
                // its species, and a per-variety read of the funnel showed that one
                // being offered and the other four never. It carried nothing
                // `species_id` does not already say.
                guard !state.offers.isEmpty, price != nil || state.morphIsFree else { return [] }
                return [.track(.init(
                    id: .morphOfferViewed,
                    properties: [
                        .morphEntryPoint: .string(MorphOfferEntryPoint.creatureNaming.rawValue),
                        .speciesId:   .string(state.species.id),
                        .morphChoiceCount: .int(state.offers.count),
                        .tankOrdinal: .int(state.tankOrdinal),
                        .isPremium:   .bool(state.entitlement.isPremium),
                        .hasCredit:   .bool(state.hasCredit),
                    ]
                ))]

            case .confirmTapped:
                guard state.canConfirm else { return [] }
                var props: [AnalyticsParameterId: AnalyticsValue] = [
                    .theme:     .string(state.theme.analyticsName),
                    .speciesId: .string(state.species.id),
                    .journeyId: journeyID,
                    // Read at the confirm, so someone who subscribed from the morph
                    // sheet's upsell a moment ago confirms as premium - which is right:
                    // the subscription is what they start this tank on.
                    .isPremium: .bool(state.entitlement.isPremium),
                ]
                // Absent rather than empty when the creature is canonical - a
                // blank string reads as its own variant in a breakdown.
                if let variantID = state.confirmedVariantID {
                    props[.variantId] = .string(variantID)
                }
                return [.track(.init(id: .themePickerConfirmed, properties: props))]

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
        VStack(spacing: 0) {
            ScrollView {
                CreatureNamingScreenContent(store: store)
            }
            CreatureNamingConfirmBar(store: store)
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
        .navigationTitle(Text("ThemePicker.Step.Naming.Title", bundle: .module))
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
            header
            VStack(spacing: 6) {
                nameField
                characterCount
            }
            morphRow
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
            if let art = store.species.image(.hero, variant: store.confirmedVariantID) {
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

    /// The colour-morph offer.
    ///
    /// A row on the screen, never an interstitial: the default stays canonical
    /// and one tap, and someone who came here to name a fish can name it and
    /// leave without ever engaging with this.
    @ViewBuilder
    private var morphRow: some View {
        if let offer = store.previewVariant, store.showsMorphRow {
            Button {
                // Tapping the row takes the keyboard down with it, which is
                // what the user means by the tap anyway.
                isNameFocused = false
                store.send(.morphRowTapped)
            } label: {
                HStack(spacing: 12) {
                    morphThumbnail(offer)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ThemePicker.Morph.Caption", bundle: .module)
                            .font(.caption)
                            .sceneOverlayForegroundStyle(secondary: true)
                        // A name once one is picked, otherwise the size of the
                        // choice. Naming the first of several before the user
                        // has chosen would advertise one morph and hide the
                        // rest, which is the opposite of what the row is for.
                        Group {
                            if store.chosenVariantID != nil || store.offers.count == 1 {
                                Text(LocalizedStringKey(offer.displayNameKey), bundle: .sharedUI)
                            } else {
                                Text("ThemePicker.Morph.Choices \(store.offers.count)", bundle: .module)
                            }
                        }
                        .font(.body.weight(.medium))
                        .sceneOverlayForegroundStyle()
                    }
                    Spacer(minLength: 8)
                    // A price only for someone who would pay one. A free morph
                    // leaves the slot empty rather than saying "Included":
                    // starting a tank needs premium, so everybody who reaches
                    // this step gets the morph free, and the word sat on every
                    // row telling nobody anything.
                    if !store.morphIsFree, let price = store.morphPrice {
                        Text(verbatim: price)
                            .font(.subheadline.weight(.medium))
                            .sceneOverlayForegroundStyle()
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .sceneOverlayForegroundStyle(secondary: true)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                // INSIDE the label, and that placement is the whole point.
                // `.buttonStyle(.plain)` hit-tests the label's drawn content,
                // so the `Spacer` gap between the name and the price was dead
                // and only the glyphs responded - the row read as "the chevron
                // is the button". A `contentShape` on the *outside* shapes the
                // enclosing view instead, which is why one was already there
                // and changed nothing.
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            // NOT `interactive: true`, deliberately. The interactive variant
            // installs its own touch handling, and on this screen - the only
            // glass control in the app that shares a screen with a keyboard -
            // that competes with the keyboard's dismiss gesture for the first
            // tap and the Button's action never runs. The quick-stat pills can
            // use the interactive variant safely because nothing on the tank
            // screen takes first responder.
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.CreateTank.morphRow)
        }
    }

    /// The morph at its terminal stage - what the creature actually ends up
    /// looking like, which is the thing being offered.
    ///
    /// Drawn directly rather than through `CreatureHeroArt`, whose smallest
    /// preset carries a 28pt inset that would leave nothing of a 44pt thumbnail.
    @ViewBuilder
    private func morphThumbnail(_ offer: CreatureVariant) -> some View {
        Group {
            if let stage = store.species.growthStages.last,
               let art = store.species.image(.stage(stage), variant: offer.id) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: store.species.symbolPlaceholder)
                    .font(.system(size: 22, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 44, height: 44)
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

}

/// The step's primary action, pinned to the bottom safe area rather than sitting
/// at the end of the scroll. `ThemePickerContinueBar` carries the reasoning -
/// why pinned rather than a nav-bar item, why the scroll view ends here instead
/// of running under it, why the pulse freezes while disabled, and why it is a
/// view of its own rather than an inline closure.
///
/// This step gains the most from it: the name field auto-focuses, so the
/// keyboard is up on arrival and the confirm CTA used to be behind it. A bottom
/// safe-area inset rides above the keyboard, which is the one place this button
/// has always needed to be.
struct CreatureNamingConfirmBar: View {

    @Bindable var store: StoreOf<CreatureNamingFeature>

    /// Passed as a value rather than read from the environment:
    /// `accessibilityReduceMotion` is read-only, so a snapshot suite cannot
    /// override it, and the pulse has to be freezable for a deterministic
    /// baseline. Same reason `EmptyStateView` threads it.

    var body: some View {
        // Translucent clear-glass CTA over the water (the style owns the
        // font / width / padding / white label).
        Button {
            store.send(.confirmTapped)
        } label: {
            Text("ThemePicker.CTA.Confirm", bundle: .module)
        }
        // Accent-tinted, like every other CTA carrying the attention pulse. A clear
        // capsule takes its colour from what is behind it, and behind this is the
        // water - so the one control moving the screen forward ended up with no
        // colour of its own. The two travel together now: if it pulses, it is tinted.
        .glassButtonStyle(tint: .accentColor)
        .disabled(!store.canConfirm)
        .accessibilityIdentifier(AccessibilityID.CreateTank.nameConfirm)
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
