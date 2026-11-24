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
    /// No file is kept under that id.
    case notFound
}

/// Keeps the photos of the tank's memories (`TankMemory.photoID`) as files in the App Group
/// container, under `Memories/`: `<photoID>.heic`, scaled to about 1500 px on its long side, and
/// `<photoID>-thumb.heic`, about 300 px. Both are encoded from the pixels alone, so nothing the
/// camera recorded about the picture (EXIF, GPS, the device) is written with them.
///
/// Every call does file work, so features call it from `.run` effects.
public protocol MemoryPhotoRepository: Sendable {
    /// Scales, encodes and writes `photo` under `id`, the full-size picture and its thumbnail.
    func save(_ photo: CapturedPhoto, id: UUID) async throws
    /// The thumbnail's HEIC data.
    func loadThumbnail(id: UUID) async throws -> Data
    /// The full-size picture's HEIC data.
    func loadPhoto(id: UUID) async throws -> Data
}

extension MemoryPhotoRepository {
    /// The long side the full-size picture is scaled to, in pixels.
    public static var photoLongSide: CGFloat { 1500 }
    /// The long side of the thumbnail, in pixels.
    public static var thumbnailLongSide: CGFloat { 300 }
}

/// Where the photo files live, by id. Shared by the live repository and anyone who needs to
/// clear the folder (UI test runs).
public enum MemoryPhotoFiles {

    public static var directory: URL {
        AppGroup.containerURL.appending(path: "Memories", directoryHint: .isDirectory)
    }

    public static func photoURL(id: UUID, in directory: URL = directory) -> URL {
        directory.appending(path: "\(id.uuidString).heic")
    }

    public static func thumbnailURL(id: UUID, in directory: URL = directory) -> URL {
        directory.appending(path: "\(id.uuidString)-thumb.heic")
    }
}

#if os(iOS)
import ImageIO
import UniformTypeIdentifiers

public struct MemoryPhotoRepositoryImpl: MemoryPhotoRepository {

    /// `nil` reads `MemoryPhotoFiles.directory` on every call, so a UI test run's own container
    /// is picked up; tests pass a folder of their own.
    private let directoryOverride: URL?

    public init(directory: URL? = nil) {
        self.directoryOverride = directory
    }

    private var directory: URL { directoryOverride ?? MemoryPhotoFiles.directory }

    public func save(_ photo: CapturedPhoto, id: UUID) async throws {
        let directory = self.directory
        // Off the main actor: scaling and HEIC encoding a 12 MP picture takes long enough to
        // drop frames.
        try await Task.detached(priority: .userInitiated) {
            let full = try MemoryPhotoEncoder.heic(photo.image, longSide: Self.photoLongSide, quality: 0.8)
            let thumbnail = try MemoryPhotoEncoder.heic(photo.image, longSide: Self.thumbnailLongSide, quality: 0.7)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let photoURL = MemoryPhotoFiles.photoURL(id: id, in: directory)
            let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            try full.write(to: photoURL, options: options)
            do {
                try thumbnail.write(to: MemoryPhotoFiles.thumbnailURL(id: id, in: directory), options: options)
            } catch {
                // Half a photo is no photo: the memory is not filed, so take back the file this
                // call just wrote rather than leave it behind with nothing pointing at it.
                try? FileManager.default.removeItem(at: photoURL)
                throw error
            }
        }.value
    }

    public func loadThumbnail(id: UUID) async throws -> Data {
        try await read(MemoryPhotoFiles.thumbnailURL(id: id, in: directory))
    }

    public func loadPhoto(id: UUID) async throws -> Data {
        try await read(MemoryPhotoFiles.photoURL(id: id, in: directory))
    }

    private func read(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
                throw MemoryPhotoError.notFound
            }
            return try Data(contentsOf: url)
        }.value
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
    public init(directory: URL? = nil) {}
    public func save(_ photo: CapturedPhoto, id: UUID) async throws { throw MemoryPhotoError.encodingFailed }
    public func loadThumbnail(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
    public func loadPhoto(id: UUID) async throws -> Data { throw MemoryPhotoError.notFound }
}

#endif

/// Keeps photos in memory, as PNG data, for previews and as the dependency's test value. A
/// fresh one per test, so nothing one test saves is seen by another.
public final class InMemoryMemoryPhotoRepository: MemoryPhotoRepository, @unchecked Sendable {

    private let lock = NSLock()
    private var photos: [UUID: Data] = [:]

    public init() {}

    /// The ids saved so far, in no order.
    public var savedIDs: Set<UUID> {
        lock.withLock { Set(photos.keys) }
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
        public static let liveValue: any MemoryPhotoRepository & Sendable = MemoryPhotoRepositoryImpl()
        public static var previewValue: any MemoryPhotoRepository & Sendable { InMemoryMemoryPhotoRepository() }
        public static var testValue: any MemoryPhotoRepository & Sendable { InMemoryMemoryPhotoRepository() }
    }
}
