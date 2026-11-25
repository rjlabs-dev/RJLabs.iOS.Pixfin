import Dependencies
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// A photo straight out of the camera, on its way to being a memory's two files.
///
/// `@unchecked Sendable` because `UIImage` is immutable once made and safe to read from any
/// thread; nothing here mutates it. Equal by the image's identity, which is all a reducer
/// needs to tell one capture from another.
public struct CapturedPhoto: Equatable, @unchecked Sendable {
    #if canImport(UIKit)
    public let image: UIImage

    public init(image: UIImage) {
        self.image = image
    }
    #endif
}

public enum MemoryPhotoError: Error, Equatable, Sendable {
    /// The picture could not be scaled or encoded as HEIC.
    case encodingFailed
    /// No file is kept under that id, here or in iCloud.
    case notFound
    /// The file is only in iCloud now, and iCloud could not be reached. Worth asking again
    /// later, unlike `notFound`.
    case needsConnection
}

/// Keeps the photos of the tank's memories (`TankMemory.photoID`).
///
/// Each photo is two HEIC files encoded from the pixels alone, so nothing the camera recorded
/// about the picture (EXIF, GPS, the device) is written with them: `<photoID>.heic`, about
/// 1500 px on its long side, and `<photoID>-thumb.heic`, about 600 px. Both are written to the
/// App Group container under `Memories/` and uploaded to the user's iCloud
/// (`MemoryPhotoCloud`). Once iCloud has them the full-size file moves to the container's
/// `Library/Caches/Memories/`, which iOS may empty when the device runs short, and is read
/// back from iCloud the next time someone opens it. The thumbnail always stays on the device,
/// so the cards draw offline. Without iCloud nothing moves, and the device keeps both.
///
/// Every call does file or network work, so features call it from `.run` effects.
public protocol MemoryPhotoRepository: Sendable {
    /// Scales, encodes and writes `photo` under `id`, the full-size picture and its thumbnail,
    /// then starts its upload without waiting for it.
    func save(_ photo: CapturedPhoto, id: UUID) async throws
    /// The thumbnail's HEIC data. One that is only in iCloud (a memory restored on this
    /// device) is downloaded and kept.
    func loadThumbnail(id: UUID) async throws -> Data
    /// The full-size picture's HEIC data, from the device when it has it, else from iCloud.
    /// Throws `MemoryPhotoError.needsConnection` when only iCloud has it and cannot be reached.
    func loadPhoto(id: UUID) async throws -> Data
    /// Takes back a photo no memory points at any more (today's memory replaced): its files
    /// here, and its copy in iCloud, now or at a later launch.
    func remove(id: UUID) async
    /// What a launch owes iCloud: uploads every photo in `photoIDs` that has not reached it
    /// yet, and the deletes `remove` could not send. Files are never deleted here.
    func sync(keeping photoIDs: Set<UUID>) async
}

extension MemoryPhotoRepository {
    /// The long side the full-size picture is scaled to, in pixels.
    public static var photoLongSide: CGFloat { 1500 }
    /// The long side of the thumbnail, in pixels: sharp on a card, and still a fair picture
    /// full screen while the full-size one is only in iCloud.
    public static var thumbnailLongSide: CGFloat { 600 }
}

/// Where the photo files live, by id. Shared by the live repository and anyone who needs to
/// clear the folders (UI test runs).
public enum MemoryPhotoFiles {

    /// The photos the device keeps: every thumbnail, and each full-size picture until iCloud
    /// has it.
    public static var directory: URL {
        AppGroup.containerURL.appending(path: "Memories", directoryHint: .isDirectory)
    }

    /// Full-size pictures iCloud already has: a cache iOS may empty when storage runs low.
    public static var cacheDirectory: URL {
        AppGroup.containerURL.appending(path: "Library/Caches/Memories", directoryHint: .isDirectory)
    }

    public static func photoURL(id: UUID, in directory: URL = directory) -> URL {
        directory.appending(path: "\(id.uuidString).heic")
    }

    public static func thumbnailURL(id: UUID, in directory: URL = directory) -> URL {
        directory.appending(path: "\(id.uuidString)-thumb.heic")
    }

    /// The ids whose iCloud copy still has to be deleted (`MemoryPhotoRepository.remove`).
    static func pendingDeletesURL(in directory: URL = directory) -> URL {
        directory.appending(path: "pending-deletes.json")
    }
}

