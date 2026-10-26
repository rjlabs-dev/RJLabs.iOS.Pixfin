import Foundation

/// A short visual flourish the creature plays in response to a touch.
///
/// **Single tap** picks one of `tapReactions` at random — the same pool
/// for every creature, no per-species mapping. **Double tap** is always
/// `fart`
/// (a bubble burst from the rear); `fart` is the *only* reaction that
/// emits bubbles and is never in the tap pool. The reaction lifecycle is
/// reducer-canonical — the reducer sets `state.activeReaction` on the
/// gesture, runs an effect that sleeps for `duration`, then dispatches
/// `.reactionFinished` to clear the flag. The SKScene observes the flag
/// each render tick and runs the matching `SKAction` once per non-nil
/// edge → keyed via `SKAction(withKey:)` so the animation doesn't restart
/// on every frame.
///
/// All single-tap reactions are pure node transforms (move / rotate /
/// scale / path) so they work with the single static per-stage sprite —
/// no frame or skeletal animation, no particles (bubbles belong to
/// `fart`).
///
/// Showcases and decorative button creatures play these same reactions without a reducer,
/// holding each one for `duration` themselves. Buttons scale the travel and bubble plume
/// to their small space and play a shuffled deck automatically, without touch handling.
public enum Reaction: String, Hashable, Sendable, CaseIterable {

    /// Vertical pop — up ~40pt and back. A clean breach.
    case leap

    /// Horizontal sprint — ~80pt sideways and back. A startled dash.
    case dart

    /// A full 360° in-place barrel roll + a small hop — a somersault.
    /// Universal (every creature). Note: the spin's corner sweep can clip
    /// the tank card for larger sprites near an edge — accepted as the
    /// tradeoff for a single shared reaction pool.
    case flip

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
    /// its rear with a small recoil nudge. Chosen species-agnostically (every
    /// creature farts) and **never in the tap pool** — it is the only
    /// bubble-emitting reaction. Which *way* the plume leaves is not
    /// species-agnostic: the rear is wherever the sprite happens to have drawn
    /// it, so the scene resolves a direction per species and growth stage (see
    /// `TankScene.fartVent(species:stage:)`). Plays the `reaction-fart` cue like
    /// every other case (see `soundEffectName`).
    case fart

    /// The single-tap random pool — every reaction except `fart` (which
    /// is double-tap-only and the sole bubble effect). The same pool for
    /// every creature; the reducer picks from it with an injected RNG so
    /// tests stay deterministic.
    public static var tapReactions: [Reaction] {
        allCases.filter { $0 != .fart }
    }

    /// Curated subset played on the periodic "celebration beat" while a tank
    /// is completed — only the gentle, *joyful* reads. Excludes startled /
    /// big-displacement / easter-egg reactions (`dart`, `startleRecoil`,
    /// `leap`, `flip`, `boop`, `fart`) so an unprompted ambient flourish
    /// never looks like alarm or clips the card. Same injected-RNG pick as
    /// the tap pool, so tests stay deterministic.
    public static var celebrationBeats: [Reaction] {
        [.wiggle, .bob, .loop]
    }

    /// How long the reducer holds `activeReaction` before clearing it.
    ///
    /// **Each value is the SKAction's total run time plus a ~200ms+
    /// margin — keep the slack.** The reducer's `clock.sleep(for:)` and
    /// the scene's `SKAction` run on independent timelines and the action
    /// starts a frame *after* the flag is set, so if `duration` only
    /// equalled the action length the flag could clear mid-action, cutting
    /// the (net-zero) action short before it finished returning to rest.
    /// The scene absorbs that gap rather than snapping across it - it
    /// measures the leftover offset and decays it away - but the creature
    /// still visibly glides back from wherever the action was interrupted,
    /// which is a correction the user should never have to see. The margin
    /// guarantees the action completes its return while still frozen, so
    /// there is nothing to absorb; the brief at-rest hold before swim
    /// resumes is imperceptible. (Action lengths in `CreatureReactionAnimation.action(for:vent:)`, held by `CreatureReactionAnimationTests`: leap
    /// .60 · dart .40 · flip .50 · wiggle .38 · boop .40 ·
    /// startleRecoil .66 · curiousTilt .90 · bob .88 · loop .60 ·
    /// fart-recoil .70.)
    public var duration: Duration {
        switch self {
        case .leap:          return .milliseconds(800)
        case .dart:          return .milliseconds(600)
        case .flip:          return .milliseconds(750)
        case .wiggle:        return .milliseconds(600)
        case .boop:          return .milliseconds(600)
        case .startleRecoil: return .milliseconds(900)
        case .curiousTilt:   return .milliseconds(1150)
        case .bob:           return .milliseconds(1100)
        case .loop:          return .milliseconds(820)
        case .fart:          return .milliseconds(950)
        }
    }

    /// Basename of the one-shot sound effect this reaction plays (no
    /// extension) — bundled as `<name>.m4a` in `AppDependencies`'
    /// `Resources/Audio/`. Kebab-cased to match the asset convention, so it is
    /// deliberately NOT `rawValue` (which is camelCase): `startleRecoil` →
    /// `"reaction-startle-recoil"`. `Tank` resolves and plays it through
    /// `SoundEffectService` the moment a reaction begins; the cues are mastered
    /// a touch hotter than the ambient bed so a touch reads clearly over it.
    public var soundEffectName: String {
        switch self {
        case .leap:          return "reaction-leap"
        case .dart:          return "reaction-dart"
        case .flip:          return "reaction-flip"
        case .wiggle:        return "reaction-wiggle"
        case .boop:          return "reaction-boop"
        case .startleRecoil: return "reaction-startle-recoil"
        case .curiousTilt:   return "reaction-curious-tilt"
        case .bob:           return "reaction-bob"
        case .loop:          return "reaction-loop"
        case .fart:          return "reaction-fart"
        }
    }
}
