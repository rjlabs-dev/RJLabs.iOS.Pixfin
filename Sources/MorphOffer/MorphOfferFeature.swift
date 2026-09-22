import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// The colour-morph sheet.
///
/// **Every morph is free to anyone who can open the app.** It used to be a
/// $0.99 consumable for a free user and free only with a subscription; the hard
/// paywall removed the tier that distinction described, so the sheet sells
/// nothing and there is no price, no credit and no StoreKit round trip in it.
/// What is left is a chooser: pick a colouring, or take the one on the creature
/// back off.
///
/// **Still owned by `TankFeature` rather than by the naming step that opens
/// it**, and that placement is the whole reason this is its own target. The
/// naming step lives in a `NavigationStack` path element, and confirming a tank
/// collapses that path, which cancels the in-flight effects of every element
/// removed. The paywall solved this exact shape by living on Tank and
/// overlaying the pushed picker, so this follows it - and the arrangement
/// outlived the purchase that first demanded it, because the sheet's `.applied`
/// delegate still has to survive the screen that requested it.
@Reducer
public struct MorphOfferFeature {

    public init() {}

    @ObservableState
    /// `Equatable` rather than `Hashable`, because it holds a `@Shared` slice
    /// and `Shared` deliberately does not conform to `Hashable`.
    ///
    /// The three picker states work around that with a manual `hash(into:)`,
    /// but they have to: they are navigation-stack path elements. This is a
    /// sheet on `TankFeature.State`, which is itself only `Equatable`, so
    /// there is nothing to work around.
    public struct State: Equatable {

        public let species: Species
        /// Every morph this species offers, in catalog order.
        public let variants: [CreatureVariant]
        /// Whether the strip carries the species' own colouring alongside the
        /// morphs, as the way back off one.
        ///
        /// **True wherever a creature already exists, which is every surface but
        /// the naming step.** At the naming step nothing has been raised, so the
        /// entry would be an option to keep what you have and the dismiss button
        /// underneath already says that in words; over a tank there is a
        /// creature that may be wearing a colouring, so the way back has to be
        /// there and the sheet has to be able to open on "none of these".
        ///
        /// Derived from `entryPoint` rather than passed, because that value
        /// already *is* the distinction - the CTA and the dismiss copy both
        /// switch on it for the same reason, a creature that exists against one
        /// that does not - and a derived flag cannot drift from a caller that
        /// forgot to set it.
        ///
        /// It used to be `applied != nil || !ownedVariantIDs.isEmpty`, which was
        /// a way of asking "has this tank ever had a morph" while a morph cost
        /// money and a reverted one had to stay free to put back on. With every
        /// morph free there is nothing to remember and nothing to withhold.
        public let offersCanonical: Bool
        /// Which surface opened this sheet. Drives the funnel's `entry_point`
        /// and the one piece of copy that cannot be shared: the dismiss button
        /// says "keep the standard look" about a creature that does not exist
        /// yet, and something else about one that has been swimming for days.
        public let entryPoint: MorphOfferEntryPoint

        /// Which one the sheet is showing. **Nil is the species' own colouring**
        /// rather than "nothing selected": the strip always has exactly one
        /// entry ringed, and where `offersCanonical` that entry can be the
        /// creature with no morph on it.
        public var selectedVariantID: String?

        /// The standing tier of whoever opened the sheet. **Analytics only** -
        /// it decides nothing here, because every morph is free to everyone who
        /// can reach this screen. It rides `morph_offer_opened` on the rule the
        /// rest of the app keeps: `is_premium` means the tier, never "was let
        /// in", and under the hard paywall a `false` is somebody inside their
        /// grace rather than a free user.
        @Shared public var entitlement: Entitlement

        /// Whether `.onLoad` has already run for this presentation.
        ///
        /// The view's `.onLoad` is `@State`-guarded, so one `MorphOfferView` sends the
        /// action once - but two of them send it twice, and on one of this sheet's two
        /// routes two of them exist. Opened from the creature-naming step, the sheet is
        /// attached to Tank while the naming screen is pushed above it, and its content is
        /// built twice: a device log shows `morph_offer_opened` and `$screen morph_offer`
        /// arriving in pairs with nothing between them, on every open made that way.
        /// Opened from the tank's own morph button - no pushed destination - it fires
        /// exactly once.
        ///
        /// The same shape, the same route and the same guard as `PaywallFeature.didLoad`,
        /// which found it first. It matters more here than duplicate counting usually does:
        /// the whole argument for `morph_entry_point` existing is that the two surfaces
        /// convert differently, and this doubled precisely one of the two denominators.
        ///
        /// Why guarded here rather than in the view: the view-layer cause is unconfirmed,
        /// the reducer is where the cost lands, and a guard here is correct whatever
        /// rebuilds the view.
        var didLoad: Bool = false

