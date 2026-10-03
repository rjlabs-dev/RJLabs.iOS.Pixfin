import Foundation

/// The one clock every weather layer reads.
///
/// The surface shimmer, the lightning and the thunder cue are three renderings
/// of a single storm, so they have to agree about what time it is. This is the
/// instant they all count from.
///
/// **A `static let`, resolved once per process and never again.** A schedule
/// built from `.now` at a call site is rebuilt on every body re-evaluation, so
/// any upstream state change would restart the breathe and re-roll the strike
/// times. Resolving once also keeps the elapsed seconds small enough to read as
/// a number rather than as a timestamp.
///
/// **Why the audio cannot be the clock, which is the question this type exists
/// to answer.** The obvious way to line thunder up with lightning would be to
/// phase both off the ambient loop's playback position. It does not work, for a
/// reason that is not going to change: the loop starts when `play()` is called
/// and sound is **off by default**, so most users never start one at all. A
/// visual that took its phase from audio would have nothing to read. So the
/// dependency runs the other way - the *picture* owns the clock, and the sound
/// is scheduled against it. That is also why the thunder is a one-shot rather
/// than a layer baked into the loop: a 28 s loop and an ~8 s strike interval
/// share no period, and their phase offset is whatever the user's session
/// happened to make it.
public enum WeatherClock {

    /// When the weather started, for this process.
    public static let epoch = Date()

    /// Seconds of weather elapsed at `date`.
    ///
    /// Slowed time in a debug build's slow-motion take (`TimeScale`), which is what keeps the
    /// shimmer and the lightning in step with the rest of the scene there, and the thunder
    /// scheduled against them, which sleeps on the slowed clock.
    public static func elapsed(at date: Date) -> Double {
        #if DEBUG
        date.timeIntervalSince(epoch) / TimeScale.factor
        #else
        date.timeIntervalSince(epoch)
        #endif
    }
}
