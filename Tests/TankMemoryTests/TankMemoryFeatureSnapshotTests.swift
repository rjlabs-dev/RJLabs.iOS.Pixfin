#if os(iOS)
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import TankMemory

@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankMemoryFeatureSnapshotTests {

    /// The caption sheet, which opens only on a photo: after the camera, with a line typed, and
    /// while the photo is being written. (Its no-camera and camera-off variants went when a
    /// memory came to need a photo: those cases end in an alert or nothing, never this sheet.)
    @Test(arguments: Variant.allCases, SnapshotLanguage.allCases)
    func snapshotCaptionSheet(variant: Variant, language: SnapshotLanguage) {
        for theme in language.themes {
            for device in language.devices(for: theme) {
                let store = withDependencies {
                    $0.cameraAccessService = InertCameraAccessService()
                    $0.memoryPhotoRepository = InertMemoryPhotoRepository()
                    $0.analyticsService = InertAnalyticsService()
                } operation: {
                    Store(initialState: variant.state) { TankMemoryFeature() }
                }
                let host = UIHostingController(
                    rootView: TankMemoryCaptionContent(store: store)
                        .snapshotLanguage(language)
                        .preferredColorScheme(theme.colorScheme)
                        .snapshotGlassDisabled()
                )
                host.overrideUserInterfaceStyle = theme.uiStyle

                assertSnapshot(
                    of: host,
                    as: .image(on: device.config, traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                    named: "caption-\(variant.rawValue)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    /// The tank's camera button on its own, at the default size and at the largest
    /// accessibility size, where the circle has to grow with its glyph.
    @Test(arguments: [DynamicTypeSize.large, .accessibility5])
    func snapshotButton(size: DynamicTypeSize) {
        for theme in Theme.allCases {
            let view = TankMemoryButton {}
                .padding(20)
                .background(Color.blue.opacity(0.6))
                .environment(\.dynamicTypeSize, size)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)
                .snapshotGlassDisabled()
            assertSnapshot(
                of: view,
                as: .image(layout: .sizeThatFits, traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)),
                named: "button-\(size == .large ? "default" : "ax5")-\(theme.label)"
            )
        }
    }

    enum Variant: String, CaseIterable, Sendable {
        case photo
        case typed
        case saving

        var state: TankMemoryFeature.State {
            var state = TankMemoryFeature.State(
                tankID: UUID(0),
                stageIndex: 1,
                tankMemories: Shared(value: [])
            )
            state.captionSheet = .init(id: UUID(1))
            switch self {
            case .photo:
                state.capturedPhoto = Self.drawnPhoto
            case .typed:
                state.capturedPhoto = Self.drawnPhoto
                state.caption = "Took the long way home by the river"
            case .saving:
                state.capturedPhoto = Self.drawnPhoto
                state.caption = "Took the long way home by the river"
                state.isSaving = true
            }
            return state
        }

        /// A drawn stand-in for a camera photo, so the baselines never depend on a real one.
        static let drawnPhoto: CapturedPhoto = {
            let size = CGSize(width: 1200, height: 900)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor.systemYellow.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 800, y: 120, width: 220, height: 220))
                UIColor.systemGreen.setFill()
                context.fill(CGRect(x: 0, y: 620, width: size.width, height: 280))
            }
            return CapturedPhoto(image: image)
        }()
    }
}
#endif
