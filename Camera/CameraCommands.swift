import SwiftUI

struct FocusedCameraActions {
    let selectPhotoMode: () -> Void
    let selectVideoMode: () -> Void
    let captureOrStop: () -> Void
    let switchCamera: () -> Void
    let showLastCapture: () -> Void
    let availability: CameraCommandAvailability
}

struct FocusedCameraActionsKey: FocusedValueKey {
    typealias Value = FocusedCameraActions
}

extension FocusedValues {
    var cameraActions: FocusedCameraActions? {
        get { self[FocusedCameraActionsKey.self] }
        set { self[FocusedCameraActionsKey.self] = newValue }
    }
}

struct CameraCommands: Commands {
    @FocusedValue(\.cameraActions) private var cameraActions

    var body: some Commands {
        CommandMenu("Camera") {
            Button("Photo Mode") {
                cameraActions?.selectPhotoMode()
            }
            .keyboardShortcut("1", modifiers: .command)
            .disabled(!(cameraActions?.availability.canChangeMode ?? false))

            Button("Video Mode") {
                cameraActions?.selectVideoMode()
            }
            .keyboardShortcut("2", modifiers: .command)
            .disabled(!(cameraActions?.availability.canChangeMode ?? false))

            Divider()

            Button("Capture or Stop Recording") {
                cameraActions?.captureOrStop()
            }
            .keyboardShortcut(.space, modifiers: [])
            .disabled(!(cameraActions?.availability.canCapture ?? false))

            Button("Switch Camera") {
                cameraActions?.switchCamera()
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(!(cameraActions?.availability.canSwitchCamera ?? false))

            Button("Show Last Capture") {
                cameraActions?.showLastCapture()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(!(cameraActions?.availability.canShowLastCapture ?? false))
        }
    }
}
