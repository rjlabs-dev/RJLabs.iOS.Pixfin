import Foundation

/// A scripted environmental story the user "swims through" while filling a tank.
///
/// `Journey` is the third axis alongside `SpeciesTheme` (which biome family) and
/// `Species` (which creature). The theme constrains the species roster; the
/// journey is a separate, swappable visual + narrative track that drives the
/// per-segment scene shift as the steps bar fills. The same theme can host
/// many journeys: the bundled `freshwater-drift` is a quiet pond, but a future
/// `koi-pond` or `reed-marsh` journey would also be `.freshwater`.
///
/// **Why journey ≠ theme.** The original v1 design pegged each tank's visual
/// progression to a single property (theme), with hue rotation as the only
/// per-segment shift. That works for the current default journeys but doesn't
/// scale to richer ideas like "fish navigates the wreck of the Titanic" where
/// the user needs to see distinct scenery sweep past at each segment. By
/// separating journey from theme we can:
///   1. Keep the existing freshwater visual exactly (it's just
///      `freshwater-drift`, the default journey for that theme).
///   2. Ship additional journeys per theme as new subscriber content (e.g.
///      `reef-dive` for tropical reef, `titanic-descent` for deep sea).
///   3. Let a single keyframe carry distinct gradients, scenery, particle
///      layers, and lighting at each segment — not just a hue shift.
///
/// **Permanent registry rule.** Once a journey ships and a tank has been
/// created with its `id`, that journey's catalog entry must remain in the
/// bundle forever, even if we discontinue selling it. Existing tanks
/// (in-progress and archived) reference journeys by id; a missing journey
/// would break the scene rendering of every tank that referenced it. To
/// retire a journey without breaking history, make it un-selectable in the
/// picker but keep the entry in the bundle.
///
/// **Codable schema is additive-only.** All non-essential keyframe fields
/// are optional or default-empty so that a `Tank` archived in an older app
/// version can decode into a `Journey` (or `GalleryRecord`'s journey
/// reference) under a newer app version without migration. Never remove a
/// `Keyframe` field; only add. If a field becomes obsolete, leave it and
/// ignore it at render time.
public struct Journey: Identifiable, Hashable, Codable, Sendable {

    /// Whether this journey brings its own weather, so it cannot run under the
    /// weather sky: River Storm's rain, broken surface and lightning fill the same
    /// water, and its storm would contradict the forecast above it.
    ///
    /// It decides both directions of the rule. The new-tank flow offers such a
    /// journey only while weather is off, and weather cannot be turned on while a
    /// tank is running one (`Tank.blocksWeather`).
    public var excludesWeather: Bool { Self.excludesWeather(id: id) }

    /// `excludesWeather` by id, for a caller holding a saved tank rather than a
    /// resolved journey.
    public static func excludesWeather(id: String) -> Bool { id == "river-storm" }

    /// Stable kebab-case identifier (matches the `Species.id` convention).
    /// Captured into `Tank.journeyID` at tank
    /// creation and into `GalleryRecord.journeyID` at archive time. Never
    /// change a journey's id after it ships; introduce a new id and a
    /// migration mapping if visual identity needs to change drastically.
    public let id: String

    /// The biome family this journey is bound to. The new-tank flow's species
    /// step shows the species in the same theme; mixing themes inside a single
    /// journey would break species selection coherence.
    public let theme: SpeciesTheme

    /// The keyframes (one per steps-bar segment + one for the "complete"
    /// edge) that drive the per-segment scene. Stored as an array indexed
    /// by `segment` rather than a dictionary so the bundled catalog is
    /// easy to author and the JSON shape is compact. Length should be
    /// `segmentsPerBar + 1` (the final entry is the at-completion scene);
    /// `keyframe(at:)` clamps gracefully if a malformed bundle ships with
    /// a different count, so the renderer never crashes on bad data.
    public let keyframes: [Keyframe]