        /// Fails when the species offers nothing: a sheet with no morph in it
        /// has nothing to show, nothing to sell and nothing to apply.
        ///
        /// Failable rather than defensive, and it costs the callers nothing -
        /// both assign straight into a `@Presents` optional, where nil already
        /// means "do not present", so no unwrapping appears anywhere. What it
        /// buys is that the invariant stops living in two call-site guards that
        /// a third caller could forget.
        public init?(
            species: Species,
            variants: [CreatureVariant],
            entryPoint: MorphOfferEntryPoint,
            /// The morph the creature is already wearing, so the sheet opens on
            /// it rather than on the first entry. Opening a sarasa goldfish's
            /// sheet on shubunkin is a sheet describing a fish that is not in
            /// the tank - and its CTA would then re-apply the wrong one.
            ///
            /// Nil at the naming step, where no creature exists yet and the
            /// first entry is the only sensible opening.
            selecting appliedVariantID: String? = nil,
            // Injectable so a test owns the tier the sheet reports rather than
            // whatever the on-disk slice happens to hold.
            entitlement: Shared<Entitlement> = Shared(wrappedValue: .notSubscribed, .iapEntitlements)
        ) {
            guard let lead = variants.first else { return nil }
            // Resolved rather than taken raw: a stale id from a species change
            // names a morph this roster does not have.
            let applied = variants.first { $0.id == appliedVariantID }
            self.species = species
            self.variants = variants
            self.entryPoint = entryPoint
            self.offersCanonical = entryPoint != .creatureNaming
            // Over a tank, whatever the creature is actually wearing - including
            // nothing, which is the canonical entry. At the naming step there is
            // no creature, so a stale id falls through to the roster's first
            // entry, which the guard above proves exists.
            self.selectedVariantID = offersCanonical ? applied?.id : (applied?.id ?? lead.id)
            self._entitlement = entitlement
        }

        /// The morph currently on show, or **nil for the species' own
        /// colouring**. Total by construction rather than by a fallback:
        /// `variants` is a `let` and the only writer is the strip, which draws
        /// its ids from that same array - so a non-nil id always resolves, and
        /// nil is a choice rather than a failure to find one.
        public var variant: CreatureVariant? {
            selectedVariantID.flatMap { id in variants.first { $0.id == id } }
        }

        /// Whether the sheet is showing the creature with no morph on it.
        public var isCanonicalSelected: Bool { selectedVariantID == nil }

        /// Every entry the strip draws, canonical **first** where it is offered:
        /// it is the baseline the morphs vary from, and a way back that trails
        /// the choices reads as a third choice rather than as the way back.
        public var selectorOptions: [String?] {
            // `Optional(_:)` rather than a bare `map(\.id)`: an array of
            // non-optionals will not concatenate with one of optionals, and a
            // key-path map cannot promote its result on the way out.
            let morphs = variants.map { Optional($0.id) }
            return offersCanonical ? [nil] + morphs : morphs
        }

        /// Whether the sheet offers a choice at all. One morph and no way back
        /// shows no selector - a picker of one is furniture.
        public var showsSelector: Bool { selectorOptions.count > 1 }

        /// The creature as it will actually look at the end of the tank. The
        /// terminal stage rather than the hero, because that is the promise
        /// being made: the sheet shows the exact sprite the tank ends on.
        public var terminalStage: GrowthStage? { species.growthStages.last }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onLoad
        /// Nil selects the species' own colouring - the way back off a morph,
        /// which the strip offers wherever a creature already exists.
        case variantSelected(String?)
        /// Confirm the entry under the cursor. Named for what it does rather
        /// than for what it used to cost: while the morph was a $0.99
        /// consumable this was `buyTapped`, and the selection could be a
        /// purchase, a redemption or a free re-apply depending on four inputs.
        /// It is now one thing on every route.
        case applyTapped
        case keepCanonicalTapped
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The sheet is finished with nothing chosen.
        case dismissed
        /// The user confirmed this morph, or **nil to take the morph off** and
        /// go back to the species' own colouring.
        case applied(variantID: String?)
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            case .onLoad:
                // Once per presentation - see `didLoad`. A second delivery is a
                // duplicated view, never a second open.
                guard !state.didLoad else { return .none }
                state.didLoad = true
                return .none

            case let .variantSelected(id):
                state.selectedVariantID = id
                return .none

