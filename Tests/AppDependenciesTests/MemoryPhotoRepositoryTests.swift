#if os(iOS)
import Foundation
import ImageIO
import Testing
import UIKit
import ConcurrencyExtras

@testable import AppDependencies

/// The live repository against a folder of the test's own: two HEIC files per photo, at the
/// sizes the spec sets, carrying nothing the camera recorded about the picture.
struct MemoryPhotoRepositoryTests {

    static func photo(width: CGFloat, height: CGFloat) -> CapturedPhoto {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return CapturedPhoto(image: image)
    }

    static func pixelSize(_ data: Data) throws -> (width: Int, height: Int, properties: [CFString: Any]) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height, properties)
    }

    @Test("a photo is saved as a 1500 px picture and a 600 px thumbnail, both HEIC, with no EXIF or GPS")
    func savesBothSizesWithoutMetadata() async throws {
        let directory = URL.temporaryDirectory.appending(path: "memories-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = MemoryPhotoRepositoryImpl(directory: directory)
        let id = UUID()

        try await repository.save(Self.photo(width: 4000, height: 3000), id: id)

        #expect(FileManager.default.fileExists(atPath: MemoryPhotoFiles.photoURL(id: id, in: directory).path()))
        #expect(FileManager.default.fileExists(atPath: MemoryPhotoFiles.thumbnailURL(id: id, in: directory).path()))

        let full = try Self.pixelSize(try await repository.loadPhoto(id: id))
        #expect(full.width == 1500)
        #expect(full.height == 1125)
        #expect(full.properties[kCGImagePropertyExifDictionary] == nil)
        #expect(full.properties[kCGImagePropertyGPSDictionary] == nil)

        let thumbnail = try Self.pixelSize(try await repository.loadThumbnail(id: id))
        #expect(thumbnail.width == 600)
        #expect(thumbnail.height == 450)
        #expect(thumbnail.properties[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test("a picture smaller than the cap is never scaled up")
    func neverUpscales() async throws {
        let directory = URL.temporaryDirectory.appending(path: "memories-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = MemoryPhotoRepositoryImpl(directory: directory)
        let id = UUID()

        try await repository.save(Self.photo(width: 800, height: 600), id: id)

        let full = try Self.pixelSize(try await repository.loadPhoto(id: id))
        #expect(full.width == 800)
        #expect(full.height == 600)
    }

    @Test("an id with nothing saved under it is not found")
    func missingPhotoIsNotFound() async {
        let repository = MemoryPhotoRepositoryImpl(directory: URL.temporaryDirectory.appending(path: "memories-\(UUID().uuidString)"))
        await #expect(throws: MemoryPhotoError.notFound) {
            _ = try await repository.loadPhoto(id: UUID())
        }
    }

    // MARK: - iCloud

    /// Two folders of the test's own, the kept one and the cache, removed when it ends.
    struct Folders {
        let directory = URL.temporaryDirectory.appending(path: "memories-\(UUID().uuidString)")
        let cache = URL.temporaryDirectory.appending(path: "memories-cache-\(UUID().uuidString)")

        func repository(_ cloud: FakeMemoryPhotoCloud) -> MemoryPhotoRepositoryImpl {
            MemoryPhotoRepositoryImpl(directory: directory, cacheDirectory: cache, cloud: cloud, uploadsWhenSaved: false)
        }

        func exists(_ url: URL) -> Bool {
            FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        }

        func remove() {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: cache)
        }
    }

    @Test("once iCloud has a photo, its full size moves to the cache and the thumbnail stays")
    func uploadedPhotoMovesToTheCache() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: false)
        let repository = folders.repository(cloud)
        let id = UUID()
        try await repository.save(Self.photo(width: 2000, height: 1500), id: id)
        let saved = try await repository.loadPhoto(id: id)

        cloud.available.setValue(true)
        await repository.sync(keeping: [id])

        #expect(cloud.uploaded.value.keys.contains(id))
        #expect(!folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.directory)))
        #expect(folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.cache)))
        #expect(folders.exists(MemoryPhotoFiles.thumbnailURL(id: id, in: folders.directory)))
        // Still read from the device while the cache holds it.
        #expect(try await repository.loadPhoto(id: id) == saved)
        #expect(cloud.downloads.value == [])
    }

    @Test("without iCloud, a photo stays whole on the device")
    func noICloudKeepsBothFiles() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: false)
        let repository = folders.repository(cloud)
        let id = UUID()
        try await repository.save(Self.photo(width: 2000, height: 1500), id: id)

        await repository.sync(keeping: [id])

        #expect(cloud.uploaded.value.isEmpty)
        #expect(folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.directory)))
        #expect(folders.exists(MemoryPhotoFiles.thumbnailURL(id: id, in: folders.directory)))
    }

    @Test("an upload iCloud refuses leaves the photo on the device, for the next launch")
    func failedUploadKeepsThePhoto() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: false)
        let repository = folders.repository(cloud)
        let id = UUID()
        try await repository.save(Self.photo(width: 2000, height: 1500), id: id)

        cloud.available.setValue(true)
        cloud.refusesUploads.setValue(true)
        await repository.sync(keeping: [id])

        #expect(folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.directory)))
        #expect(!folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.cache)))
    }

    @Test("a launch only uploads the photos a memory points at")
    func syncSkipsUnreferencedFiles() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: false)
        let repository = folders.repository(cloud)
        let kept = UUID()
        let stray = UUID()
        try await repository.save(Self.photo(width: 800, height: 600), id: kept)
        try await repository.save(Self.photo(width: 800, height: 600), id: stray)

        cloud.available.setValue(true)
        await repository.sync(keeping: [kept])

        #expect(Set(cloud.uploaded.value.keys) == [kept])
        // Not uploaded, and never deleted by a sync either.
        #expect(folders.exists(MemoryPhotoFiles.photoURL(id: stray, in: folders.directory)))
    }

    @Test("a full-size photo only iCloud has is read back into the cache")
    func photoOnlyInICloudIsDownloadedToTheCache() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let id = UUID()
        let cloud = FakeMemoryPhotoCloud(available: true)
        cloud.uploaded.setValue([id: [.photo: Data([1, 2, 3]), .thumbnail: Data([4])]])
        let repository = folders.repository(cloud)

        #expect(try await repository.loadPhoto(id: id) == Data([1, 2, 3]))
        #expect(folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.cache)))
        #expect(!folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.directory)))

        // The second time it comes from the cache.
        #expect(try await repository.loadPhoto(id: id) == Data([1, 2, 3]))
        #expect(cloud.downloads.value == [.photo])
    }

    @Test("a thumbnail only iCloud has (a restored memory) is downloaded and kept")
    func restoredThumbnailIsKept() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let id = UUID()
        let cloud = FakeMemoryPhotoCloud(available: true)
        cloud.uploaded.setValue([id: [.photo: Data([1, 2, 3]), .thumbnail: Data([4])]])
        let repository = folders.repository(cloud)

        #expect(try await repository.loadThumbnail(id: id) == Data([4]))
        #expect(folders.exists(MemoryPhotoFiles.thumbnailURL(id: id, in: folders.directory)))
        // Only the thumbnail came down.
        #expect(cloud.downloads.value == [.thumbnail])
    }

    @Test("a photo only iCloud has, with iCloud out of reach, needs a connection")
    func unreachableICloudNeedsConnection() async {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: true)
        cloud.unreachable.setValue(true)
        let repository = folders.repository(cloud)

        await #expect(throws: MemoryPhotoError.needsConnection) {
            _ = try await repository.loadPhoto(id: UUID())
        }
    }

    @Test("a replaced photo's files go, here and in iCloud")
    func removeTakesTheFilesBack() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let cloud = FakeMemoryPhotoCloud(available: false)
        let repository = folders.repository(cloud)
        let id = UUID()
        try await repository.save(Self.photo(width: 800, height: 600), id: id)
        cloud.available.setValue(true)
        await repository.sync(keeping: [id])

        await repository.remove(id: id)

        #expect(cloud.uploaded.value[id] == nil)
        #expect(!folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.directory)))
        #expect(!folders.exists(MemoryPhotoFiles.photoURL(id: id, in: folders.cache)))
        #expect(!folders.exists(MemoryPhotoFiles.thumbnailURL(id: id, in: folders.directory)))
        #expect(!folders.exists(MemoryPhotoFiles.pendingDeletesURL(in: folders.directory)))
    }

    @Test("a delete iCloud could not take is sent again at the next launch")
    func pendingDeleteIsRetried() async throws {
        let folders = Folders()
        defer { folders.remove() }
        let id = UUID()
        let cloud = FakeMemoryPhotoCloud(available: false)
        cloud.uploaded.setValue([id: [.photo: Data([1]), .thumbnail: Data([2])]])
        let repository = folders.repository(cloud)

        await repository.remove(id: id)
        #expect(cloud.uploaded.value[id] != nil)
        #expect(folders.exists(MemoryPhotoFiles.pendingDeletesURL(in: folders.directory)))

        cloud.available.setValue(true)
        // A fresh repository over the same folders, as after a relaunch.
        await folders.repository(cloud).sync(keeping: [])

        #expect(cloud.uploaded.value[id] == nil)
        #expect(!folders.exists(MemoryPhotoFiles.pendingDeletesURL(in: folders.directory)))
    }
}

