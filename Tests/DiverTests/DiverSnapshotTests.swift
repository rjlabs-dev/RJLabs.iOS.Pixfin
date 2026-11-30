#if os(iOS)
import AppTesting
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Diver

/// Snapshot coverage for the diving buddy: every expression, every pose and every suit colour
/// once each, and its line beside it in every language on the axis.
///
/// The diver's idle motion (its bob, a wave's swing, the bubbles) stops with the creature-scene
/// and particle switches, and its line is drawn whole, so every baseline is still. The diver's
/// own captures pair the theme and the device diagonally, as the language axis does for English
/// (light on the iPhone, dark on the iPad): the device asks whether it fits and the theme whether
/// its colours resolve, and neither depends on the other.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct DiverSnapshotTests {

    @Test(arguments: DiverExpression.allCases)
    func expression(_ expression: DiverExpression) {
        for (theme, device) in Self.pairs {
            assertDiver(
                DiverView(expression: expression),
                named: "expression-\(expression.rawValue)-\(theme.label)-\(device.label)",
                theme: theme,
                device: device
            )
        }
    }

    @Test(arguments: DiverPose.allCases)
    func pose(_ pose: DiverPose) {
        for (theme, device) in Self.pairs {
            assertDiver(
                DiverView(pose: pose),
                named: "pose-\(pose.rawValue)-\(theme.label)-\(device.label)",
                theme: theme,
                device: device
            )
        }
    }

    /// Each suit with a lamp colour beside it, so every lamp colour is drawn too.
    @Test(arguments: DiverAppearance.Suit.allCases)
    func suit(_ suit: DiverAppearance.Suit) {
        let lamps = DiverAppearance.Lamp.allCases
        let index = DiverAppearance.Suit.allCases.firstIndex(of: suit) ?? 0
        let appearance = DiverAppearance(suit: suit, lamp: lamps[index % lamps.count])
        for (theme, device) in Self.pairs {
            assertDiver(
                DiverView(appearance: appearance, pose: .raised, expression: .cheering),
                named: "suit-\(suit.rawValue)-\(appearance.lamp.rawValue)-\(theme.label)-\(device.label)",
                theme: theme,
                device: device
            )
        }
    }

    /// The line beside the diver, in every language on the axis (English light and dark, the
    /// rest light, as the axis sets out), each the line in its own words.
    @Test(arguments: LineFixture.allCases, SnapshotLanguage.allCases)
    func lineBesideTheDiver(fixture: LineFixture, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = DiverWithLine(
                    line: fixture.line,
                    pose: fixture.pose,
                    expression: fixture.expression,
                    reveals: false,
                    diverWidth: device == .iPhone ? 160 : 260
                )
                .padding(16)
                .frame(width: device.width)
                .background(.background)
                .snapshotLanguage(language)
                .snapshotted(theme: theme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(fixture.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The launch screen at its two ends: the still picture it opens on (the storyboard's), and
    /// the live diver it cross-fades into, which should sit on the same pixels.
    @Test(arguments: [false, true])
    func launch(live: Bool) {
        for (theme, device) in Self.pairs {
            let size = device == .iPhone ? CGSize(width: 393, height: 852) : CGSize(width: 1032, height: 1376)
            let view = PixfinLaunchView(live: live)
                .frame(width: size.width, height: size.height)
                .snapshotted(theme: theme)
            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: size.width, height: size.height),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "launch-\(live ? "live" : "still")-\(theme.label)-\(device.label)"
            )
        }
    }

    // MARK: Helpers

    /// Light on the iPhone, dark on the iPad.
    private static var pairs: [(Theme, DeviceConfig)] {
        Theme.allCases.flatMap { theme in
            SnapshotLanguage.en.devices(for: theme).map { (theme, $0) }
        }
    }

    private func assertDiver(
        _ diver: DiverView,
        named name: String,
        theme: Theme,
        device: DeviceConfig,
        testName: String = #function,
        line: UInt = #line
    ) {
        // The canvas fits its shape into what it is offered, and a size-that-fits capture offers
        // no height, so it is given the height its width asks for or it draws nothing.
        let width: CGFloat = device == .iPhone ? 300 : 480
        let view = diver
            .frame(width: width, height: width / DiverGeometry.canvasAspect)
            .padding(16)
            .background(.background)
            .snapshotted(theme: theme)

        assertSnapshot(
            of: view,
            as: .image(
                layout: .sizeThatFits,
                traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
            ),
            named: name,
            testName: testName,
            line: line
        )
    }
}

/// The lines the onboarding pages show first, each with the face and pose it is said with.
enum LineFixture: String, CaseIterable, Sendable {
    case greeting
    case growTogether

    var line: DiverLine {
        switch self {
        case .greeting: .greeting
        case .growTogether: .growTogether(name: "Pip")
        }
    }

    var pose: DiverPose {
        switch self {
        case .greeting: .wave
        case .growTogether: .raised
        }
    }

    var expression: DiverExpression {
        switch self {
        case .greeting: .happy
        case .growTogether: .cheering
        }
    }
}

private extension View {
    /// The switches every diver snapshot takes: glass drawn opaque, and the particles' and the
    /// creature scenes' motion off, so the diver neither bobs nor blows bubbles, in `theme`.
    func snapshotted(theme: Theme) -> some View {
        self
            .snapshotGlassDisabled()
            .snapshotTankParticlesDisabled()
            .snapshotCreatureScenesDisabled()
            .environment(\.colorScheme, theme.colorScheme)
            .preferredColorScheme(theme.colorScheme)
    }
}
#endif
