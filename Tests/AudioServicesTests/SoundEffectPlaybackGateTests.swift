import Testing

@testable import AudioServices

/// The gate decides whether a one-shot may reach `AVAudioPlayerNode.play()`. Playing on
/// an engine whose I/O the system has suspended (the app backgrounded, or the session
/// interrupted) raises an exception Swift can't catch, which crashed 3.3.0 a few seconds
/// after the app left the foreground; these pin that both conditions close it and that
/// neither one ending reopens it while the other still holds.
struct SoundEffectPlaybackGateTests {

    @Test("a fresh gate allows playback")
    func freshGateAllowsPlayback() {
        #expect(SoundEffectPlaybackGate().allowsPlayback)
    }

    @Test("backgrounding closes the gate and returning reopens it")
    func backgroundClosesAndForegroundReopens() {
        var gate = SoundEffectPlaybackGate()
        gate.backgroundChanged(true)
        #expect(!gate.allowsPlayback)
        gate.backgroundChanged(false)
        #expect(gate.allowsPlayback)
    }

    @Test("an interruption closes the gate and its end reopens it")
    func interruptionClosesAndEndReopens() {
        var gate = SoundEffectPlaybackGate()
        gate.interruptionChanged(true)
        #expect(!gate.allowsPlayback)
        gate.interruptionChanged(false)
        #expect(gate.allowsPlayback)
    }

    @Test("an interruption ending in the background keeps the gate closed")
    func interruptionEndingInBackgroundStaysClosed() {
        var gate = SoundEffectPlaybackGate()
        gate.interruptionChanged(true)
        gate.backgroundChanged(true)
        gate.interruptionChanged(false)
        #expect(!gate.allowsPlayback)
        gate.backgroundChanged(false)
        #expect(gate.allowsPlayback)
    }

    @Test("returning to the foreground mid-interruption keeps the gate closed")
    func foregroundDuringInterruptionStaysClosed() {
        var gate = SoundEffectPlaybackGate()
        gate.backgroundChanged(true)
        gate.interruptionChanged(true)
        gate.backgroundChanged(false)
        #expect(!gate.allowsPlayback)
        gate.interruptionChanged(false)
        #expect(gate.allowsPlayback)
    }
}
