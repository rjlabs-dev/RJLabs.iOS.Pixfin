import Models
import SharedUI
import SwiftUI

/// One raising of a species, in the logbook.
///
/// Everything the rows of a species roster share - the scientific name, the
/// growth ladder - is stated once in that screen's header, so this row carries
/// what differs between two raisings of the same animal: the name the user
/// chose, the colour it was raised in, the journey it swam, how long it took,
/// and when it finished.
///
/// **The row used to carry no creature art at all, and that reversed when
/// colour morphs shipped.** The objection was a column of identical sprites,
/// which is exactly what a species raised five times canonically would be. A
/// species raised five times in five morphs is the opposite: five different
/// fish, and a screen that rendered that difference as five words was
/// describing a colour rather than showing it. So the thumbnail is drawn on
/// **every** row rather than only the morphed ones - a ragged column where
/// some rows have art and some do not is worse than a repetitive one, and a
/// canonical row still wants to show what that creature looked like.
///
/// It carries its own fill because the card underneath is already
/// `secondarySystemBackground`: a disc of the same colour would be invisible,
/// and the tancho is a white fish, which on a pale card would be too. The fill
/// is deliberately neutral rather than the journey's gradient, which the
/// caption already names in words.
///
/// **A 3pt spine in the journey's palette used to lead the row, and the
/// thumbnail is what retired it.** It existed because the journey was the only
/// visual axis that varied between two raisings of one species, back when the
/// row drew no creature. Once the creature arrived the spine became a second
/// colour immediately beside it, competing with the one thing the row is now
/// showing - and it was always the weaker of the two, since two raisings on the
/// same journey landed on the same tint while the caption named that journey in
/// words anyway.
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
                thumbnail

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: record.creatureName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        // The morph's name, beside the thumbnail that shows
                        // its colour. Both, not one: the disc is what a colour
                        // morph is *for*, but it cannot say which variety this
                        // is, and the name is a proper noun with a history
                        // behind it rather than a label for the picture.
                        //
                        // Through `CreatureVariant.displayNameText(id:)` rather
                        // than a `LocalizedStringKey` assembled here. Writing
                        // `LocalizedStringKey("Morph.\(id).Name")` inline picks
                        // the `StringInterpolation` overload, which asks the
                        // bundle for `Morph.%@.Name`, finds nothing, and draws
                        // the assembled key on screen - which is what this row
                        // did from the day it was written until a seeded morph
                        // finally put a variant in front of it. The helper
                        // takes a `String`, so it selects `init(_ value:)`.
                        if let variantID = record.variantID {
                            CreatureVariant.displayNameText(id: variantID)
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

    /// The creature as it was raised: its terminal-stage sprite in the morph it
    /// wore, or the canonical one where it wore none.
    ///
    /// Small on purpose. What a colour morph has to convey here is a colour, and
    /// this row's subject is still the name, the scene and the dates - so the
    /// disc reads at a glance without taking the leading space those need. It is
    /// hidden from VoiceOver because the row combines into one element and the
    /// morph is already in it as a word.
    private var thumbnail: some View {
        Group {
            if let stage = record.species.growthStages.last,
               let art = record.species.image(.stage(stage), variant: record.variantID) {
                art.resizable().scaledToFit()
            } else {
                Image(systemName: record.species.symbolPlaceholder)
                    .font(.system(size: 15, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(3)
        .frame(width: 36, height: 36)
        .background { Circle().fill(Color(uiColor: .tertiarySystemFill)) }
        .accessibilityHidden(true)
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
