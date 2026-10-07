#if DEBUG
import Foundation
import SwiftUI
#if os(iOS)
import SpriteKit
import UIKit
#endif

/// Slow motion, for the App Store preview's takes: the app runs `factor` times slower than
/// real time while a take is recorded, and the recording is sped back up by the same factor.
///
/// The simulator stalls now and then for longer than a frame of the preview, and a stall in the
/// recording is a frozen frame in the preview. Sped back up, a stall shrinks by the factor, and
/// one under the 33 ms of a frame at 30 fps is gone: 8 hides the iPhone simulator's stalls,
/// which run to about 185 ms, and the iPad's, which run to about 280 ms, want 10.
///
/// **Everything a take shows slows by the one factor, or its parts drift out of step**: the
/// steps bar is a SwiftUI animation a reducer sleeps out on the clock, and the stage-up it
/// stops for is SpriteKit actions the reducer sleeps out too. Each thing is slowed where it
/// keeps its time, because no one switch reaches them all:
///
/// - **The reducers' timers** sleep on `TimeScaledClock`, which `AppLaunch` installs as the
///   continuous clock on a UI-test launch, and the HealthKit mock's step climbs stretch by the
///   factor (`MockHealthKitService.slowDown(by:)`).
/// - **SwiftUI animations** a transaction carries (`withAnimation`, an effect's
///   `send(_:animation:)`) slow under `timeScaledAnimations()`, which goes on the root of each
///   screen a take shows; an implicit `.animation(_:value:)` is slowed where it is declared
///   (`Animation.timeScaled`).
/// - **UIKit and Core Animation** - a push, a presentation - slow with the window's layer
///   speed (`timeScaledWindow()`), which reaches nothing SwiftUI or SpriteKit times itself.
/// - **SpriteKit** keeps two clocks of its own. A scene's `speed` slows its actions, and its
///   `update(_:)` divides the frame's timestamp by the factor for the motion it drives; an
///   emitter ignores both, so each one a take shows is dilated (`SKEmitterNode.dilate(by:)`).
/// - **The weather** reads `WeatherClock`, which counts slowed time.
/// - **The onboarding plan page's line**, the one page of the tour a take shows, divides the
///   time since it started by the factor (`OnboardingPlanDrawing.timeScale`).
///
/// What no take shows is left at real time: the onboarding tour's and the paywall's
/// creatures (`CreatureShowcaseScene`, the carousel's crackle), and the content of every sheet
/// and cover, which is hosted apart from the screen that presents it.
///
/// DEBUG only, and only on a UI-test launch, since the slowed clock is a UI-test dependency:
/// `-uitest-run YES -uitest-time-scale 8`.
public enum TimeScale {

    /// How many times slower than real time the app runs: the `uitest-time-scale` launch value
    /// on a UI-test launch, and 1 on every other.
    public static let factor: Double = factor(
        value: UITestLaunchValue.timeScale.stringValue,
        uiTestRun: UITestLaunchArgument.uiTestRun.isEnabled
    )

    /// Whether the app runs slower than real time.
    public static var isSlowed: Bool { factor > 1 }

    /// The rule behind `factor`: a finite number of at least 1, on a UI-test launch. Anything
    /// else runs the app at real time, so a stray value can never speed it up.
    static func factor(value: String?, uiTestRun: Bool) -> Double {
        guard uiTestRun, let value, let factor = Double(value), factor.isFinite, factor >= 1 else {
            return 1
        }
        return factor
    }
}

// MARK: - The reducers' clock

/// A continuous clock running `factor` times slower than real time: the clock a reducer sleeps
/// on under the capture's time scale, so a bar's travel, a stage-up's hold and the
/// celebration's beats last as much longer as the animations they wait out.
///
/// Its instants count slowed time from the moment it was made, and a sleep lasts `factor`
/// times as long on the continuous clock underneath.
public struct TimeScaledClock: Clock {

    public struct Instant: InstantProtocol {

        /// Slowed time since the clock was made.
        let offset: Swift.Duration

        public func advanced(by duration: Swift.Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        public func duration(to other: Instant) -> Swift.Duration {
            other.offset - offset
        }

        public static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    /// How many times slower than real time the clock runs.
    public let factor: Double

    private let base = ContinuousClock()
    private let origin: ContinuousClock.Instant

    public init(factor: Double) {
        self.factor = max(1, factor)
        origin = base.now
    }

    public var now: Instant {
        Instant(offset: origin.duration(to: base.now) / factor)
    }

    public var minimumResolution: Swift.Duration {
        base.minimumResolution
    }

    public func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
        try await base.sleep(
            until: origin.advanced(by: deadline.offset * factor),
            tolerance: tolerance.map { $0 * factor }
        )
    }
}

// MARK: - SwiftUI

extension Animation {