            case .applyTapped:
                return .send(.delegate(.applied(variantID: state.selectedVariantID)))

            case .keepCanonicalTapped:
                return .send(.delegate(.dismissed))

            case .binding, .delegate:
                return .none
            }
        }
        .analytics { state, action in
            var base: [AnalyticsParameterId: AnalyticsValue] = [
                .speciesId:       .string(state.species.id),
                .morphEntryPoint: .string(state.entryPoint.rawValue),
            ]
            // Absent rather than blank on the canonical entry: an empty string
            // would read as its own variety in a breakdown. Only two events
            // take it from there - the sheet opening on it, and the dismiss -
            // and neither is about any particular morph. A selection made from
            // it is the third, and overwrites this with the morph it moved to,
            // because this state is the one being moved off.
            if let variant = state.variant {
                base[.variantId] = .string(variant.id)
            }
            switch action {
            case .onLoad:
                // Pre-base, so the flag still reads false on the delivery that counts and
                // true on any duplicate - the same read the reducer's guard above uses.
                // Without it the creature-naming surface reports twice the opens it had,
                // which is the one number `morph_entry_point` exists to compare.
                guard !state.didLoad else { return [] }
                return [
                    .screen(.morphOffer),
                    .track(.init(
                        id: .morphOfferOpened,
                        properties: base.merging([
                            .isPremium: .bool(state.entitlement.isPremium),
                        ]) { a, _ in a }
                    )),
                ]

            // Which variety the strip moved onto. The sheet's whole subject is a
            // choice between them, and until this event the only morphs ever
            // recorded were the one it opened on and the one that was confirmed
            // - so a sheet browsed end to end and closed reported interest in
            // nothing at all.
            case let .variantSelected(id):
                // The analytics closure runs before the base reducer, so
                // `state.selectedVariantID` is still the entry being moved OFF.
                // That is what makes a re-tap of the thumbnail already ringed
                // detectable, and it records nothing: the reducer writes the
                // same value, so counting it would inflate a per-variety
                // breakdown with taps that changed no selection.
                guard id != state.selectedVariantID else { return [] }
                var props = base
                // The NEW selection. `base` is built from that same pre-base
                // state and so still names the morph being left, which is the
                // one thing this event must not report. Assigned rather than
                // merged because assigning nil REMOVES the key, which is
                // exactly what the way back off a morph needs - it selects no
                // variety, and a blank id would read as its own in a breakdown.
                props[.variantId] = id.map(AnalyticsValue.string)
                return [.track(.init(id: .morphVariantSelected, properties: props))]

            case .keepCanonicalTapped:
                return [.track(.init(id: .morphDeclined, properties: base))]

            default:
                return []
            }
        }
    }
}

// MARK: - View

public struct MorphOfferView: View {

    @Bindable var store: StoreOf<MorphOfferFeature>

    public init(store: StoreOf<MorphOfferFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                MorphOfferScreenContent(store: store)
            }
            // On the ScrollView rather than the NavigationStack around it. An
            // identifier on a bare container propagates down and overwrites
            // every descendant leaf's - which would have collapsed the buy,
            // upsell and dismiss ids into this one and left them unqueryable.
            // A scroll view is a real element and holds its own.
            .accessibilityIdentifier(AccessibilityID.MorphOffer.root)
            .background(.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { store.send(.keepCanonicalTapped) }
                }
            }
        }
        .onLoad { store.send(.onLoad) }
    }
}

/// The sheet's content, split out so snapshot tests can render it at its
/// natural height instead of clipping to a viewport.
struct MorphOfferScreenContent: View {

    /// The sheet's own inset. Named rather than written twice because the
    /// selector's scrolling branch cancels it to reach the screen edges and
    /// then restores it as a content margin - two numbers that have to be the
    /// same one, or the carousel comes to rest out of line with the copy above
    /// and below it.
    static let horizontalPadding: CGFloat = 20

    @Bindable var store: StoreOf<MorphOfferFeature>

    var body: some View {
        VStack(spacing: 28) {
            creature
            selector
            copy
            facts
            cta
            // A separate row rather than part of the CTA group: confirming and
            // declining are different kinds of action, and at a shared 12pt
            // they read as peers.
            keepCanonical
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, 24)
    }

