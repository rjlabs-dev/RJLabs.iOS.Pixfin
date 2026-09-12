import Foundation

/// A single in-progress aquarium run.
///
/// Snapshot fields captured at tank-creation time and immutable for the
/// tank's life:
///  - `tankStartStepsSnapshot` is always 0 going forward. Steps are counted
///    per-tank now: HealthSync anchors the step observer at this tank's
///    `startedAt`, so `currentLifetimeSteps` already means "steps since this
///    tank began." New tanks set the snapshot to 0, and a launch migration
///    (`AppLaunch.normalizeCurrentTankStepsSnapshot`) zeros any older tank that
///    captured a non-zero baseline (a since-`startOfDay` or device-lifetime
///    value from an earlier build). Most read sites still subtract it as
///    `currentLifetimeSteps - snapshot` (a harmless no-op at 0); the gallery and
///    Tank stats read `currentLifetimeSteps` directly. Either way it's correct.
///    Retained for schema stability.
///  - `tankOrdinal` is the user's lifetime tank number (1st-ever / 2nd-ever /
///    3rd-and-onward), captured from `lifetimeTanksStarted` at creation time.
///    Drives the ordinal-based progression budgets — 40k/50k/60k steps and
///    15/23/30 water logs, per `ProgressionBudgets`, which is the source of
///    truth if these ever diverge again.
///  - `companionSpecies` is the species the user picked at tank creation;
///    locked for the tank's lifetime.
///  - `journeyID` is the id of the `Journey` the user is "swimming through"
///    on this tank. Captured at creation (default per theme today; a
///    "Pick a scene" picker step lands later) and immutable for the tank's
///    life — switching journeys mid-tank would break the segment-by-segment
///    keyframe progression. The id is a string (rather than an embedded
///    `Journey` value) so the bundled catalog can stay the source of truth
///    and a journey's visual data can ship richer in later releases without
///    a Tank migration. Renderers fall back to
///    `JourneyRepository.defaultJourney(for: theme)` if the id is unknown.
///  - `waterSegmentsPerBar` is the species's growth-stage count, snapshotted
///    at tank creation. Drives the **water bar's** segment count: a 5-stage
///    goldfish renders 5 segments, a 6-stage future jellyfish renders 6.
///    Segment N of the water bar corresponds 1:1 to growth stage N — the
///    bar IS the creature's growth bar. Snapshotted (rather than re-read
///    from `companionSpecies.stageCount` at render time) so a future
///    species-catalog update that rebalances stage counts doesn't change
///    the visual contract of an in-flight tank or an archived gallery
///    record.
///  - `stepsSegmentsPerBar` is the journey's segment count, snapshotted at
///    tank creation. Drives the **steps bar's** segment count: a default
///    5-segment journey renders 5 segments, a future complex 10-segment
///    Titanic descent renders 10. Snapshotted (rather than re-read from
///    the bundled journey catalog) so an in-flight tank's bar density is
///    locked even if the catalog ships a v1.x revision changing the count.
///  - `dailyWaterLogCap` is how many water logs per calendar day count toward
///    this tank's progression, snapshotted at creation. `nil` means uncapped.
///    Snapshotted for the same reason the two segment counts are, but the
///    consequence is sharper here: the credited count is *derived* from the
///    lifetime hydration log, so a cap read live would recompute over water
///    already logged and could drop an in-flight tank from 22 credited logs to
///    4 - un-maturing a creature that had already grown. Tanks created before
///    the cap shipped decode `nil` and stay uncapped for their whole life;
///    progress never goes backwards.
///
/// Per-tank water is **not** stored on `Tank`. The water bar, creature stage,
/// and `GalleryRecord.totalWaterLogs` derive from the lifetime hydration log
/// (`@Shared(.hydrationLog)`, owned by `HydrationRepository`) filtered to
/// entries logged at or after this tank's `startedAt` — the lifetime log is the
/// single source of truth for water logs, so there's no per-tank duplicate to
/// keep in sync. (Steps derive the same way, from `currentLifetimeSteps` since
/// the tank's `startedAt`.)
///
/// Mutable fields:
///  - `completedAt` — set when both bars reach their terminal segment and
///    the creature matures. Stays `nil` for the tank's active life. Once
///    non-nil the tank is archived to the gallery and surplus water logs
///    are dropped.
///  - `companionName` — the user's chosen name for the central creature.
///    Set at tank creation, editable via the active-tank rename window
///    (name button or long-press → name edit) but frozen at archive time.
///    Bounded at `companionNameMaxLength` by both entry points; see that
///    constant for why the bound is where it is.
///  - `decorPlacements` — cosmetic items placed in the tank. Always empty in
///    v1 (decor is deferred to a future release); the field is retained so the
///    persisted / CloudKit schema stays stable for when decor returns.
public struct Tank: Identifiable, Hashable, Codable, Sendable {