    /// Number of segments the journey's scenery advances in as the user
    /// walks. Default `5` matches the original v1 density; future complex
    /// journeys can declare more (a 10-segment "Titanic descent" with finer
    /// scenery beats) or fewer. Snapshotted into `Tank.stepsSegmentsPerBar`
    /// at tank creation, immutable for the tank's life.
    ///
    /// It no longer sets the steps bar's segment count - that is the
    /// creature's growth-stage transitions (`Tank.growthSegmentsPerBar`) - so
    /// it governs the *granularity* of the scene's progression, not the
    /// bar's and not the cumulative effort, which still comes from
    /// `tankOrdinal`.
    public let segmentsPerBar: Int

    /// Localization key (resolved against the SharedUI bundle's `Localizable.xcstrings`)
    /// for the user-visible journey name shown in the picker, on completion
    /// receipts, and on a gallery species roster's rows. Stored as a key (not a
    /// literal string) so journey copy stays localizable across the app's
    /// localizations.
    ///
    /// **SharedUI is load-bearing, not incidental.** A key on the model rather
    /// than a per-feature switch is a promise that any target can render a
    /// journey's name, and that only holds while the strings live in the one
    /// catalog every target links. They sat in `ThemePicker`'s for a while,
    /// which worked for the picker and drew the raw key everywhere else;
    /// `JourneyDisplayNameTests` now fails rather than letting that recur.
    public let displayNameKey: String

    /// Localization key for the one-line journey description shown in the
    /// picker preview. Same lookup rules as `displayNameKey`.
    public let descriptionKey: String

    public init(
        id: String,
        theme: SpeciesTheme,
        keyframes: [Keyframe],
        segmentsPerBar: Int = 5,
        displayNameKey: String,
        descriptionKey: String
    ) {
        self.id = id
        self.theme = theme
        self.keyframes = keyframes
        self.segmentsPerBar = max(1, segmentsPerBar)
        self.displayNameKey = displayNameKey
        self.descriptionKey = descriptionKey
    }

    // MARK: Codable

    /// Backwards-compatible decoder so a `Journey` payload from a build
    /// that pre-dates `segmentsPerBar` decodes (defaults to 5). Same
    /// rationale as `Tank.init(from:)` — schema must stay additive.
    ///
    /// A payload from before the hard paywall also carries `isPremium`, which
    /// gated the journey on the picker. Nothing is locked any more, so the key
    /// is no longer read, and an unknown key is ignored rather than refused.
    private enum CodingKeys: String, CodingKey {
        case id, theme, keyframes, segmentsPerBar, displayNameKey, descriptionKey
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.theme = try c.decode(SpeciesTheme.self, forKey: .theme)
        self.keyframes = try c.decode([Keyframe].self, forKey: .keyframes)
        self.segmentsPerBar = try c.decodeIfPresent(Int.self, forKey: .segmentsPerBar) ?? 5
        self.displayNameKey = try c.decode(String.self, forKey: .displayNameKey)
        self.descriptionKey = try c.decode(String.self, forKey: .descriptionKey)
    }

    /// Returns the keyframe for the given segment index, clamped to the
    /// available keyframe range. A malformed catalog with no keyframes
    /// returns `Keyframe.placeholder` rather than crashing — the
    /// placeholder scene must keep rendering even if a bundle ships
    /// with an authoring bug. Use this when callers think in
    /// segment-indexed units (e.g., the steps-bar has crossed N
    /// thresholds, render keyframe N).
    public func keyframe(at segment: Int) -> Keyframe {
        guard !keyframes.isEmpty else {
            return .placeholder
        }
        let clamped = max(0, min(keyframes.count - 1, segment))
        return keyframes[clamped]
    }

    /// Returns the keyframe at a normalized progress fraction (`0` = bar
    /// empty, `1` = bar full). Independent of the bar's segment count — a
    /// journey can ship N keyframes (more or fewer than the bar's segment
    /// count) and this lookup distributes them evenly across the user's
    /// progress range. Use this when the bar's segment count is per-tank
    /// (per `Tank.stepsSegmentsPerBar`) and the journey wants its keyframes
    /// spaced regardless: a 12-keyframe Titanic descent rendered against
    /// a 5-segment bar shows scenery shifts at every ~10% of progress
    /// while the user-facing scoreboard still reads "3/5".
    public func keyframe(atProgress fraction: Double) -> Keyframe {
        guard !keyframes.isEmpty else {
            return .placeholder
        }
        let clamped = max(0, min(1, fraction))
        // Multiplying by `keyframes.count - 1` (not `keyframes.count`) so
        // that fraction 0 lands on keyframes[0] and fraction 1 lands on
        // keyframes[last]. With `count` we'd overshoot at fraction 1.
        let lastIndex = keyframes.count - 1
        let raw = Int((clamped * Double(lastIndex)).rounded())
        let idx = max(0, min(lastIndex, raw))
        return keyframes[idx]
    }
}