    /// The creature at its **terminal** stage, in the morph. This is what the
    /// tank ends on, so it is shown outright rather than left to a reveal.
    ///
    /// Pinned to the hero band's height, the way every other hero surface in
    /// the app pins it. Left unpinned it takes whatever height the sprite's own
    /// aspect and resolution cap happen to give it, so moving along the
    /// selector strip resized the artwork and shoved the whole sheet up and
    /// down beneath it - the strip itself, the copy, the facts and both
    /// buttons. What this screen exists to compare is colour, and colour is the
    /// one thing that cannot be compared while everything around it is moving.
    private var creature: some View {
        CreatureHeroArt(
            species: store.species,
            stage: store.terminalStage,
            variantID: store.selectedVariantID,
            metrics: .heroCard
        )
        // Width first, then height, matching the gallery entry and the creature
        // detail: `scaledToFit` on a landscape sprite otherwise proposes its own
        // natural width outward before the height frame ever sees it.
        .frame(maxWidth: .infinity)
        .frame(height: CreatureHeroArt.Metrics.heroCard.bandHeight)
    }

    private var copy: some View {
        VStack(spacing: 8) {
            if let variant = store.variant {
                Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                // Where the variety came from, and roughly when. This is how the
                // sheet says "rare" - a named cultivated variety with a history -
                // without a tier or a star rating, which is the gacha vocabulary
                // this app is defined against.
                Text(LocalizedStringKey(variant.originKey), bundle: .sharedUI)
                    .font(.caption)
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.tint)

                Text(LocalizedStringKey(variant.blurbKey), bundle: .sharedUI)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // The species itself, filling the same three slots a morph
                // fills, so moving along the strip changes the words and
                // nothing else. This entry used to drop the provenance line and
                // the facts, on the reasoning that both describe where a
                // *cultivated variety* came from - true, and it cost more than
                // it bought: the sheet collapsed upward on the one entry whose
                // whole job is to be compared against its neighbours.
                store.species.displayNameText
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)

                // The provenance slot, saying the analogous thing about the
                // animal rather than about a variety of it: a morph's line is
                // where it was bred, and this one is what the creature actually
                // is. Italic rather than the morph's uppercase, because a
                // binomial is set italic and that is how every other screen in
                // the app draws this one - same size and the same single line,
                // so the slot holds still either way.
                Text(verbatim: store.species.scientificName)
                    .font(.caption.italic())
                    .foregroundStyle(.tint)

                Text("MorphOffer.Canonical.Blurb", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The morphs this species offers, as a row of thumbnails - led by the
    /// species' own colouring wherever a creature already exists.
    ///
    /// Hidden when that leaves only one entry - a picker of one is furniture.
    /// The selected entry is ringed rather than merely brightened, so selection
    /// survives a morph whose own colours are pale.
    ///
    /// A plain centred row while the entries fit, a horizontal carousel once
    /// they do not. The goldfish carries five morphs, and with the way back
    /// that is six entries of 64pt at 12pt spacing - 444pt against the 335pt of
    /// content a 375pt phone leaves, and the 390pt a 430pt one does. Reaching
    /// straight for a scroll view would fix that and charge every *other*
    /// species for it: a betta's three would sit against the leading edge where
    /// they are centred today. `ViewThatFits` takes the row while it fits, so
    /// only the species that overflows pays.
    ///
    /// The scrolling branch bleeds to the screen edges - a negative outer
    /// padding against the sheet's own, restored as a content margin - so
    /// entries scroll out under the margin instead of stopping short of it, and
    /// it opens scrolled to the entry the sheet opened on. Without that a user
    /// wearing the last morph would find their own creature's swatch off screen
    /// on a sheet whose whole job is comparing it against its neighbours.
    @ViewBuilder
    private var selector: some View {
        if store.showsSelector {
            ViewThatFits(in: .horizontal) {
                selectorRow
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        selectorRow
                    }
                    .contentMargins(.horizontal, Self.horizontalPadding, for: .scrollContent)
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, -Self.horizontalPadding)
                    .onAppear { proxy.scrollTo(store.selectedVariantID, anchor: .center) }
                }
            }
        }
    }

    private var selectorRow: some View {
        HStack(spacing: 12) {
            ForEach(store.selectorOptions, id: \.self) { variantID in
                let isSelected = variantID == store.selectedVariantID
                Button {
                    store.send(.variantSelected(variantID))
                } label: {
                    thumbnail(variantID)
                        .frame(width: 56, height: 56)
                        .padding(4)
                        .background {
                            Circle().fill(Color(uiColor: .secondarySystemBackground))
                        }
                        .overlay {
                            Circle()
                                .strokeBorder(.tint, lineWidth: isSelected ? 3 : 0)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                // The glyph carries no name, so the morph's own is the label
                // - or the species' own, which is exactly what the canonical
                // entry means. Selection is a trait rather than a second
                // announcement.
                .accessibilityLabel(optionLabel(variantID))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier(AccessibilityID.MorphOffer.option(variantID))
            }
        }
    }

    /// The strip's label for one entry: the morph's name, or the species' own
    /// for the canonical entry.
    private func optionLabel(_ variantID: String?) -> Text {
        guard
            let variantID,
            let variant = store.variants.first(where: { $0.id == variantID })
        else { return store.species.displayNameText }
        return Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI)
    }

    private func thumbnail(_ variantID: String?) -> some View {
        Group {
            if let stage = store.terminalStage,
               let art = store.species.image(.stage(stage), variant: variantID) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: store.species.symbolPlaceholder)
                    .font(.system(size: 22, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .accessibilityHidden(true)
    }

    /// Three "did you know" bullets, on every entry the strip offers - the way
    /// back included.
    ///
    /// Left-aligned sparkle bullets, deliberately the same shape the
    /// Encyclopedia uses for species facts - a morph is the same kind of
    /// content as a species, so it should not invent its own presentation.
    ///
    /// **The canonical entry carries three of its own rather than none**, which
    /// reverses an earlier call. Dropping them was defensible on content
    /// grounds - a morph's facts are about a cultivated variety and the way
    /// back is not one - but it made this the only entry that resized the
    /// sheet, so the thing being compared moved every time somebody compared
    /// it. What fills the slot is not the species' biology, which belongs to
    /// the Encyclopedia, but the three things somebody hovering over the way
    /// back actually wants settled: it costs nothing, it is not final, and the
    /// colours stay changeable until the tank completes. Leading with "nothing
    /// is charged" is also what stops the entry reading as a fourth variety on
    /// offer, which was the other half of the original worry.
    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(1...CreatureVariant.factCount, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "sparkle")
                        .font(.footnote)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    factText(index)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One bullet: the selected morph's fact, or the way back's own.
    ///
    /// Both keys are assembled as a `String` and handed to
    /// `LocalizedStringKey(_ value:)`. Writing the interpolation inside the
    /// literal instead picks the `StringInterpolation` initializer, which turns
    /// the index into a `%@` placeholder and looks up a key nothing has - and a
    /// key nothing has is drawn on screen as itself rather than failing.
    private func factText(_ index: Int) -> Text {
        guard let variant = store.variant else {
            let key = "MorphOffer.Canonical.Fact\(index)"
            return Text(LocalizedStringKey(key), bundle: .module)
        }
        return Text(LocalizedStringKey(variant.factKey(index)), bundle: .sharedUI)
    }

    /// The CTA is in the same two registers the dismiss button is, and for the
    /// same reason: at the naming step the creature has not been raised yet, so
    /// "raise this one" is literally what the tap does. On a running tank it is
    /// three days old and the tap recolours it.
    private var ctaLabel: Text {
        switch store.entryPoint {
        case .creatureNaming:      Text("MorphOffer.CTA.Apply", bundle: .module)
        case .tank, .encyclopedia: Text("MorphOffer.CTA.Use", bundle: .module)
        }
    }

    /// One button in every state.
    ///
    /// It used to switch over four: free, waiting on a price, priced, and a
    /// price that would not load - the last two of which only existed because a
    /// morph could be charged for. With nothing to fetch there is nothing to
    /// wait for and nothing to fail, so the button is always the same button.
    private var cta: some View {
        Button {
            store.send(.applyTapped)
        } label: {
            ctaLabel
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .glassProminentButtonStyle()
        .accessibilityIdentifier(AccessibilityID.MorphOffer.apply)
    }

    /// Decline. A row of its own rather than the second item in the CTA stack:
    /// confirming and declining are different kinds of action, and at a shared
    /// 12pt gap they read as peers.
    private var keepCanonical: some View {
        Button {
            store.send(.keepCanonicalTapped)
        } label: {
            // Two registers, because the sentence is about different things.
            // At the naming step there is no creature yet, so declining keeps
            // the *standard look*. On a running tank there is one, possibly
            // already wearing a morph, and telling its owner to "keep the
            // standard look" reads as an offer to undo something.
            Group {
                switch store.entryPoint {
                case .creatureNaming:
                    Text("MorphOffer.CTA.KeepCanonical", bundle: .module)
                case .tank, .encyclopedia:
                    Text("MorphOffer.CTA.NotNow", bundle: .module)
                }
            }
                .frame(maxWidth: .infinity)
                // Bare text is a ~20pt target, under the 44pt minimum. The
                // padding plus an explicit shape is what makes the whole row
                // tappable rather than just the glyphs.
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier(AccessibilityID.MorphOffer.keepCanonical)
    }
}
