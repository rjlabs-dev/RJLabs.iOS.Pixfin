import Testing

@testable import AudioServices

/// The sounds the app plays by name have to be in the bundle: a name with no file is a silent
/// no-op at runtime, so a missing one would never show as a failure anywhere but here.
struct BundledSoundTests {

    /// The completed tank's celebration ships.
    @Test("the completed tank's celebration is bundled")
    func celebrationIsBundled() {
        #expect(bundledSoundURL(named: AmbientAudioID.tankComplete) != nil)
    }

    @Test("a name with no file finds nothing")
    func missingNameFindsNothing() {
        #expect(bundledSoundURL(named: "no-such-sound") == nil)
    }
}
