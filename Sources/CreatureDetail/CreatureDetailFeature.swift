import AppDependencies
import ComposableArchitecture
import Encyclopedia
import Models
import SharedUI
import Sharing
import SwiftUI

/// The per-tank creature-detail sheet — opened on long-press of the central
/// creature in the tank scene.
///
/// Renders the active tank's creature at its current growth stage, lets the
/// user rename it in place (renames write through to `currentTank` and are
/// allowed any time before tank archival; gallery records are name-frozen),
/// shows the per-tank effort grid (days, steps, water logs), and the full
/// species reference reused from the Encyclopedia.
///
/// **Rename commits through `@Shared(.currentTank)`**, not via a delegate
/// chain up through `CreatureSimulationFeature` and `TankFeature`. The sheet
/// already needs `Sharing` + `AppDependencies` for the lifetime-steps stat,
/// so taking the shared `currentTank` writer here cuts ~30 lines of plumbing
/// off two other features. Trade-off: rename is *not* committed if the user
/// dismisses with a swipe-down — only `closeTapped` (the X button) writes
/// through; there is no `onSubmit` on the field and never was. That matches "tap X to keep,
/// swipe away to discard" intuition and avoids per-keystroke writes to the
/// file-backed tank slice.
@Reducer
public struct CreatureDetailFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {

        /// Snapshot of the tank at sheet-presentation time. Drives every
        /// piece of the layout that isn't editable (species, stats, hero
        /// gradient). Stale-by-design once the sheet is open — write-back
        /// goes through `sharedTank` so other features still see updates.
        public let tank: Tank

        /// Current growth-stage index passed in by the simulation feature
        /// at presentation time. Drives the hero sprite so the sheet shows
        /// the same stage the scene is showing — derived from
        /// `CreatureSimulationFeature.State.stageIndex`, which is the
        /// canonical projection of `waterSegment → stage`. Computing it
        /// here from the raw water-log count alone would be wrong because
        /// the stage cadence depends on `tankOrdinal`'s water budget, not
        /// raw log count.
        public let stageIndex: Int

        /// In-progress edit of `tank.companionName`. The TextField binds to
        /// this via `BindingReducer`; commit happens at `closeTapped`.
        var draftName: String

        /// Live writer for the active tank. Written by `closeTapped` when
        /// the trimmed draft differs from the snapshot's name and is
        /// non-empty (an empty/whitespace-only draft means "I changed my
        /// mind"; we don't blank out the user's chosen name).
        @Shared public var sharedTank: Tank?

        /// Lifetime HealthKit step count, read for the per-tank steps stat
        /// (`currentLifetimeSteps - tank.tankStartStepsSnapshot`).
        @Shared public var lifetimeSteps: Int

        /// Lifetime hydration log — the single source of truth for water logs.
        /// The per-tank water stat derives from the entries logged at or after
        /// this tank's `startedAt`, mirroring how `lifetimeSteps` drives the
        /// steps stat.
        @Shared public var hydrationLog: [HydrationEntry]

        public init(
            tank: Tank,
            stageIndex: Int = 0,
            sharedTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            hydrationLog: Shared<[HydrationEntry]> = Shared(wrappedValue: [], .hydrationLog)
        ) {
            self.tank = tank
            self.stageIndex = stageIndex
            self.draftName = tank.companionName
            self._sharedTank = sharedTank
            self._lifetimeSteps = lifetimeSteps
            self._hydrationLog = hydrationLog
        }

        /// Per-tank step delta, clamped to ≥ 0 — defensive against a stale
        /// snapshot whose snapshot exceeds the live counter (e.g., a HealthKit
        /// reset).
        public var stepsSoFar: Int { max(0, lifetimeSteps - tank.tankStartStepsSnapshot) }

        /// Per-tank water-log count — entries in the lifetime hydration log
        /// logged at or after this tank's `startedAt`.
        ///
        /// Uncapped on purpose, and deliberately not the credited count the
        /// water bar renders. This is a stats readout beside "Days" and
        /// "Steps" - a report of what the user did on this tank, the same
        /// number the archived gallery record freezes - where the bar is a
        /// progression surface. Don't "fix" the divergence by reaching for the
        /// daily cap here; that would under-report the habit and would drag a
        /// dependency on the progression rules into a leaf that has no other
        /// use for them.
        public var waterLogsSoFar: Int {
            hydrationLog.filter { $0.loggedAt >= tank.startedAt }.count
        }