// MARK: - Keyframe

/// A single segment's worth of journey state.
///
/// Six keyframes per journey (segments 0…5). Each keyframe carries the
/// gradient palette, particle layer, scenery hooks, parallax layers, and
/// lighting hint that the renderer applies when the steps bar reaches that
/// segment. Future complex journeys (Titanic, kelp forest) can paint vivid
/// per-segment differences; v1 default journeys reuse a single palette across
/// all 6 keyframes and rely on `hueShiftDegrees` to convey progression. The
/// particle layer does not: it is drawn at one standard density and pace at
/// every keyframe.
///
/// All non-essential fields default to empty/absent so:
///  - The v1 placeholder renderer can ignore them entirely (renders only
///    `gradientColorIDs`, `hueShiftDegrees`, and a `particleConfig.bubbles`
///    layer).
///  - Future renderers can opt into scenery/lighting/parallax without a
///    schema migration — older bundled journeys just have empty arrays.
public struct Keyframe: Hashable, Codable, Sendable {

    /// Which segment of the steps bar this keyframe belongs to (0…5). Stored
    /// (rather than implied by array position) so the bundled catalog is
    /// self-describing and tools that consume it don't need to assume order.
    public let segment: Int

    /// Asset-catalog names for the gradient stops, top to bottom. Resolved
    /// against the SharedUI bundle's `Assets.xcassets`. Light + dark mode
    /// adaptation is handled by the asset catalog (each named entry carries
    /// both appearances). v1 default journeys reference the existing
    /// `Theme.<biome>.Stop1…4` entries; future journeys can introduce
    /// dedicated stops (e.g. `Journey.Titanic.Bow.Stop1`) by adding them
    /// to the SharedUI catalog.
    public let gradientColorIDs: [String]

    /// Per-segment hue rotation applied on top of the resolved gradient.
    /// 0.0 = no shift. v1 default journeys ramp 0/8/16/24/32/40 across
    /// segments to reproduce the existing "environment shifts as steps
    /// progress" visual cue without needing 6 distinct asset palettes.
    /// Future journeys with fully-painted per-segment palettes can leave
    /// this at 0 and rely on the gradient swap alone.
    public let hueShiftDegrees: Double

    /// The particle layer rendered behind the creature at this segment.
    /// `nil` = no particles, which the renderer translates to a fully
    /// suspended emitter (zero battery cost). Every shipped journey carries the
    /// same layer at all six keyframes, and the renderer draws it at one
    /// standard density and pace, so it looks the same from segment 0 to 5.
    public let particleConfig: ParticleConfig?

    /// Asset-catalog names for scenery sprites that should appear at this
    /// segment (parallax-fixed mid-ground objects: a rock cluster, a
    /// shipwreck bow, a kelp stalk). Empty in v1; future complex journeys
    /// (Titanic descent) populate this so the user sees distinct scenery
    /// sweep past as their steps bar fills.
    public let sceneryAssetIDs: [String]

    /// Asset-catalog names for parallax background layers (far-distance
    /// shapes that scroll slowly as the creature swims). Empty in v1;
    /// future journeys use this for distant cliffs, sea-floor silhouettes,
    /// surface light shafts.
    public let parallaxLayerIDs: [String]

    /// Coarse lighting hint for the scene at this segment. `nil` = use the
    /// renderer default. Future renderers (SpriteKit pipeline) interpret
    /// this to tint the ambient light. v1 placeholder ignores it.
    public let lightingHint: LightingHint?

