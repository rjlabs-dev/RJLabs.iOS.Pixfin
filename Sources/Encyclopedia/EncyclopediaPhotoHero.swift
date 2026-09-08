import SharedUI
import SwiftUI
import UIKit

/// The real-world photograph at the top of an encyclopedia entry, in the two
/// shapes the two size classes want.
///
/// Extracted from `SpeciesDetailContent` so the morph entry heads itself the
/// same way the species entry does. A morph page one level down that framed its
/// photograph differently would read as a different kind of screen, which is
/// the opposite of what the push is for - and the sizing below is delicate
/// enough that a second copy of it would drift.
///
/// The **placeholder is the caller's**, because the two entries fall back to
/// different things: a species with no photograph falls back to its SF Symbol,
/// while a morph falls back to its own terminal-stage sprite (which always
/// exists, since the morph is gated on its art). Only the photograph's own
/// treatment is shared.
///
/// **A compact width bleeds**, which is the phone idiom this screen was built
/// around: the photo runs edge to edge and keeps square corners, because a
/// rounded corner cut off by the screen edge reads as a mistake. Nothing is
/// enlarged there - the widest compact canvas is around 678 pt, and even at
/// scale 2 that is 1356 px against a 1448 px photograph.
///
/// **A regular width does not bleed, because it cannot do so honestly.** A
/// 13-inch iPad in landscape asks for 2752 px and enlarged the photograph
/// 1.90x, and a 4:3 photo at that width fills the whole viewport, leaving the
/// entry's name below the fold on the screen whose job is to name it. So it
/// drops the negative inset, sits inside the text column, is capped at its own
/// resolution on top of that, and takes the same corner radius as the
/// placeholder tile - once it is a plate rather than a bleed, square corners
/// read as unstyled.
///
/// Insetting to the *column* and not only to the cap is what keeps the two
/// states clean. Capping alone lands the photo 724 pt inside a 744 pt iPad
/// mini, leaving a 10 pt sliver of background either side that reads as a
/// misalignment; sharing the column's edges reads as a decision. The cap still
/// does the work wherever the column is the wider of the two, which is every
/// iPad canvas past about 764 pt.
struct EncyclopediaPhotoHero: View {

    let photo: UIImage

    /// The horizontal padding the enclosing content applies, cancelled by an
    /// equal negative inset so a compact-width photo bleeds to both screen
    /// edges. Passed in rather than hardcoded so the two entries cannot drift
    /// apart from their own containers.
    let contentPadding: CGFloat

    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if horizontalSizeClass == .regular {
            photoAtOwnResolution
                // Clipped before the centring frame, so the corners are the
                // photo's own and not the column's.
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .frame(maxWidth: .infinity)
        } else {
            photoAtOwnResolution
                .frame(maxWidth: .infinity)
                .padding(.horizontal, -contentPadding)
        }
    }

    /// The photograph, never drawn wider than it has pixels for.
    ///
    /// The cap sits after the aspect fit so it narrows the proposal the fit
    /// resolves against, and it is a `maxWidth` rather than a `width` so a
    /// canvas narrower than the photograph is left alone. Coalesced to
    /// `.infinity` rather than passed through as nil, because a frame with every
    /// size characteristic absent is documented to trap.
    private var photoAtOwnResolution: some View {
        Image(uiImage: photo)
            .resizable()
            // A named ratio rather than a bare `scaledToFit`, which is the same
            // modifier with the ratio left for the child's ideal size to supply.
            // Stating it means the height resolves from the width without the
            // parent having to propose one. Read off the image rather than
            // hardcoded: every encyclopedia photo is 4:3 today, and one that
            // isn't still resolves.
            //
            // This is NOT the fix for the `Failed to create 1290x0 image slot`
            // CoreAnimation warning seen around this screen - it was tried as
            // one and changed neither the count nor the geometry.
            //
            // What is known, and deliberately no more than that. It is
            // INTERMITTENT: one device log fired it three times across five
            // pushes of this entry, the next five times across six. And it does
            // not follow the route - the second log warned on an entry pushed
            // from the encyclopedia catalog and stayed silent on another pushed
            // the same way, which is what disproved the tidy rule the first log
            // suggested. One further datum survives both: the warning reports
            // `alpha=1` and every encyclopedia photo is an alpha-less JPEG, so
            // the zero-height layer is unlikely to be the hero itself.
            //
            // Two mechanisms have now been asserted here from a single log's
            // correlation and both were broken by the next one. Do not write a
            // third down until something reproduces on demand.
            //
            // Where to start if it ever matters: 1290 px is 430 pt at scale 3,
            // the full screen width, which only the negative inset above and
            // the `containerRelativeFrame` on the enclosing scroll view reach.
            // Dropping that inset for one run discriminates - `1170x0` would
            // mean it is in here after all - but it has to be run enough times
            // to beat the intermittency.
            .aspectRatio(
                photo.size.height > 0 ? photo.size.width / photo.size.height : 4.0 / 3.0,
                contentMode: .fit
            )
            .frame(
                maxWidth: CreatureArtSizing.naturalWidth(
                    of: photo,
                    displayScale: displayScale
                ) ?? .infinity
            )
    }
}

/// The rounded plate an entry falls back to when it has no photograph, so the
/// species' SF Symbol and the morph's sprite sit in the same shape.
struct EncyclopediaHeroPlate<Content: View>: View {

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(width: 160, height: 160)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.tertiary)
            }
    }
}
