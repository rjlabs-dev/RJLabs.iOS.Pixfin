#if os(iOS)
import SharedUI
import Testing

@testable import TankBackground

/// Holds the glances' Still Water to the app's own.
///
/// The water behind the widget and the watch (`GlanceWaterBackdrop`) lives in
/// `SharedUI`, which cannot import `StillWaterScene` from `TankBackground`, so
/// the number is restated there. A restated number is free to drift, and the
/// drift would be quiet: a glance with no tank would draw Still Water at a
/// different density from the app's. This target is the one that sees both, as
/// it is for the still particle field's numbers (`StaticParticleParityTests`).
struct GlanceStillWaterParityTests {

    @Test("the glances' Still Water sits on the density ramp where the app's does")
    func stillWaterProgress() {
        #expect(GlanceWaterBackdrop.stillWaterProgress == StillWaterScene.progress)
    }
}
#endif