    /// Maximum length of `companionName`, in Characters, enforced at both entry
    /// points (the new-tank naming step and the detail sheet's rename field).
    ///
    /// Grapheme clusters rather than UTF-8 bytes or UTF-16 units, because this
    /// is a user-facing budget: an emoji, a flag or an accented letter costs the
    /// user one character on screen, so it must cost one here.
    ///
    /// **32 is bounded from below, not chosen freely.** The naming field is
    /// prefilled with the species' localized display name, and the longest of
    /// those across the nine shipped locales is 25 Characters (German
    /// "Pfauen-Fangschreckenkrebs", with Portuguese "Tubarão-de-pontas-negras"
    /// and Spanish "Tiburón de puntas negras" at 24). A limit at or under that
    /// would hand the user a prefill that had already been cut. 32 clears it
    /// with room while staying short enough that the clamped canvases - the
    /// tank's top row, the watch complication, the widget - show a real name
    /// rather than an ellipsis.
    ///
    /// Enforced in the two reducers rather than on the `TextField`s, so a paste
    /// is bounded as well as typing, and so the rule is unit-testable. It is
    /// deliberately NOT enforced here in `init` or `decode`: a tank persisted
    /// before the limit shipped keeps whatever name it has, because silently
    /// shortening a name the user chose is exactly the kind of quiet revision
    /// the gallery's name-freezing rule exists to prevent.
    public static let companionNameMaxLength = 32

    /// `raw` reduced to something a creature name is allowed to be: newlines removed,
    /// then clamped to `companionNameMaxLength` Characters.
    ///
    /// **Newlines are stripped because the name fields wrap.** Both are vertical-axis
    /// `TextField`s so a long name is shown whole rather than scrolling out of view -
    /// and a vertical field's return key inserts a newline instead of submitting. The
    /// name then travels far beyond the sheet it was typed in: the tank's top row, the
    /// widget, the watch complication and both share cards all render it on a single
    /// line, where an embedded newline truncates everything after it. Removing rather
    /// than replacing with a space, so "ab\ncd" reads as the "abcd" the user meant to
    /// type and Return stays a visible no-op.
    ///
    /// Callers compare against this rather than testing a separate predicate, so the
    /// check and the fix cannot disagree about what "already valid" means.
    public static func sanitizedCompanionName(_ raw: String) -> String {
        let withoutNewlines = raw.split(whereSeparator: \.isNewline).joined()
        return String(withoutNewlines.prefix(companionNameMaxLength))
    }

    public let id: UUID
    public let startedAt: Date
    public var tankStartStepsSnapshot: Int
    public let tankOrdinal: Int
    public let companionSpecies: Species
    public let journeyID: String
    public let waterSegmentsPerBar: Int
    public let stepsSegmentsPerBar: Int
    public let dailyWaterLogCap: Int?
    public var companionName: String
    public var decorPlacements: [DecorPlacement]
    public var completedAt: Date?
    /// The furthest growth stage this tank's creature has ever reached, as a floor under the
    /// stage it is drawn at. Never decreases for the life of the tank.
    ///
    /// The water bar is DERIVED from the lifetime hydration log, so deleting a log lowers it -
    /// and without this the creature went backwards with it, from sub-adult to juvenile on a
    /// 2026-09-05 device log. Deletion is the correction affordance for a mis-tap, and taking
    /// a creature's growth back because someone fixed a typo is the self-inflicted progress
    /// wipe this app rules out everywhere else: no reset controls, no mid-tank abandonment, a
    /// collected species that never un-collects itself.
    ///
    /// It floors the STAGE and not the credited count, and that split is the decision rather
    /// than an implementation detail. Flooring the count would leave an ordinary one-log
    /// correction moving nothing on screen, which reads as a delete button that does not work
    /// - by far the commoner event. So the bar and the printed count still answer to the edit
    /// and only the creature holds. The cost is that the bar can sit a segment behind the
    /// stage caption in that window, which contradicts the usual reading that a segment
    /// crossing IS a stage transition; that reading holds going up and no longer going down.
    public var highestStageIndexReached: Int

    /// The colour morph this tank's creature is being raised as, or `nil` for
    /// the canonical species art.
    ///
    /// **Mutable for the tank's whole life, until it completes.** It was `let`
    /// while the offer existed only at tank creation, which conflated two
    /// different rules: a tank cannot be *abandoned* mid-flight, but it has
    /// always been *editable* - `companionName` is written to a live tank from
    /// the creature-detail sheet. A morph is pigment, so applying one to a
    /// swimming creature costs nothing but a sprite swap, and offering it only
    /// at creation put the one sale surface behind a screen a user reaches
    /// about once a fortnight. Frozen at archival, like the name.
    ///
    /// Snapshotted rather than looked up, for the reason `waterSegmentsPerBar`
    /// and `dailyWaterLogCap` are: the bundled variant catalog can ship
    /// revisions, and an in-flight tank must keep rendering the creature its
    /// owner paid for whatever the catalog says later.
    public var variantID: String?

