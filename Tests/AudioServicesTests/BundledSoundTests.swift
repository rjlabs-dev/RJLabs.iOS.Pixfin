import Testing

@testable import AudioServices

/// The sounds the app plays by name have to be in the bundle: a name with no file is a silent
/// no-op at runtime, so a missing one would never show as a failure anywhere but here.
struct BundledSoundTests {

    /// The paywall showcase's music bed and the celebration it hands over to both ship.
    @Test("the showcase's music bed and the celebration it fades into are bundled")
    func showcaseMusicIsBundled() {
        #expect(bundledSoundURL(named: AmbientAudioID.paywallShowcase) != nil)
        #expect(bundledSoundURL(named: AmbientAudioID.tankComplete) != nil)
    }

    @Test("a name with no file finds nothing")
    func missingNameFindsNothing() {
        #expect(bundledSoundURL(named: "no-such-sound") == nil)
    }
}
