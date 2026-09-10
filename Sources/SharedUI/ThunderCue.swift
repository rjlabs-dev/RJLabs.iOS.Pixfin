import Foundation

/// Which thunder one-shot a given lightning strike sounds.
///
/// Three of them, and the variety is not decoration. The flash fires on a
/// ~8 s mean interval for as long as the tank is open, so one identical
/// thunderclap every eight seconds would be the loudest, most mechanical thing
/// in an app whose whole audio brief is *as ignorable as it is interesting*.
/// Three cues chosen per strike make it read as a storm with depth rather than
/// as a sample on a timer.
///
/// **They vary in character, never in audibility - and that distinction is the
/// whole point of this file.** The thunder that shipped in the `river-storm`
/// loop was a pure sub-bass rumble: measured against the rain bed through a
/// phone speaker's response it sat **19 dB below the rain**, so on the device
/// most people use it was not quiet, it was *absent*. All three cues here clear
/// the rain by +13 / +10 / +8 dB in the same measurement. A future variant that
/// sounds lovely on headphones and disappears on a speaker is the one failure
/// this set exists to prevent - see the mastering note in `README` Part II §3.5.
public enum ThunderCue: String, CaseIterable, Sendable {

    /// A close strike: a sharp splitting crack with a hard attack, then a short
    /// roll. Full-spectrum, and the loudest of the three.
    case crack = "thunder-crack"

    /// A rounded, full-bodied boom that holds its weight and rolls away.
    case clap = "thunder-clap"

    /// A long peal that tumbles for several seconds. Sustained rather than
    /// percussive, so it reads louder than its peak suggests.
    case roll = "thunder-roll"

    /// The bundled one-shot's basename, for `SoundEffectService.play(_:)`.
    ///
    /// The raw value *is* the filename, on the same convention as
    /// `Journey.id` → `<id>.m4a`: one string, so a cue can never name a file
    /// that does not exist under a different spelling.
    public var soundEffectName: String { rawValue }

    /// How long after the flash this cue starts, in seconds.
    ///
    /// **One lag for all three, deliberately.** Varying it by cue was the first
    /// design - a nearer strike sounding sooner - and it is wrong here for a
    /// reason specific to this scene: every flash is drawn *identically*, so
    /// nothing on screen says this one was farther away. A cue arriving a second
    /// late over an identical-looking flash does not read as distance, it reads
    /// as the sound being late, which is the exact complaint this work set out
    /// to remove. Character varies; timing stays tight.
    ///
    /// 0.25 s puts the crack just past the flash's peak (which lands at +0.15 s)
    /// while the light is still at ~83% of full, so eye and ear bind it into one
    /// event - inside the ~200 ms window where audiovisual events are perceived
    /// as simultaneous, and honest at about 85 m of air.
    public static let lag: Double = 0.25

    /// The cue for the strike in slot `n`.
    ///
    /// Hashed rather than cycled, so the sequence does not read as a rotation,
    /// and pure, so the app, a test and a second device all agree without a seed
    /// to thread anywhere - the same reasoning `StormFlashView.strikeOffset`
    /// records for the strike times themselves.
    ///
    /// **Salted differently from `strikeOffset`, and that matters.** Both draw
    /// from one hash of the slot index; sharing the salt would tie the cue to
    /// *where in its slot* the strike falls, so every late strike would sound
    /// the same cue forever. A different constant decorrelates them.
    public static func forSlot(_ n: Double) -> ThunderCue {
        let all = allCases
        let draw = StormFlashView.hash(UInt64(max(0, n)) &+ 0x9E37)
        return all[min(Int(draw * Double(all.count)), all.count - 1)]
    }
}