    /// Every morph bought for this tank: variant id to the StoreKit
    /// transaction that paid for it.
    ///
    /// **$0.99 buys one morph, not the tank's set.** A second variety is a
    /// second purchase - but going back to one already bought is free, because
    /// charging twice for the same thing is not something a switch may cost.
    /// That is the whole reason this is a map rather than a single id: with one
    /// id the tank forgets everything but its latest purchase, and the third
    /// tap would bill for a morph the user already owns.
    ///
    /// It also carries the double-grant guard. A morph transaction is
    /// deliberately left unfinished until the tank that spends it exists, so a
    /// delete + reinstall replays it - and in RELEASE CloudKit has meanwhile
    /// restored this tank with its morphs already on it. Without the ids on the
    /// artifact that replay reads as an unspent credit and grants a free morph.
    /// With them the reconcile finishes the transaction and credits nothing,
    /// for every purchase the tank has taken rather than only the last.
    public var purchasedMorphs: [String: UInt64]

    /// Whether the tank behind this record ever carried a colour morph: one on
    /// it at archival, or one it bought and had since taken back off.
    ///
    /// **"Ever" rather than "now", because a morph can be reverted**, and its
    /// one reader asks about the money rather than the sprite: the paywall's
    /// buyer cohort is the whole measurement the $0.99 morph exists for, and
    /// reading `variantID` alone would drop a payer out of it the moment they
    /// changed their mind about the colour.
    ///
    /// The active tank is not in the gallery yet, so nothing here touches the
    /// free-tier cap - that reads the archived record's own copy of this. This
    /// one exists so the cohort still recognises a buyer whose only purchase is
    /// on the tank they are currently raising.
    public var everCarriedMorph: Bool { variantID != nil || !purchasedMorphs.isEmpty }

