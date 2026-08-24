import Models

/// Coarse motion class for the central creature, derived from `Species`.
///
/// Per-species swim cycles need slightly different motion math — a goldfish
/// arcs side-to-side with body-tilt, an octopus pulses vertically with longer
/// period, a jellyfish uniformly bell-pulses, a seahorse barely moves. With
/// SF-Symbol placeholder textures we can't render distinct skeletons or
/// per-bone deformation, but we can apply distinct *transform* profiles to a
/// generic node and still convey the species's character. Real per-species
/// pixel-art atlases swap textures later without changing this mapping.
///
/// The archetype is computed in `CreatureSimulationFeature.State.recomputeTargets()`
/// from `Tank.companionSpecies.id` and stored as a derived target so the
/// SKScene reads it once per render tick rather than re-deriving from the
/// species each frame.
/// `CaseIterable` so the swim-profile floor can be asserted across every
/// archetype rather than a hand-kept list - a new archetype inherits the
/// guarantee that its creature is visibly alive instead of quietly missing it.
public enum MotionArchetype: Hashable, Sendable, CaseIterable {

    /// Side-to-side swim with body-tilt — most fish (goldfish, betta, guppy,
    /// clownfish, blue tang, angelfish, anglerfish, viperfish, gulper eel,
    /// snowflake moray). The default for any unknown species id.
    case fish

    /// Vertical undulation with longer period — slow, deliberate motion.
    case octopus

    /// Uniform bell-pulse via scale oscillation — minimal translation.
    case jellyfish

    /// Near-stationary drift with a gentle vertical sway. Named for the
    /// seahorse, which is a famously slow swimmer - it anchors with the
    /// prehensile tail and holds position against currents, so vigorous
    /// lateral motion would feel wrong - but the profile is really "hovers
    /// rather than travels", which is why the blobfish shares it.
    case seahorse

    /// High-amplitude lateral motion with longer period — squid jet through
    /// open water in deliberate strokes rather than continuous wiggle.
    case squid

    /// Maps a `Species` to a motion archetype. Unknown species ids default
    /// to `.fish` — the safe assumption for the most common shape and the
    /// archetype the placeholder rendering math was originally tuned for.
    public static func archetype(for species: Species) -> MotionArchetype {
        switch species.id {
        case "octopus":     return .octopus
        case "jellyfish":   return .jellyfish
        case "seahorse":    return .seahorse
        case "giant-squid": return .squid
        // A blobfish is neutrally buoyant and has almost no muscle, so it hangs
        // just off the bottom rather than swimming anywhere. `.seahorse` is the
        // behavioural match rather than the anatomical one: it is the profile
        // with the least lateral travel and the longest cycle, which is exactly
        // a fish that hovers. `.fish` would dart it about.
        case "blobfish":    return .seahorse
        // The sea pig walks; nothing here does. It stays on the default
        // alongside the freshwater crab, the pond turtle and the giant
        // salamander, which are the other walkers already riding it. A real
        // benthic-plodder archetype is worth adding for all four at once, not
        // for this one.
        default:            return .fish
        }
    }
}
