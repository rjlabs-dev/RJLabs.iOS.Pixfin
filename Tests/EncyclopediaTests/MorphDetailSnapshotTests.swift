#if os(iOS)
import AppDependencies
import AppTesting
import Models
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import Encyclopedia

/// The colour-morph entry, in the four states its status line has.
///
/// Store-less, so no tank is seated into the shared slice to reach them - the
/// wear state is passed in, which is the whole reason `MorphDetailContent` takes
/// it rather than reading it.
///
/// The bar button is deliberately absent from these: it lives in
/// `MorphDetailView`'s toolbar, which `.image(layout: .sizeThatFits)` does not
/// render. That is the same gap the species entry's Raise button has, and it is
/// the one thing on this screen to check by hand in the long locales - a German
/// "Verwenden" beside a centred morph name is what would truncate the title.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct MorphDetailSnapshotTests {

    @Test(arguments: SampleWearState.allCases, SnapshotLanguage.allCases)
    func morphEntrySnapshot(sample: SampleWearState, language: SnapshotLanguage) {
        let species = BundledSpeciesRepository().species(id: "goldfish")!
        let variant = CreatureVariant(id: "shubunkin", speciesID: "goldfish")

        for theme in language.themes {
            for device in language.devices(for: theme) {
                let view = MorphDetailContent(
                    species: species,
                    variant: variant,
                    wearState: sample.wearState
                )
                    .frame(width: device.width)
                    .background(.background)
                    .snapshotLanguage(language)
                    .preferredColorScheme(theme.colorScheme)
                    .environment(\.colorScheme, theme.colorScheme)

                assertSnapshot(
                    of: view,
                    as: .image(
                        layout: .sizeThatFits,
                        traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                    ),
                    named: "\(sample.label)-\(theme.label)-\(device.label)",
                    language: language
                )
            }
        }
    }

    enum SampleWearState: String, CaseIterable, Sendable {
        /// The only state with no status line: the bar button says it instead.
        case wearable
        case worn
        case otherSpecies
        case noTank

        var wearState: MorphDetailFeature.State.WearState {
            switch self {
            case .wearable:     return .wearable
            case .worn:         return .worn
            case .otherSpecies: return .otherSpecies
            case .noTank:       return .noTank
            }
        }

        var label: String { rawValue }
    }
}
#endif