    /// Whether $0.99 was ever actually spent on a morph here.
    ///
    /// **The narrower sibling of `everCarriedMorph`, and the difference is a
    /// subscriber.** Premium makes every morph free, so applying one sets
    /// `variantID` and records no purchase at all - which means the wider
    /// predicate calls a subscriber who never paid a morph buyer. That is right
    /// for the free-tier cap, which is asking "did somebody commission this
    /// creature" and should prefer a subscriber's morph too, and wrong for the
    /// analytics cohort, which exists to ask whether **buyers** subscribe more
    /// than matched non-buyers. One predicate cannot answer both.
    ///
    /// `purchasedMorphs` alone is enough for the buyer question, including the
    /// case the wider one was widened for: taking a morph back off deliberately
    /// leaves this map standing, so a payer who changed their mind about the
    /// colour is still here.
    public var everPurchasedMorph: Bool { !purchasedMorphs.isEmpty }

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        tankStartStepsSnapshot: Int,
        tankOrdinal: Int,
        companionSpecies: Species,
        journeyID: String = "",
        waterSegmentsPerBar: Int = 5,
        stepsSegmentsPerBar: Int = 5,
        dailyWaterLogCap: Int? = nil,
        companionName: String = "",
        decorPlacements: [DecorPlacement] = [],
        completedAt: Date? = nil,
        highestStageIndexReached: Int = 0,
        variantID: String? = nil,
        purchasedMorphs: [String: UInt64] = [:]
    ) {
        self.id = id
        self.startedAt = startedAt
        self.tankStartStepsSnapshot = tankStartStepsSnapshot
        self.tankOrdinal = tankOrdinal
        self.companionSpecies = companionSpecies
        self.journeyID = journeyID
        self.waterSegmentsPerBar = max(1, waterSegmentsPerBar)
        self.stepsSegmentsPerBar = max(1, stepsSegmentsPerBar)
        // A zero or negative cap would credit nothing and freeze the creature
        // forever, so it floors at 1 rather than being taken literally. `nil`
        // stays `nil` - that is "uncapped", not "a cap of zero".
        self.dailyWaterLogCap = dailyWaterLogCap.map { max(1, $0) }
        self.companionName = companionName
        self.decorPlacements = decorPlacements
        self.completedAt = completedAt
        self.highestStageIndexReached = max(0, highestStageIndexReached)
        self.variantID = variantID
        self.purchasedMorphs = purchasedMorphs
    }

    /// The stage index the creature is DRAWN at for a given water segment: the derived stage,
    /// floored by `highestStageIndexReached` and clamped to the species's own ladder.
    ///
    /// Every surface that turns a water segment into a creature goes through here - the tank
    /// scene, the day-counter caption, the widget, the wrist, and the stage carried on
    /// analytics - so none of them can disagree about which stage is showing. Passing a raw
    /// segment to `Species.growthStage(forWaterSegment:)` instead is what regressed.
    public func displayedStageIndex(forWaterSegment segment: Int) -> Int {
        let lastIndex = max(0, companionSpecies.growthStages.count - 1)
        let derived = max(0, min(lastIndex, segment))
        return max(derived, min(lastIndex, highestStageIndexReached))
    }

    /// The stage this tank has reached, raised to `index` when that is further along. Returns
    /// whether it moved, so callers can persist only on a real change.
    @discardableResult
    public mutating func raiseStageFloor(to index: Int) -> Bool {
        guard index > highestStageIndexReached else { return false }
        highestStageIndexReached = index
        return true
    }

    /// Whether the tank has reached its terminal segment on both bars and
    /// been archived. Derived from `completedAt` — call sites read this
    /// instead of tracking a separate phase enum, so persistence
    /// (`@Shared(.fileStorage) Tank?`) stays single-blob without a parallel
    /// state field.
    public var isCompleted: Bool { completedAt != nil }

    // MARK: Codable

    /// Custom decoder so a persisted tank from a build that pre-dates any
    /// of the additive fields (`journeyID`, `waterSegmentsPerBar`,
    /// `stepsSegmentsPerBar`, `dailyWaterLogCap`) still decodes - each defaults
    /// sensibly. Keep this decoder additive - any future field added below
    /// should use `decodeIfPresent` with a sensible default for the same
    /// reason. Pre-`journeyID` tanks fall back to the theme's default journey
    /// at render time; pre-segments tanks fall back to the v1 default count
    /// of 5, matching the global constant they were created under; pre-cap
    /// tanks stay uncapped, which is what keeps their creature where it is.
    private enum CodingKeys: String, CodingKey {
        case id
        case startedAt
        case tankStartStepsSnapshot
        case tankOrdinal
        case companionSpecies
        case journeyID
        case waterSegmentsPerBar
        case stepsSegmentsPerBar
        case dailyWaterLogCap
        case companionName
        case decorPlacements
        case completedAt
        case highestStageIndexReached
        case variantID
        case purchasedMorphs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.startedAt = try c.decode(Date.self, forKey: .startedAt)
        self.tankStartStepsSnapshot = try c.decode(Int.self, forKey: .tankStartStepsSnapshot)
        self.tankOrdinal = try c.decode(Int.self, forKey: .tankOrdinal)
        self.companionSpecies = try c.decode(Species.self, forKey: .companionSpecies)
        self.journeyID = try c.decodeIfPresent(String.self, forKey: .journeyID) ?? ""
        self.waterSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .waterSegmentsPerBar) ?? 5)
        self.stepsSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .stepsSegmentsPerBar) ?? 5)
        // Absent means uncapped, and that default is load-bearing rather than
        // merely tolerant: it is what leaves a tank started before the cap
        // shipped counting every log it has already credited.
        self.dailyWaterLogCap = (try c.decodeIfPresent(Int.self, forKey: .dailyWaterLogCap)).map { max(1, $0) }
        self.companionName = try c.decode(String.self, forKey: .companionName)
        self.decorPlacements = try c.decode([DecorPlacement].self, forKey: .decorPlacements)
        self.completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        // Absent means no floor recorded, which is the correct reading for a tank started
        // before this shipped: it adopts its current stage as the floor the first time
        // progression evaluates, so an in-flight creature is protected from the next launch on
        // rather than needing a migration.
        self.highestStageIndexReached = max(0, try c.decodeIfPresent(Int.self, forKey: .highestStageIndexReached) ?? 0)
        // Absent means the canonical creature, which is every tank started before
        // morphs shipped and every tank whose owner did not buy one.
        self.variantID = try c.decodeIfPresent(String.self, forKey: .variantID)
        self.purchasedMorphs =
            try c.decodeIfPresent([String: UInt64].self, forKey: .purchasedMorphs) ?? [:]
    }
}

extension Tank {

    /// Whether a new tank may begin right now.
    ///
    /// Pixfin forbids mid-tank abandonment: the run you are on is the run you
    /// finish. So a new tank can only start from a clean slate (none yet) or
    /// once the current one has matured and been archived.
    ///
    /// Lives on the model rather than inside either feature because two targets
    /// gate on it - the Tank flow refuses to seed itself over a live tank, and
    /// the species detail's "raise this one next" CTA goes quiet - and a second
    /// copy of the rule is a rule that eventually disagrees with itself.
    public static func allowsNewTank(currentTank: Tank?) -> Bool {
        currentTank?.isCompleted ?? true
    }
}