        /// Calendar-days elapsed since the tank started, given `now`. Counts
        /// calendar transitions rather than 24-hour buckets, so a tank
        /// started yesterday at 11pm reads as "Day 2" today at 7am rather
        /// than "Day 1" — matches the day-counter convention used elsewhere
        /// on the home tab. Clamped to ≥ 1 because a brand-new tank is
        /// "Day 1," not "Day 0."
        ///
        /// `now` is injected so tests can pin the result deterministically;
        /// the live view passes `Date()`.
        public func daysOnTank(now: Date) -> Int {
            let cal = Calendar.current
            let startDay = cal.startOfDay(for: tank.startedAt)
            let today = cal.startOfDay(for: now)
            let elapsed = (cal.dateComponents([.day], from: startDay, to: today).day ?? 0) + 1
            return max(1, elapsed)
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case closeTapped

        /// Internal - shortens `draftName` to the cap. Dispatched by the binding
        /// case as an *effect* rather than clamping inline, and that indirection
        /// is the whole fix: see the note there.
        case enforceNameLimit

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        case dismissed
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {

            // Over-long input is let INTO state and shortened one turn later,
            // rather than clamped inline here - the long way round, and the only
            // thing that works.
            //
            // Clamping inline runs re-entrantly inside the `TextField`'s own
            // setter: `BindingReducer()` is applying the write the field just
            // made, so shortening the value there mutates it underneath a field
            // that has not finished committing its text and will overwrite it
            // when the call returns. The state ends up correct and the field does
            // not. The net change is also 32 -> 33 -> 32 inside one transaction,
            // so observation sees nothing move and no re-render corrects it.
            //
            // Hopping through `.run` puts the shortening in a later transaction,
            // after the setter's stack has unwound, so the field is between edits
            // and takes the value.
            case .binding(\.draftName):
                guard state.draftName != Tank.sanitizedCompanionName(state.draftName) else {
                    return .none
                }
                return .run { send in await send(.enforceNameLimit) }

            // Length is counted in Characters (grapheme clusters), so an emoji
            // costs the user one - the same one they see on screen. Newlines go
            // too: the field wraps, so its return key inserts one.
            case .enforceNameLimit:
                state.draftName = Tank.sanitizedCompanionName(state.draftName)
                return .none

            case .binding:
                return .none

            case .closeTapped:
                // Commit the rename if (a) the draft has non-whitespace
                // content and (b) it actually differs from the snapshot's
                // name. Both checks matter: an empty draft is a discard,
                // and an unchanged draft is a no-op write we'd rather not
                // do (each write to a file-backed shared key hits disk in
                // Release builds).
                // Clamped again here rather than trusted from the binding path:
                // the shortening above lands a turn later, so a paste followed
                // straight away by the X can commit before it runs. Prefix first,
                // then trim, so what is written is what the field was showing.
                let trimmed = Tank.sanitizedCompanionName(state.draftName)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed != state.tank.companionName {
                    // `id`-equality guards against a race where the user
                    // started a new tank from a different surface while
                    // this sheet was still mounted — don't rename the
                    // wrong creature.
                    state.$sharedTank.withLock { live in
                        if live?.id == state.tank.id {
                            live?.companionName = trimmed
                        }
                    }
                }
                return .send(.delegate(.dismissed))

            case .delegate:
                return .none
            }
        }
    }
}

// MARK: - View

public struct CreatureDetailView: View {

    @Bindable var store: StoreOf<CreatureDetailFeature>

    public init(store: StoreOf<CreatureDetailFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                CreatureDetailContent(
                    tank: store.tank,
                    stageIndex: store.stageIndex,
                    draftName: $store.draftName,
                    stepsSoFar: store.stepsSoFar,
                    waterLogsSoFar: store.waterLogsSoFar,
                    // `store.daysOnTank(now:)` would route through the
                    // `@ObservableState` macro's dynamic-member-lookup,
                    // which only resolves *properties* — methods with
                    // arguments need a direct hop through `store.state`.
                    daysOnTank: store.state.daysOnTank(now: Date())
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .containerRelativeFrame(.horizontal)
            }
            .background(.background)
            // Takes over from the return key, which the wrapping name field no
            // longer submits with - and is the better affordance anyway on a
            // sheet this tall.
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier(AccessibilityID.CreatureDetail.root)
            .navigationTitle(Text("CreatureDetail.Title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        store.send(.closeTapped)
                    }
                    .accessibilityIdentifier(AccessibilityID.CreatureDetail.close)
                }
            }
        }
        // iPad: full-page card instead of the small default sheet (iPhone unaffected).
        .presentationSizing(.page)
    }
}

