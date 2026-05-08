import Dependencies
import Foundation
import Models
import Sharing

public protocol GalleryRepository: Sendable {
    /// Returns the user's lifetime gallery, sorted newest-matured first.
    func records() async -> [GalleryRecord]
}

/// Live `GalleryRepository` backed by the `@Shared(.galleryRecords)` slice.
///
/// This implementation is read-only on purpose: the gallery itself is a
/// pure view of the archived-tank list. Tank's archive flow (when it ships)
/// is the only writer — it'll mutate the same `@Shared` slice via
/// `state.$galleryRecords.withLock { $0.append(...) }` from inside its own
/// reducer, never through this repository. Keeping the protocol read-only
/// also fits the no-destructive-actions rule: there's no `delete(id:)` — a
/// matured creature stays in the gallery permanently.
public struct GalleryRepositoryImpl: GalleryRepository, Sendable {

    @Shared(.galleryRecords) private var galleryRecords: [GalleryRecord]

    public init() {}

    public func records() async -> [GalleryRecord] {
        galleryRecords.sorted { $0.completedAt > $1.completedAt }
    }
}

extension DependencyValues {

    public var galleryRepository: any GalleryRepository & Sendable {
        get { self[GalleryRepositoryKey.self] }
        set { self[GalleryRepositoryKey.self] = newValue }
    }

    public enum GalleryRepositoryKey: DependencyKey {
        public static let liveValue: any GalleryRepository & Sendable = GalleryRepositoryImpl()
    }
}
