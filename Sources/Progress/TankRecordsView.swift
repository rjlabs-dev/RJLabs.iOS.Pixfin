import Models
import SharedUI
import SwiftUI

/// Lifetime records across the archived-tank roster, for the "Tank
/// records" card. Each is `nil` until there's a completed tank to set it; all
/// derive purely from `@Shared(.galleryRecords)`.
public struct TankRecords: Equatable, Sendable {

    /// A single-tank record (fastest = days, biggest = steps), with the creature.
    public struct TankRecord: Equatable, Sendable {
        public let value: Int
        public let creatureName: String
        public init(value: Int, creatureName: String) {
            self.value = value
            self.creatureName = creatureName
        }
    }

    public struct MonthRecord: Equatable, Sendable {
        public let month: DayKey
        public let count: Int
        public init(month: DayKey, count: Int) {
            self.month = month
            self.count = count
        }
    }

    public struct SpeciesRecord: Equatable, Sendable {
        /// The species itself, not a resolved name: the row renders it through
        /// `displayNameText` so the name follows the environment locale like the
        /// copy around it. Resolving to a `String` here read the process
        /// language, which is why the record showed "Goldfish" on an otherwise
        /// Japanese screen.
        public let species: Species
        public let count: Int
        public init(species: Species, count: Int) {
            self.species = species
            self.count = count
        }
    }

    public let fastestTank: TankRecord?
    public let biggestTank: TankRecord?
    public let mostInMonth: MonthRecord?
    public let topSpecies: SpeciesRecord?

    public init(
        fastestTank: TankRecord?,
        biggestTank: TankRecord?,
        mostInMonth: MonthRecord?,
        topSpecies: SpeciesRecord?
    ) {
        self.fastestTank = fastestTank
        self.biggestTank = biggestTank
        self.mostInMonth = mostInMonth
        self.topSpecies = topSpecies
    }

    public static let empty = TankRecords(
        fastestTank: nil, biggestTank: nil, mostInMonth: nil, topSpecies: nil
    )

    public var isEmpty: Bool {
        fastestTank == nil && biggestTank == nil && mostInMonth == nil && topSpecies == nil
    }
}

/// The "Tank records" card body: lifetime achievements across the whole
/// archived roster — fastest tank, most creatures in a month, biggest tank, and
/// most-raised species — each a labelled row with its value and context. Pure
/// view; until the first tank completes it shows an empty state.
struct TankRecordsView: View {

    let records: TankRecords

    var body: some View {
        if records.isEmpty {
            Text("Progress.TankRecords.Empty", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 80)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if let fastest = records.fastestTank {
                    row(
                        label: "Progress.TankRecords.Fastest",
                        value: Text("Progress.TankRecords.DayCount \(fastest.value)", bundle: .module),
                        detail: Text(verbatim: fastest.creatureName)
                    )
                }
                if let month = records.mostInMonth {
                    row(
                        label: "Progress.TankRecords.MostInMonth",
                        value: Text("Progress.TankRecords.CreatureCount \(month.count)", bundle: .module),
                        detail: Text(verbatim: Self.monthLabel(month.month))
                    )
                }
                if let biggest = records.biggestTank {
                    row(
                        label: "Progress.TankRecords.Biggest",
                        value: Text("Progress.TankRecords.Steps \(biggest.value.formatted())", bundle: .module),
                        detail: Text(verbatim: biggest.creatureName)
                    )
                }
                if let species = records.topSpecies {
                    row(
                        label: "Progress.TankRecords.TopSpecies",
                        value: species.species.displayNameText,
                        detail: Text("Progress.TankRecords.TankCount \(species.count)", bundle: .module)
                    )
                }
            }
        }
    }

    private func row(label: LocalizedStringKey, value: Text, detail: Text) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label, bundle: .module)
                .font(.subheadline)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                value
                    .font(.headline)
                    .monospacedDigit()
                detail
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        // VoiceOver reads "Fastest tank, 5 days, Goldie" as one element.
        .accessibilityElement(children: .combine)
    }

    /// "May 2026" for a month key.
    private static func monthLabel(_ key: DayKey) -> String {
        guard let date = key.start(in: .current) else { return "" }
        return date.formatted(.dateTime.month(.abbreviated).year())
    }
}