/// Inner content block extracted from `CreatureDetailView` so snapshot
/// tests can render it directly via `.image(layout: .sizeThatFits)`
/// without fighting `ScrollView`'s lack of intrinsic height — same
/// pattern Gallery's `GalleryEntryContent` uses.
struct CreatureDetailContent: View {

    /// Only so the name field's "Done" key can resign it. The sheet does not
    /// auto-focus - the user taps into the field themselves.
    @FocusState private var isNameFocused: Bool

    let tank: Tank
    let stageIndex: Int
    @Binding var draftName: String
    let stepsSoFar: Int
    let waterLogsSoFar: Int
    /// Precomputed calendar-day count from `State.daysOnTank(now:)`. Passed
    /// in (rather than recomputed via `Date()` inside the View) so snapshot
    /// tests can pin it deterministically.
    let daysOnTank: Int

    var body: some View {
        VStack(spacing: 24) {
            hero
            VStack(spacing: 6) {
                nameField
                characterCount
            }
            speciesCaption
            statsGrid
            SpeciesInfoSections(species: tank.companionSpecies, variantID: tank.variantID)
        }
        .frame(maxWidth: .infinity)
    }

    /// The hero card — theme gradient + the creature's current-stage sprite,
    /// and nothing else. The species names sit in `speciesCaption` below, and
    /// the given name is the editable field between them.
    ///
    /// Mirrors the Gallery entry detail's visual treatment, with one deliberate
    /// difference: that hero carries the creature's given name over the art,
    /// because there it is frozen and uneditable. Here it has to be a field.
    ///
    /// The sprite is the **active** stage (whatever the water bar has the
    /// creature at right now), not the mature stage — this is the live tank, not
    /// an archived memory.
    private var hero: some View {
        ZStack {
            ThemeBackdrop(tank.companionSpecies.theme)
            creatureArt
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: CreatureHeroArt.Metrics.heroCard.bandHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// What the creature *is*, beneath the card rather than on it.
    ///
    /// These two lines lived in the hero overlay, which left the artwork
    /// carrying taxonomy in white text over whatever the sprite happened to be
    /// doing. The card is the portrait; the species belongs to the reference
    /// material below it, where it reads in normal semantic colours.
    ///
    /// Centred rather than leading-aligned, unlike the gallery entry's: it sits
    /// directly under the name field, which is centred, and a leading caption
    /// beneath a centred title reads as a mistake.
    /// A morph takes the top line and demotes the species to the second, so a
    /// creature wearing one is named as what it is. "Goldfish" over
    /// "Carassius auratus" is not wrong for a Shubunkin - it is just not the
    /// answer to "what am I raising", which is the question this caption exists
    /// to answer.
    ///
    /// The demoted line is a concatenation rather than a third row: the middle
    /// dot is the separator the day counter already uses, and it keeps the
    /// caption at the two lines it has always been.
    private var speciesCaption: some View {
        VStack(spacing: 2) {
            if let variantID = tank.variantID {
                CreatureVariant.displayNameText(id: variantID)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                // One `Text` built by interpolation rather than `+`, which
                // iOS 26 deprecates - and the separator is the catalog's, so
                // ja and both zh get their fullwidth interpunct instead of the
                // spaced middle dot that was hardcoded here.
                tank.companionSpecies
                    .nameWithScientificNameText(font: .subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                tank.companionSpecies.displayNameText
                    .font(.title3.weight(.semibold))
                    // Catalog-bounded (25 characters at the German longest), so
                    // both lines wrap freely. The fixedSize is the documented
                    // guard against a Text collapsing to one line and
                    // tail-truncating when its height proposal is ambiguous,
                    // which is how the offscreen snapshot path proposes.
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: tank.companionSpecies.scientificName)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // The lines read as one identity phrase ("Shubunkin, Goldfish ·
        // Carassius auratus").
        .accessibilityElement(children: .combine)
    }

    /// Sprite for the creature's current growth stage.
    ///
    /// `CreatureHeroArt` carries the width cap that keeps a long thin early
    /// stage centred at its own resolution instead of stretched across the card,
    /// and the SF Symbol fallback for a stage whose imageset hasn't shipped or a
    /// species whose stages are malformed-empty.
    private var creatureArt: some View {
        CreatureHeroArt(
            species: tank.companionSpecies,
            stage: currentStage,
            variantID: tank.variantID,
            metrics: .heroCard
        )
    }

    /// The growth stage the creature is currently at. Reads the parent-pushed
    /// `stageIndex` (the canonical projection of `waterSegment → stage` from
    /// `CreatureSimulationFeature`) and looks up the matching `GrowthStage`,
    /// clamping defensively against an out-of-range value from stale state.
    private var currentStage: GrowthStage? {
        guard !tank.companionSpecies.growthStages.isEmpty else { return nil }
        return tank.companionSpecies.growthStage(forWaterSegment: stageIndex)
    }

    /// Inline rename affordance — the active-tank rename window. A plain
    /// `TextField` styled with a round-rect material background so it reads
    /// as a tappable input, not just text. The placeholder when the field is
    /// empty is the species id lowercase (e.g. `goldfish`), matching the
    /// default-name convention everywhere else; the accessibility label is
    /// the localized "Name your creature" string.
    ///
    /// Uses the label-builder `TextField` overload (rather than the
    /// `titleKey:` overload) so the localization key resolves against this
    /// feature's `Bundle.module`. The `titleKey:` overload doesn't accept
    /// a bundle, so it can only find strings in the consuming target's
    /// bundle — fine for one-target apps, wrong for SPM-target features.
    private var nameField: some View {
        TextField(
            text: $draftName,
            prompt: tank.companionSpecies.displayNameText,
            // Vertical, so the field WRAPS instead of scrolling. A single-line
            // field shows a long name as "Goldfishyyyyyy…" and hides the rest
            // behind a cursor the user has to drag - on the one screen whose
            // whole subject is the name they chose. At `.title` bold a
            // 32-character name is ~490 pt against ~318 of field, so it needs
            // two lines; three is headroom for the largest type sizes.
            axis: .vertical
        ) {
            Text("CreatureDetail.NamePlaceholder", bundle: .module)
        }
        .lineLimit(1...3)
        .font(.title.bold())
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled(true)
        // The key reads "Done" rather than the bare return arrow a wrapping field
        // gets by default. It does not submit - see `dismissesOnReturn` for what
        // actually happens when it is pressed. (The sheet's scroll view also
        // dismisses the keyboard on a drag, which is the other way out.)
        .submitLabel(.done)
        .focused($isNameFocused)
        .dismissesOnReturn(text: draftName, focus: $isNameFocused)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier(AccessibilityID.CreatureDetail.nameField)
    }

    /// Says why the keyboard stops responding at 32 characters. The reducer
    /// clamps the binding, so typing past the cap is already a no-op - which is
    /// correct and, without this, indistinguishable from a stuck field.
    ///
    /// Reads `draftName` rather than the tank's committed name: the rename only
    /// writes through on close, so the counter has to follow what is in the
    /// field, not what is saved.
    private var characterCount: some View {
        CharacterCountLabel(
            count: draftName.count,
            limit: Tank.companionNameMaxLength
        )
        // Plain `.secondary` here, unlike the naming step's: this sheet has an
        // ordinary `.background` behind it rather than the water scene.
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var statsGrid: some View {
        HStack(spacing: 12) {
            StatCell(
                value: String(daysOnTank),
                labelKey: "CreatureDetail.Stats.Days"
            )
            StatCell(
                value: String(stepsSoFar),
                labelKey: "CreatureDetail.Stats.Steps"
            )
            StatCell(
                value: String(waterLogsSoFar),
                labelKey: "CreatureDetail.Stats.WaterLogs"
            )
        }
    }
}

private struct StatCell: View {
    let value: String
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.bold())
                .monospacedDigit()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // One element ("5, Days") instead of value + label as two VoiceOver stops.
        .accessibilityElement(children: .combine)
    }
}
