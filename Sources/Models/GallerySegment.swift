import Foundation

/// What the Gallery tab is showing: the species collection (`collection`, the default) or every
/// tank's memories (`memories`), switched by the segmented control in its navigation bar.
///
/// The `String` raw values are the persisted value of the device-local `gallerySegment` key and
/// the `segment` property of `gallery_segment_selected`, so, like a species id, they must never
/// be renamed once shipped.
public enum GallerySegment: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {

    /// The species collection grid, its progress header and the rosters behind it.
    case collection
    /// Every tank that kept a memory, newest first, each with its memories in stage order.
    case memories

    public var id: String { rawValue }
}
