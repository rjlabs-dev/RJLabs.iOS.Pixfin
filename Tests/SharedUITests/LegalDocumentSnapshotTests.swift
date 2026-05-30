#if os(iOS)
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import SharedUI

/// Snapshot coverage for the native Privacy Policy / Terms of Service screens.
/// `LegalDocumentContent` is the extracted vertical stack (the pushed
/// `LegalDocumentView` wraps it in a `ScrollView`, which declines an intrinsic
/// height), so it captures cleanly via `.sizeThatFits` across both widths.
/// No store, no dependencies — the content is static localized text.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct LegalDocumentSnapshotTests {

    @Test(arguments: LegalDocument.allCases, Appearance.allCases)
    func legalDocument(document: LegalDocument, appearance: Appearance) {
        for device in DeviceWidth.allCases {
            let view = LegalDocumentContent(document: document)
                .frame(width: device.width)
                .background(.background)
                .preferredColorScheme(appearance.colorScheme)
                .environment(\.colorScheme, appearance.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    precision: 0.99,
                    perceptualPrecision: 0.98,
                    layout: .sizeThatFits,
                    traits: UITraitCollection(userInterfaceStyle: appearance.uiStyle)
                ),
                named: "\(document.rawValue)-\(appearance.label)-\(device.label)"
            )
        }
    }

    enum Appearance: String, CaseIterable, Sendable {
        case light, dark
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
        var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
        var label: String { rawValue }
    }

    enum DeviceWidth: String, CaseIterable, Sendable {
        case iPhone, iPad
        var width: CGFloat {
            switch self {
            case .iPhone: return 390   // iPhone 13 Pro
            case .iPad:   return 1024  // iPad Pro 12.9 portrait
            }
        }
        var label: String { rawValue }
    }
}
#endif
