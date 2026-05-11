import Foundation

/// A short visual flourish the creature plays when the user taps it.
///
/// Three reactions cover the v1 placeholder set: a vertical leap (fish-like
/// breach), a horizontal dart (quick burst), and a bubble blow (in-place
/// puff of bubbles). The reaction lifecycle is reducer-canonical — the
/// reducer sets `state.activeReaction` on tap, runs an effect that sleeps
/// for `duration`, then dispatches `.reactionFinished` to clear the flag.
/// The SKScene observes the flag each render tick and runs the matching
/// `SKAction` once per non-nil → keyed via `SKAction(withKey:)` so the
/// animation doesn't restart on every frame.
public enum Reaction: String, Hashable, Sendable, CaseIterable {

    /// Vertical pop — node moves up ~40pt and falls back. Reads as a fish
    /// leaping out of the water for a split second.
    case leap

    /// Horizontal sprint — node darts ~80pt sideways and returns. Reads as
    /// a startled quick swim.
    case dart

    /// In-place puff — emits a small burst of extra bubbles around the node.
    /// Used for archetypes whose body shape doesn't read well in motion
    /// (jellyfish, sea star, coral).
    case bubbleBlow

    /// How long the reducer holds `activeReaction` before clearing it.
    /// SKScene reads this implicitly via `Reaction.duration` when scheduling
    /// the SKAction so the visual timing matches the state lifecycle.
    public var duration: Duration {
        switch self {
        case .leap:       return .milliseconds(600)
        case .dart:       return .milliseconds(400)
        case .bubbleBlow: return .milliseconds(800)
        }
    }

    /// Picks the reaction that best fits a motion archetype. Deterministic
    /// (not actually random) so reducer tests can assert exact reaction
    /// values; the name `random(forArchetype:)` reflects intent — the
    /// reducer doesn't pick a *fixed* reaction per species, the function
    /// could later randomize among archetype-appropriate options without
    /// changing the call site.
    public static func random(forArchetype archetype: MotionArchetype) -> Reaction {
        switch archetype {
        case .fish:       return .leap
        case .squid:      return .dart
        case .octopus:    return .dart
        case .jellyfish:  return .bubbleBlow
        case .seaStar:    return .bubbleBlow
        case .coral:      return .bubbleBlow
        }
    }
}
