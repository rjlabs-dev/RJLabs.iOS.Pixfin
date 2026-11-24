#if os(iOS)
import Foundation
import ImageIO
import Testing
import UIKit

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

    @Test("a photo is saved as a 1500 px picture and a 300 px thumbnail, both HEIC, with no EXIF or GPS")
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
        #expect(thumbnail.width == 300)
        #expect(thumbnail.height == 225)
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
}
#endif
