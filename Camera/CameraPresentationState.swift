nonisolated enum CameraActivity: Equatable {
    case starting, ready, switching, startingRecording, recording
    case saving(folderName: String)

    var presentation: CameraStatusPresentation {
        switch self {
        case .starting:
            return .init(message: "Starting camera…", systemImage: "camera.fill", allowsCapture: false)
        case .ready:
            return .init(message: nil, systemImage: nil, allowsCapture: true)
        case .switching:
            return .init(message: "Switching camera…", systemImage: "arrow.triangle.2.circlepath", allowsCapture: false)
        case .startingRecording:
            return .init(message: "Starting recording…", systemImage: "record.circle", allowsCapture: false)
        case .recording:
            return .init(message: "Recording", systemImage: "record.circle.fill", allowsCapture: true)
        case .saving(let folderName):
            return .init(message: "Saved to \(folderName)", systemImage: "checkmark.circle.fill", allowsCapture: true)
        }
    }
}

nonisolated struct CameraStatusPresentation: Equatable {
    let message: String?
    let systemImage: String?
    let allowsCapture: Bool
}

nonisolated struct CameraLifecycleState {
    private(set) var activity: CameraActivity = .starting
    private var latestSwitchID = 0

    mutating func sessionDidStart(isRunning: Bool) {
        activity = isRunning ? .ready : .starting
    }

    mutating func sessionDidStop() {
        activity = .starting
    }

    mutating func beginDeviceSwitch() -> Int {
        latestSwitchID += 1
        activity = .switching
        return latestSwitchID
    }

    mutating func completeDeviceSwitch(_ switchID: Int, sessionIsRunning: Bool) {
        guard switchID == latestSwitchID else { return }
        activity = sessionIsRunning ? .ready : .starting
    }
}

nonisolated struct CameraCommandAvailability: Equatable {
    let canChangeMode: Bool
    let canCapture: Bool
    let canSwitchCamera: Bool
    let canShowLastCapture: Bool

    init(
        canChangeMode: Bool,
        canCapture: Bool,
        canSwitchCamera: Bool,
        canShowLastCapture: Bool
    ) {
        self.canChangeMode = canChangeMode
        self.canCapture = canCapture
        self.canSwitchCamera = canSwitchCamera
        self.canShowLastCapture = canShowLastCapture
    }

    init(
        activity: CameraActivity,
        isRecording: Bool,
        cameraCount: Int,
        hasLastCapture: Bool,
        isCapturingPhoto: Bool,
        isTimerCountingDown: Bool,
        isSessionOperational: Bool
    ) {
        let busy = activity == .starting || activity == .switching || activity == .startingRecording
        let cameraOperational = isSessionOperational && cameraCount > 0
        let canCancelCurrentAction = isRecording || isTimerCountingDown
        canChangeMode = cameraOperational && !busy && !isRecording
            && !isCapturingPhoto && !isTimerCountingDown
        canCapture = canCancelCurrentAction
            || (cameraOperational && !busy && !isCapturingPhoto)
        canSwitchCamera = cameraOperational && !busy && !isRecording && cameraCount > 1
            && !isCapturingPhoto && !isTimerCountingDown
        canShowLastCapture = hasLastCapture
    }
}
