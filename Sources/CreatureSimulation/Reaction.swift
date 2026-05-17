import Foundation

/// A short visual flourish the creature plays in response to a touch.
///
/// **Single tap** picks one of `tapReactions` at random — the same pool
/// for every creature, no species/archetype mapping. **Double tap** is
/// always `fart` (a bubble burst from the rear); `fart` is the *only*
/// reaction that emits bubbles and is intentionally excluded from
/// `tapReactions`. The reaction lifecycle is reducer-canonical — the
/// reducer sets `state.activeReaction` on the gesture, runs an effect that
/// sleeps for `duration`, then dispatches `.reactionFinished` to clear the
/// flag. The SKScene observes the flag each render tick and runs the
/// matching `SKAction` once per non-nil edge → keyed via
/// `SKAction(withKey:)` so the animation doesn't restart on every frame.
///
/// All single-tap reactions are pure node transforms (move / rotate /
/// scale / path) so they work with the single static per-stage sprite —
/// no frame or skeletal animation, no particles (bubbles belong to
/// `fart`).
public enum Reaction: String, Hashable, Sendable, CaseIterable {

    /// Vertical pop — up ~40pt and back. A clean breach.
    case leap

    /// Horizontal sprint — ~80pt sideways and back. A startled dash.
    case dart

    /// A rapid damped left-right rotation shimmy — a playful "hi".
    case wiggle

    /// An anisotropic squash-and-stretch with a rebound — a satisfying
    /// "boop" when poked.
    case boop

    /// A quick dash *away* from the touch, a beat, then a drift back —
    /// reads as "you startled me".
    case startleRecoil

    /// Tilt over and hold briefly, then right itself — a curious peek.
    case curiousTilt

    /// A gentle up-and-down bob with a slight tilt, repeated — a calm nod.
    case bob

    /// A small circular loop-the-loop returning to the start position.
    case loop

    /// Double-tap easter egg — the creature "farts" a bubble burst from
    /// its rear with a small recoil nudge. Species-agnostic, **never in
    /// `tapReactions`** (the only bubble-emitting reaction); a sound effect
    /// hooks onto this case once the audio asset ships.
    case fart

    /// The single-tap random pool — every reaction except `fart` (which is
    /// double-tap-only and the sole bubble effect). Single source of truth
    /// for "what a tap can do"; the reducer picks from this with an
    /// injected RNG so tests stay deterministic.
    public static var tapReactions: [Reaction] {
        allCases.filter { $0 != .fart }
    }

    /// How long the reducer holds `activeReaction` before clearing it.
    /// SKScene reads this implicitly via `Reaction.duration` when
    /// scheduling the SKAction so the visual timing matches the state
    /// lifecycle (each value is ≥ its SKAction's total run time).
    public var duration: Duration {
        switch self {
        case .leap:          return .milliseconds(600)
        case .dart:          return .milliseconds(400)
        case .wiggle:        return .milliseconds(480)
        case .boop:          return .milliseconds(460)
        case .startleRecoil: return .milliseconds(760)
        case .curiousTilt:   return .milliseconds(980)
        case .bob:           return .milliseconds(980)
        case .loop:          return .milliseconds(700)
        case .fart:          return .milliseconds(900)
        }
    }
}