/// iCloud in memory: the files it holds by photo id, whether an account is signed in, and
/// switches for a refused upload and an unreachable network.
final class FakeMemoryPhotoCloud: MemoryPhotoCloud {
    let available: LockIsolated<Bool>
    let refusesUploads = LockIsolated(false)
    let unreachable = LockIsolated(false)
    let uploaded = LockIsolated<[UUID: [MemoryPhotoAsset: Data]]>([:])
    let downloads = LockIsolated<[MemoryPhotoAsset]>([])

    init(available: Bool) {
        self.available = LockIsolated(available)
    }

    func isAvailable() async -> Bool { available.value }

    func upload(id: UUID, photo: URL, thumbnail: URL) async -> Bool {
        guard available.value, !refusesUploads.value,
              let photoData = try? Data(contentsOf: photo),
              let thumbnailData = try? Data(contentsOf: thumbnail)
        else { return false }
        uploaded.withValue { $0[id] = [.photo: photoData, .thumbnail: thumbnailData] }
        return true
    }

    func delete(id: UUID) async -> Bool {
        guard available.value else { return false }
        uploaded.withValue { $0[id] = nil }
        return true
    }

    func download(_ asset: MemoryPhotoAsset, id: UUID) async throws -> Data? {
        if unreachable.value { throw URLError(.notConnectedToInternet) }
        downloads.withValue { $0.append(asset) }
        return uploaded.value[id]?[asset]
    }
}
#endif