    /// Decorative "light through water" overlay for this segment — soft
    /// crepuscular shafts drawn over the gradient. `nil` = none. Distinct from
    /// `lightingHint` (a coarse ambient-tint cue reserved for the future
    /// SpriteKit lighting pass): this drives the SwiftUI ray overlay in
    /// `TankBackground` today. Moonlit reef uses `.moonlight` (silver, slanting
    /// in from the upper-left); the deep-sea descent uses `.twilight` (cool
    /// blue light welling down from the surface).
    public let lightRays: LightRays?

    public init(
        segment: Int,
        gradientColorIDs: [String],
        hueShiftDegrees: Double = 0,
        particleConfig: ParticleConfig? = nil,
        sceneryAssetIDs: [String] = [],
        parallaxLayerIDs: [String] = [],
        lightingHint: LightingHint? = nil,
        lightRays: LightRays? = nil
    ) {
        self.segment = segment
        self.gradientColorIDs = gradientColorIDs
        self.hueShiftDegrees = hueShiftDegrees
        self.particleConfig = particleConfig
        self.sceneryAssetIDs = sceneryAssetIDs
        self.parallaxLayerIDs = parallaxLayerIDs
        self.lightingHint = lightingHint
        self.lightRays = lightRays
    }

    /// Last-resort fallback used by `Journey.keyframe(at:)` when a malformed
    /// bundle ships with zero keyframes. Renders an empty gradient
    /// (`Color.clear` from the asset catalog by id) and no other content,
    /// so the rest of the scene (creature, bars, pills) stays readable.
    public static let placeholder = Keyframe(
        segment: 0,
        gradientColorIDs: [],
        hueShiftDegrees: 0,
        particleConfig: nil,
        sceneryAssetIDs: [],
        parallaxLayerIDs: [],
        lightingHint: nil
    )
}

// MARK: - LightingHint

/// Coarse ambient-light cue used by future renderers. Stored on `Keyframe`
/// so a journey's scene can shift from bright to dim across the bar (e.g.
/// "deep-sea-descent" goes from `.dim` at segment 0 to `.abyssal` at
/// segment 5). v1 placeholder ignores this; declared up front so adding
/// the SpriteKit renderer doesn't need a `Codable` migration.
public enum LightingHint: String, Hashable, Codable, Sendable, CaseIterable {

    /// No tint, full ambient. The default for journeys that don't manage
    /// lighting explicitly.
    case neutral

    /// Soft / warm shallow-water lighting.
    case bright

    /// Slightly muted; suggests a meter or two below the surface.
    case dim

    /// Cold, low-saturation lighting. Twilight zone (~200m).
    case twilight

    /// Near-black with localized glows. Abyssal zone (>1000m).
    case abyssal

    /// Glowing, low-key. Bioluminescent organisms light the scene.
    case bioluminescent
}

// MARK: - LightRays

/// A soft "light through water" overlay drawn over a journey's gradient — the
/// crepuscular light shafts that give a scene a sense of light filtering in.
///
/// Rendered by `TankBackground`'s SwiftUI ray layer (a `Canvas`, not a particle
/// field), so it composes over the gradient and under the particle emitter.
/// Stored on `Keyframe` so a journey declares it per segment; v1 journeys use a
/// single value across the whole journey. Kept separate from `ParticleKind` on
/// purpose — the rays are a lighting feature, not a particle species, and two
/// journeys with the same particle can want different (or no) rays.
public enum LightRays: String, Hashable, Codable, Sendable, CaseIterable {

    /// Silver moonlight slanting in from the upper-left — the moonlit-reef
    /// night scene.
    case moonlight

    /// Cool blue light welling down from the surface — the deep-sea descent's
    /// twilight zone, where the last of the surface light still reaches.
    case twilight

    /// Warm gold light broken by leaf shadow — the igapó's flooded forest,
    /// where the canopy stands in the water and the light arrives dappled.
    ///
    /// The first style that is **not a clean fan**. Its shafts are cut into
    /// segments along their length, staggered so the gaps never line up into
    /// horizontal bands; the two marine styles keep an unbroken span and render
    /// exactly as they always have. Warm rather than green on purpose: a green
    /// ray over green water is invisible, and canopy light genuinely is golden
    /// where it breaks through.
    case canopy
}
