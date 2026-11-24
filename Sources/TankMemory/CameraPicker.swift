#if os(iOS)
import AppDependencies
import SwiftUI
import UIKit

/// The system camera (`UIImagePickerController`, camera source), which brings its own shutter,
/// Retake and Use Photo. Use Photo hands back the picture; Cancel hands back nothing. Editing is
/// off: the picture is kept as it was taken.
struct CameraPicker: UIViewControllerRepresentable {

    let onCapture: @MainActor (CapturedPhoto) -> Void
    let onCancel: @MainActor () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {
        context.coordinator.onCapture = onCapture
        context.coordinator.onCancel = onCancel
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    // Deliberately NOT `@MainActor`: the picker delegate's requirements are `nonisolated`, and a
    // main-actor class (its inferred `@objc` witnesses included) cannot satisfy them. The class
    // is `@unchecked Sendable` instead - sound because UIKit creates it and calls it on the main
    // thread only, which `MainActor.assumeIsolated` asserts on every callback.
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate,
        @unchecked Sendable {

        var onCapture: @MainActor (CapturedPhoto) -> Void
        var onCancel: @MainActor () -> Void

        init(onCapture: @escaping @MainActor (CapturedPhoto) -> Void, onCancel: @escaping @MainActor () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.originalImage] as? UIImage
            MainActor.assumeIsolated {
                if let image {
                    onCapture(CapturedPhoto(image: image))
                } else {
                    onCancel()
                }
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            MainActor.assumeIsolated {
                onCancel()
            }
        }
    }
}
#endif
