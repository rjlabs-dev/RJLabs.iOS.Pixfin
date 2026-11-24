import Dependencies
import Foundation
#if os(iOS)
import AVFoundation
import UIKit
#endif

/// Whether the camera can take a memory's photo.
public enum CameraAccess: Equatable, Sendable {
    /// The camera is there and Pixfin may use it.
    case granted
    /// The reader refused camera access, now or before, or it is restricted: only iOS Settings
    /// can change that.
    case denied
    /// No camera to use (the simulator, a device without one): nothing the reader can change.
    case unavailable
}

/// Asks for the camera, for the tank's memories. The system prompt is shown only while access
/// has never been answered; after that this reports the answer already given.
public protocol CameraAccessService: Sendable {
    func requestAccess() async -> CameraAccess
}

#if os(iOS)
public struct CameraAccessServiceImpl: CameraAccessService {

    public init() {}

    public func requestAccess() async -> CameraAccess {
        let hasCamera = await MainActor.run { UIImagePickerController.isSourceTypeAvailable(.camera) }
        guard hasCamera else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .granted
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }
}
#else
/// Non-iOS platforms compile this package but have no camera to offer.
public struct CameraAccessServiceImpl: CameraAccessService {
    public init() {}
    public func requestAccess() async -> CameraAccess { .unavailable }
}
#endif

extension DependencyValues {

    public var cameraAccessService: any CameraAccessService & Sendable {
        get { self[CameraAccessServiceKey.self] }
        set { self[CameraAccessServiceKey.self] = newValue }
    }

    public enum CameraAccessServiceKey: DependencyKey {
        /// A DEBUG build in the simulator, which has no camera, is granted one: the memory flow
        /// then shows its stand-in camera (a drawn picture), so a memory, which always has a
        /// photo, can still be made without a device.
        public static let liveValue: any CameraAccessService & Sendable = {
            #if DEBUG && targetEnvironment(simulator)
            FixedCameraAccessService(.granted)
            #else
            CameraAccessServiceImpl()
            #endif
        }()
        /// Previews have no camera to present.
        public static let previewValue: any CameraAccessService & Sendable = FixedCameraAccessService(.unavailable)
    }
}

/// Answers every request with the same access: previews, and tests that need an answer.
public struct FixedCameraAccessService: CameraAccessService {
    public let access: CameraAccess
    public init(_ access: CameraAccess) { self.access = access }
    public func requestAccess() async -> CameraAccess { access }
}
