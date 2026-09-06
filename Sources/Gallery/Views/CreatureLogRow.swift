import Models
import SharedUI
import SwiftUI

/// One raising of a species, in the logbook.
///
/// Everything the rows of a species roster share - the sprite, the scientific
/// name, the growth ladder - is stated once in that screen's header, so this
/// row carries only what differs between two raisings of the same animal: the
/// name the user chose, the journey it swam, how long it took, and when it
/// finished. That is why there is no creature art here; a column of identical
/// sprites is what this layout exists to avoid.
///
/// The leading spine is tinted from the **journey's** own palette rather than
/// the species' biome, because the journey is the one visual axis that actually
/// varies between two records of one species. It falls back to the theme
/// gradient when a journey id doesn't resolve, and two raisings on the same
/// journey do land on the same tint - the name and date carry those apart.
struct CreatureLogRow: View {

    let record: GalleryRecord
    let journey: Journey?
    let isLocked: Bool
    let onTap: () -> Void
    let onLockedTap: () -> Void
    let onShare: () -> Void

    var body: some View {
        Button(action: isLocked ? onLockedTap : onTap) {
            HStack(spacing: 12) {
                spine

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: record.creatureName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        // A colour morph appears here as its NAME, not as art.
                        // This row deliberately draws no creature (see above),
                        // so the morph takes the one channel the row has - and
                        // a proper noun is honest here anyway: it is a fact
                        // that genuinely differs between two raisings of one
                        // species, which is exactly what this row is for.
                        if let variantID = record.variantID {
                            Text(LocalizedStringKey("Morph.\(variantID).Name"), bundle: .sharedUI)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    caption
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            }
            // The dim is deliberately light: a locked creature is still one the
            // user raised and named, so it stays legible. Hiding it would take
            // back something they earned rather than gating something new.
            .opacity(isLocked ? 0.55 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !isLocked {
                Button(action: onShare) {
                    Label {
                        Text("Gallery.Cell.ContextMenu.Share", bundle: .module)
                    } icon: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(
            isLocked
                ? AccessibilityID.SpeciesRoster.lockedRow
                : AccessibilityID.SpeciesRoster.row
        )
    }

    /// A 3pt vertical bar in the journey's own gradient - the only per-record
    /// colour on the screen.
    private var spine: some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: spineColors,
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 3)
            .frame(maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    private var spineColors: [Color] {
        // The terminal keyframe is the scene at completion - the state this
        // creature's tank actually finished in.
        if let ids = journey?.keyframes.last?.gradientColorIDs, !ids.isEmpty {
            return ids.map { Color($0, bundle: .sharedUI) }
        }
        return record.theme.galleryGradientColors
    }

    @ViewBuilder
    private var caption: some View {
        if isLocked {
            Text("Gallery.FreeCap.Subscribe.Title", bundle: .module)
        } else if let journey {
            // Two keys rather than one: the day count's plural then has a single
            // argument to agree with, and this format only joins the halves.
            let journeyName = Text(LocalizedStringKey(journey.displayNameKey), bundle: .sharedUI)
            Text("Gallery.Roster.Row.Caption \(journeyName) \(daysText)", bundle: .module)
        } else {
            daysText
        }
    }

    private var daysText: Text {
        Text("Gallery.Roster.Row.Days \(record.daysToComplete)", bundle: .module)
    }

    @ViewBuilder
    private var trailing: some View {
        if isLocked {
            Image(systemName: "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
        } else {
            // The year is always shown, not only when it differs from this one.
            // A roster is meant to be read years after the fact - that is the
            // whole reason it exists - so "28 Apr" beside "20 Apr 2025" would
            // leave the reader working out which of the two is recent. Showing
            // it conditionally would also make the row depend on the current
            // date, which a store-less view has no clock for and no snapshot
            // could pin.
            //
            // `Text(_:format:)` resolves through the environment locale, unlike
            // `Date.formatted()`, which reads the process locale.
            Text(record.completedAt, format: .dateTime.day().month(.abbreviated).year())
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                // Takes its intrinsic width first so a long journey name wraps
                // the caption instead of truncating the date to "28 Apr 20…".
                .layoutPriority(1)
        }
    }
}