/// What one repository has in flight, so two callers (a save and a launch) never upload or
/// move the same photo at once, and the ids still to delete from iCloud, kept in a file so a
/// relaunch sends them.
actor MemoryPhotoSyncLedger {

    private var uploading: Set<UUID> = []

    /// `false` when `id` is being uploaded already.
    func beginUpload(_ id: UUID) -> Bool {
        uploading.insert(id).inserted
    }

    func endUpload(_ id: UUID) {
        uploading.remove(id)
    }

    func pendingDeletes(in directory: URL) -> Set<UUID> {
        let url = MemoryPhotoFiles.pendingDeletesURL(in: directory)
        guard let data = try? Data(contentsOf: url),
              let ids = try? JSONDecoder().decode(Set<UUID>.self, from: data)
        else { return [] }
        return ids
    }

    func addPendingDelete(_ id: UUID, in directory: URL) {
        var ids = pendingDeletes(in: directory)
        guard ids.insert(id).inserted else { return }
        write(ids, in: directory)
    }

    func removePendingDelete(_ id: UUID, in directory: URL) {
        var ids = pendingDeletes(in: directory)
        guard ids.remove(id) != nil else { return }
        write(ids, in: directory)
    }

    private func write(_ ids: Set<UUID>, in directory: URL) {
        let url = MemoryPhotoFiles.pendingDeletesURL(in: directory)
        if ids.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard let data = try? JSONEncoder().encode(ids) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

#if os(iOS)
import ImageIO
import UniformTypeIdentifiers

public struct MemoryPhotoRepositoryImpl: MemoryPhotoRepository {

    /// `nil` reads `MemoryPhotoFiles` on every call, so a UI test run's own container is
    /// picked up; tests pass folders of their own.
    private let directoryOverride: URL?
    private let cacheDirectoryOverride: URL?
    private let cloud: any MemoryPhotoCloud
    private let uploadsWhenSaved: Bool
    private let ledger = MemoryPhotoSyncLedger()

    public init(
        directory: URL? = nil,
        cacheDirectory: URL? = nil,
        cloud: any MemoryPhotoCloud = NoopMemoryPhotoCloud()
    ) {
        self.init(directory: directory, cacheDirectory: cacheDirectory, cloud: cloud, uploadsWhenSaved: true)
    }

    /// `uploadsWhenSaved: false` leaves every upload to `sync`, so a test decides when one
    /// happens instead of racing the save's own.
    init(directory: URL?, cacheDirectory: URL?, cloud: any MemoryPhotoCloud, uploadsWhenSaved: Bool) {
        self.directoryOverride = directory
        self.cacheDirectoryOverride = cacheDirectory
        self.cloud = cloud
        self.uploadsWhenSaved = uploadsWhenSaved
    }

    private var directory: URL { directoryOverride ?? MemoryPhotoFiles.directory }
    private var cacheDirectory: URL { cacheDirectoryOverride ?? MemoryPhotoFiles.cacheDirectory }

    private static let writeOptions: Data.WritingOptions = [
        .atomic, .completeFileProtectionUntilFirstUserAuthentication,
    ]

    public func save(_ photo: CapturedPhoto, id: UUID) async throws {
        let directory = self.directory
        // Off the main actor: scaling and HEIC encoding a 12 MP picture takes long enough to
        // drop frames.
        try await Task.detached(priority: .userInitiated) {
            let full = try MemoryPhotoEncoder.heic(photo.image, longSide: Self.photoLongSide, quality: 0.8)
            let thumbnail = try MemoryPhotoEncoder.heic(photo.image, longSide: Self.thumbnailLongSide, quality: 0.7)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let photoURL = MemoryPhotoFiles.photoURL(id: id, in: directory)
            try full.write(to: photoURL, options: Self.writeOptions)
            do {
                try thumbnail.write(to: MemoryPhotoFiles.thumbnailURL(id: id, in: directory), options: Self.writeOptions)
            } catch {
                // Half a photo is no photo: the memory is not filed, so take back the file this
                // call just wrote rather than leave it behind with nothing pointing at it.
                try? FileManager.default.removeItem(at: photoURL)
                throw error
            }
        }.value
        // The memory is filed as soon as this returns; the upload is iCloud's pace, not the
        // reader's. One that does not land is sent again at the next launch.
        guard uploadsWhenSaved else { return }
        Task.detached(priority: .utility) { [self] in
            guard await self.cloud.isAvailable() else { return }
            await self.upload(id)
        }
    }

    public func loadThumbnail(id: UUID) async throws -> Data {
        let url = MemoryPhotoFiles.thumbnailURL(id: id, in: directory)
        if let data = await Self.read([url]) { return data }
        // A memory restored from iCloud on this device: its thumbnail is kept from now on.
        return try await download(.thumbnail, id: id, keepingAt: url)
    }

    public func loadPhoto(id: UUID) async throws -> Data {
        let cached = MemoryPhotoFiles.photoURL(id: id, in: cacheDirectory)
        // The cache second: an upload may move the file between the two reads.
        if let data = await Self.read([MemoryPhotoFiles.photoURL(id: id, in: directory), cached]) {
            return data
        }
        // Only in iCloud: read back into the cache, for the next time it is opened.
        return try await download(.photo, id: id, keepingAt: cached)
    }

    public func remove(id: UUID) async {
        let directory = self.directory
        // Noted before anything else, so a delete that cannot be sent now, or is cut short,
        // goes at a later launch.
        await ledger.addPendingDelete(id, in: directory)
        for url in [
            MemoryPhotoFiles.photoURL(id: id, in: directory),
            MemoryPhotoFiles.thumbnailURL(id: id, in: directory),
            MemoryPhotoFiles.photoURL(id: id, in: cacheDirectory),
        ] {
            try? FileManager.default.removeItem(at: url)
        }
        guard await cloud.isAvailable() else { return }
        if await cloud.delete(id: id) {
            await ledger.removePendingDelete(id, in: directory)
        }
    }

    public func sync(keeping photoIDs: Set<UUID>) async {
        guard await cloud.isAvailable() else { return }
        let directory = self.directory
        for id in await ledger.pendingDeletes(in: directory) {
            if await cloud.delete(id: id) {
                await ledger.removePendingDelete(id, in: directory)
            }
        }
        // A full-size file still in `Memories/` is one iCloud has not taken yet. Only the
        // ids a memory points at: a file left from a memory replaced before photos synced is
        // not worth the reader's iCloud space.
        for id in photoIDs.sorted(by: { $0.uuidString < $1.uuidString })
        where Self.exists(MemoryPhotoFiles.photoURL(id: id, in: directory)) {
            await upload(id)
        }
    }

    /// Uploads both files, then moves the full-size one to the cache. Skipped when the same
    /// photo is on its way up already.
    private func upload(_ id: UUID) async {
        guard await ledger.beginUpload(id) else { return }
        let directory = self.directory
        let cacheDirectory = self.cacheDirectory
        let photoURL = MemoryPhotoFiles.photoURL(id: id, in: directory)
        let thumbnailURL = MemoryPhotoFiles.thumbnailURL(id: id, in: directory)
        guard Self.exists(photoURL), Self.exists(thumbnailURL),
              await cloud.upload(id: id, photo: photoURL, thumbnail: thumbnailURL)
        else {
            await ledger.endUpload(id)
            return
        }
        // The photo was replaced while it was on its way up: take the copy back again.
        if await ledger.pendingDeletes(in: directory).contains(id) {
            if await cloud.delete(id: id) {
                await ledger.removePendingDelete(id, in: directory)
            }
            await ledger.endUpload(id)
            return
        }
        // iCloud has it: the device's copy becomes a cache iOS may clear.
        let cachedURL = MemoryPhotoFiles.photoURL(id: id, in: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        if Self.exists(cachedURL) {
            try? FileManager.default.removeItem(at: photoURL)
        } else {
            try? FileManager.default.moveItem(at: photoURL, to: cachedURL)
        }
        await ledger.endUpload(id)
    }

    private func download(_ asset: MemoryPhotoAsset, id: UUID, keepingAt url: URL) async throws -> Data {
        let data: Data?
        do {
            data = try await cloud.download(asset, id: id)
        } catch {
            throw MemoryPhotoError.needsConnection
        }
        guard let data else { throw MemoryPhotoError.notFound }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: url, options: Self.writeOptions)
        return data
    }

    /// The first of `urls` that can be read, off the main actor.
    private static func read(_ urls: [URL]) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            for url in urls {
                if let data = try? Data(contentsOf: url) { return data }
            }
            return nil
        }.value
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}

/// Scales a picture down and encodes it as HEIC from its pixels alone.
enum MemoryPhotoEncoder {

    static func heic(_ image: UIImage, longSide: CGFloat, quality: CGFloat) throws -> Data {
        guard let cgImage = scaled(image, longSide: longSide).cgImage else {
            throw MemoryPhotoError.encodingFailed
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.heic.identifier as CFString, 1, nil
        ) else { throw MemoryPhotoError.encodingFailed }
        // Only the compression quality: no properties dictionary from the source is passed, so
        // the file carries no EXIF, GPS or TIFF block. The orientation is baked into the pixels
        // by the redraw below, so the default "up" is the truth.
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw MemoryPhotoError.encodingFailed }
        return data as Data
    }

    /// Redrawn upright at no more than `longSide` pixels on its long side, never scaled up.
    /// Redrawing even when no scaling is needed is what bakes in the camera's orientation.
    static func scaled(_ image: UIImage, longSide: CGFloat) -> UIImage {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longest = max(pixelSize.width, pixelSize.height)
        guard longest > 0 else { return image }
        let factor = min(1, longSide / longest)
        let target = CGSize(width: (pixelSize.width * factor).rounded(), height: (pixelSize.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

#else

/// Non-iOS platforms compile this package but never take a memory.
public struct MemoryPhotoRepositoryImpl: MemoryPhotoRepository {
    public init(directory: URL? = nil, cacheDirectory: URL? = nil, cloud: any MemoryPhotoCloud = NoopMemoryPhotoCloud()) {}
    public func save(_ photo: CapturedPhoto, id: UUID) async throws { throw MemoryPhotoError.encodingFailed }
    public func loadThumbnail(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    public func loadPhoto(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    public func remove(id: UUID) async {}
    public func sync(keeping photoIDs: Set<UUID>) async {}
}

#endif

/// Keeps photos in memory, as PNG data, for previews and as the dependency's test value. A
/// fresh one per test, so nothing one test saves is seen by another.
public final class InMemoryMemoryPhotoRepository: MemoryPhotoRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var photos: [UUID: Data] = [:]
    private var removed: [UUID] = []
    private var synced: [Set<UUID>] = []

    public init() {}

    /// The ids saved so far, in no order.
    public var savedIDs: Set<UUID> {
        lock.withLock { Set(photos.keys) }
    }

    /// The ids `remove` was called with, in order.
    public var removedIDs: [UUID] {
        lock.withLock { removed }
    }

    /// The sets `sync` was called with, in order.
    public var syncs: [Set<UUID>] {
        lock.withLock { synced }
    }

    public func save(_ photo: CapturedPhoto, id: UUID) async throws {
        #if canImport(UIKit)
        let data = photo.image.pngData() ?? Data()
        #else
        let data = Data()
        #endif
        lock.withLock { photos[id] = data }
    }

    public func loadThumbnail(id: UUID) async throws -> Data {
        try load(id)
    }

    public func loadPhoto(id: UUID) async throws -> Data {
        try load(id)
    }

    public func remove(id: UUID) async {
        lock.withLock {
            photos[id] = nil
            removed.append(id)
        }
    }

    public func sync(keeping photoIDs: Set<UUID>) async {
        lock.withLock { synced.append(photoIDs) }
    }

    private func load(_ id: UUID) throws -> Data {
        guard let data = lock.withLock({ photos[id] }) else { throw MemoryPhotoError.notFound }
        return data
    }
}

extension DependencyValues {

    public var memoryPhotoRepository: any MemoryPhotoRepository & Sendable {
        get { self[MemoryPhotoRepositoryKey.self] }
        set { self[MemoryPhotoRepositoryKey.self] = newValue }
    }

    public enum MemoryPhotoRepositoryKey: DependencyKey {
        #if DEBUG
        // DEBUG never touches the network: no photo leaves the device, so each keeps both
        // its files where it was saved.
        public static let liveValue: any MemoryPhotoRepository & Sendable = MemoryPhotoRepositoryImpl()
        #else
        public static let liveValue: any MemoryPhotoRepository & Sendable = MemoryPhotoRepositoryImpl(
            cloud: CloudKitMemoryPhotoCloud()
        )
        #endif
        public static var previewValue: any MemoryPhotoRepository & Sendable { InMemoryMemoryPhotoRepository() }
        public static var testValue: any MemoryPhotoRepository & Sendable { InMemoryMemoryPhotoRepository() }
    }
}
