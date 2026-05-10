import Foundation

/// Per-keyframe particle layer configuration.
///
/// Lives on `Keyframe` so a `Journey` can choose how the ambient particles
/// behave at each segment of the bar — e.g., a freshwater journey ramps up
/// bubbles as the tank matures, a Titanic descent journey switches from
/// marine snow at shallow segments to swirling rust flakes as the user
/// "descends" toward the wreck. v1 only paints `.bubbles`; the other kinds
/// are placeholders so future journeys can use them without a model
/// migration.
public struct ParticleConfig: Hashable, Codable, Sendable {

    public let kind: ParticleKind

    /// Density of the layer, 0.0 (none) to 1.0 (max). Renderers map this to
    /// emitter rate — at 0 the emitter is suspended entirely (no battery
    /// cost, no visible particles).
    public let intensity: Double

    /// Speed multiplier for particle motion. 1.0 is the renderer's natural
    /// rate, 0.5 is half-speed (lazy drift), 2.0 is double (energetic).
    public let speed: Double

    public init(
        kind: ParticleKind,
        intensity: Double = 0.5,
        speed: Double = 1.0
    ) {
        self.kind = kind
        self.intensity = max(0, min(1, intensity))
        self.speed = max(0, speed)
    }
}

/// The visual species of a particle layer.
///
/// Cases beyond `.bubbles` are reserved for future journeys — declaring
/// them up front (rather than adding cases later) keeps `Codable` payloads
/// of archived tanks stable: a `GalleryRecord` archived in v1.x can be
/// re-rendered in v2.x even after we ship a `bioluminescence` journey,
/// because the JSON enum value `"bioluminescence"` was always reachable
/// in the type. Adding a case to a `Codable` enum after the fact would
/// reject older payloads under strict decoding.
///
/// Renderers fall back to a no-op when they don't know how to draw a
/// particular kind; that keeps the v1 placeholder scene from crashing if
/// a future journey somehow ends up referenced (it shouldn't, since the
/// catalog is closed in v1, but defense-in-depth is cheap here).
public enum ParticleKind: String, Hashable, Codable, Sendable, CaseIterable {

    /// Rising spherical bubbles. The v1-only kind, used by the three default
    /// journeys (freshwater drift, tropical reef swim, deep sea descent).
    case bubbles

    /// Reserved for a Titanic-style wreck journey: small rust flakes
    /// drifting through midwater currents.
    case rust

    /// Reserved for deep-sea journeys: slow-falling marine snow (organic
    /// detritus drifting from above).
    case marineSnow

    /// Reserved for deep-sea / abyssal journeys: glowing motes of plankton
    /// or microbes, slow-pulsing.
    case bioluminescence

    /// Reserved for freshwater / pond journeys: pollen dots drifting on
    /// surface currents.
    case pollen

    /// Reserved for ancient-ruins journeys: kicked-up silt and debris.
    case dust
}