    /// This animation at the capture's time scale: `factor` times slower, or itself at real time.
    public var timeScaled: Animation {
        TimeScale.isSlowed ? speed(1 / TimeScale.factor) : self
    }
}

extension View {

    /// Runs the animations a transaction carries through this view at the capture's time scale:
    /// `withAnimation`, and an effect's `send(_:animation:)`. Nothing at real time.
    ///
    /// **It goes on the root of each screen a take shows, inside its navigation stack, and never
    /// above a tab view or a navigation stack.** A transaction modifier reaches only the views in
    /// its own hosting graph, and those containers host their screens in UIKit controllers of
    /// their own. Measured on the iOS 27 simulator, one above them does not leave their
    /// animations at real time, it takes them away: an animated change inside snaps to its end.
    /// A screen pushed over this one, and a sheet or cover presented from it, are hosted apart
    /// too, so they animate at real time unless they carry the modifier themselves.
    ///
    /// An implicit `.animation(_:value:)` below it is untouched: that modifier puts its own
    /// animation on the transaction after this one has run, so it is slowed where it is declared
    /// (`Animation.timeScaled`).
    public func timeScaledAnimations() -> some View {
        modifier(TimeScaledAnimations())
    }
}

/// `View.timeScaledAnimations()`: no modifier at all at real time, so a normal launch draws
/// exactly what it would without it.
private struct TimeScaledAnimations: ViewModifier {

    @ViewBuilder
    func body(content: Content) -> some View {
        if TimeScale.isSlowed {
            content.transaction { $0.animation = $0.animation?.timeScaled }
        } else {
            content
        }
    }
}

#if os(iOS)
extension View {

    /// Runs UIKit and Core Animation in this view's window at the capture's time scale: a push,
    /// a presentation, a system control's own animation. Nothing at real time.
    ///
    /// A window's layer speed reaches every Core Animation animation in the window, and nothing
    /// that keeps its own time: SwiftUI's animations run on SwiftUI's clock, and SpriteKit's on
    /// the display's, so neither is slowed twice by it.
    public func timeScaledWindow() -> some View {
        modifier(TimeScaledWindow())
    }
}

/// `View.timeScaledWindow()`: nothing at all at real time, as `TimeScaledAnimations`.
private struct TimeScaledWindow: ViewModifier {

    @ViewBuilder
    func body(content: Content) -> some View {
        if TimeScale.isSlowed {
            content.background(WindowLayerSpeed(speed: Float(1 / TimeScale.factor)))
        } else {
            content
        }
    }
}

/// Puts `speed` on the layer of whichever window it lands in.
private struct WindowLayerSpeed: UIViewRepresentable {

    let speed: Float

    func makeUIView(context: Context) -> Probe {
        Probe(speed: speed)
    }

    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {

        let speed: Float

        init(speed: Float) {
            self.speed = speed
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.layer.speed = speed
        }
    }
}

// MARK: - SpriteKit

extension SKEmitterNode {

    /// Runs this emitter `factor` times slower than it was configured to run.
    ///
    /// SpriteKit gives a scene's `speed` to its actions and never to its emitters, so the
    /// emitter's own rates are stretched instead. Its particles live `factor` times longer and
    /// are born `factor` times less often, so as many are on screen at once. They move `factor`
    /// times slower and accelerate `factor`² times less, so each covers the same ground over its
    /// longer life. Every change per second - a fade, a spin, a scale, a colour - and the action
    /// each particle runs slow by `factor`, and a keyframe sequence, which runs over a particle's
    /// life, stretches with the life.
    ///
    /// Once per emitter, after everything that configures it has run: a rate set afterwards
    /// undoes the dilation, so a caller that sets one every frame divides it by `factor` there.
    public func dilate(by factor: CGFloat) {
        guard factor.isFinite, factor > 1 else { return }
        particleLifetime *= factor
        particleLifetimeRange *= factor
        particleBirthRate /= factor
        particleSpeed /= factor
        particleSpeedRange /= factor
        xAcceleration /= factor * factor
        yAcceleration /= factor * factor
        particleAlphaSpeed /= factor
        particleScaleSpeed /= factor
        particleRotationSpeed /= factor
        particleColorBlendFactorSpeed /= factor
        particleColorRedSpeed /= factor
        particleColorGreenSpeed /= factor
        particleColorBlueSpeed /= factor
        particleColorAlphaSpeed /= factor
        if let particleAction {
            particleAction.speed /= factor
        }
    }
}
#endif
#endif
