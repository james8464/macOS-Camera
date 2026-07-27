import Foundation
import Combine
@preconcurrency import AVFoundation

enum CameraMode: String, CaseIterable, Identifiable, Sendable {
    case photo
    case video

    var id: String { rawValue }

    var title: String {
        switch self {
        case .photo: return "PHOTO"
        case .video: return "VIDEO"
        }
    }
}

nonisolated struct SystemCameraEffects: Equatable, Sendable {
    var portraitSupported = false
    var portraitActive = false
    var studioLightSupported = false
    var studioLightActive = false
    var centerStageSupported = false
    var centerStageActive = false
    var edgeLightSupported = false
    var edgeLightActive = false

    var hasSupportedEffects: Bool {
        portraitSupported || studioLightSupported || centerStageSupported || edgeLightSupported
    }
}

@MainActor
final class CameraManager: NSObject, ObservableObject {
    private static var systemEffectsObservationContext = 0

    @Published var isSessionRunning = false
    @Published var isRecording = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var availableVideoDevices: [AVCaptureDevice] = []
    @Published var selectedDeviceUniqueID: String?
    @Published var errorMessage: String?
    @Published var isTimerCountingDown = false
    @Published var timerCount = 0
    @Published var isCameraUnavailable = false
    @Published var isPermissionDenied = false
    @Published var lastCaptureURL: URL?
    @Published var showShutterFlash = false
    @Published var isCapturingPhoto = false
    @Published var isStartingRecording = false
    @Published private(set) var systemEffects = SystemCameraEffects()

    let availableModes: [CameraMode] = CameraMode.allCases
    nonisolated let session = AVCaptureSession()

    nonisolated(unsafe) private var videoDeviceInput: AVCaptureDeviceInput?
    nonisolated(unsafe) private var audioDeviceInput: AVCaptureDeviceInput?
    nonisolated(unsafe) private let photoOutput = AVCapturePhotoOutput()
    nonisolated(unsafe) private let movieOutput = AVCaptureMovieFileOutput()
    nonisolated private let sessionQueue = DispatchQueue(label: "camera.session.queue")

    nonisolated(unsafe) private var photoCaptureDelegates: [Int64: InMemoryPhotoCaptureDelegate] = [:]
    nonisolated(unsafe) private var photoCaptureDelegateSequenceID: Int64 = 0
    private var recordingTimer: Timer?
    private var recordingStartedAt: Date?
    private var hasAudioAccess = false
    private var hasObserversRegistered = false
    private var hasSystemEffectObservers = false
    private var timerCancelled = false
    private var isAttemptingRecovery = false
    private var activeSecurityScopedURL: URL?
    private var shouldApplySettingsAfterCapture = false
    private var recordingStartGeneration = 0
    private var recordingFinishContinuations: [CheckedContinuation<Void, Never>] = []

    deinit {
        recordingTimer?.invalidate()
        removeObserversSync()
        MainActor.assumeIsolated {
            removeSystemEffectObservers()
        }
        if let url = activeSecurityScopedURL {
            url.stopAccessingSecurityScopedResource()
        }
    }

    nonisolated private func removeObserversSync() {
        NotificationCenter.default.removeObserver(self)
    }

    private func removeSystemEffectObservers() {
        guard hasSystemEffectObservers else { return }
        AVCaptureDevice.self.removeObserver(
            self,
            forKeyPath: "portraitEffectEnabled",
            context: &Self.systemEffectsObservationContext
        )
        AVCaptureDevice.self.removeObserver(
            self,
            forKeyPath: "centerStageEnabled",
            context: &Self.systemEffectsObservationContext
        )
        if #available(macOS 13.0, *) {
            AVCaptureDevice.self.removeObserver(
                self,
                forKeyPath: "studioLightEnabled",
                context: &Self.systemEffectsObservationContext
            )
        }
        if #available(macOS 26.2, *) {
            AVCaptureDevice.self.removeObserver(
                self,
                forKeyPath: "edgeLightEnabled",
                context: &Self.systemEffectsObservationContext
            )
        }
    }

    // MARK: - Permissions

    static func requestAccess(for mediaType: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: mediaType) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: mediaType) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    // MARK: - Session

    func start() async {
        let cameraGranted = await Self.requestAccess(for: .video)
        guard cameraGranted else {
            isPermissionDenied = true
            errorMessage = "Camera access is off. Turn it on in System Settings → Privacy & Security → Camera, then try again."
            return
        }

        registerObservers()
        let resolution = AppSettings.videoResolution
        let frameRate = AppSettings.videoFrameRate
        let format = AppSettings.videoFormat

        await withCheckedContinuation { continuation in
            sessionQueue.async {
                let configured = self.configureSession(
                    resolution: resolution,
                    frameRate: frameRate,
                    format: format
                )
                if configured {
                    self.session.startRunning()
                }
                DispatchQueue.main.async {
                    self.isSessionRunning = self.session.isRunning
                    self.isCameraUnavailable = !self.session.isRunning
                    self.isPermissionDenied = false
                    self.refreshAvailableDevices()
                    if !configured {
                        self.isCameraUnavailable = true
                    } else if self.isCameraUnavailable {
                        self.errorMessage = "Camera couldn't find a camera. Connect one, then try again."
                    }
                    continuation.resume()
                }
            }
        }
    }

    func stop() async {
        await stopRecording()

        await withCheckedContinuation { continuation in
            sessionQueue.async {
                if self.session.isRunning {
                    self.session.stopRunning()
                }
                DispatchQueue.main.async {
                    self.isSessionRunning = self.session.isRunning
                    self.isCameraUnavailable = true
                    continuation.resume()
                }
            }
        }
    }

    func restart() async {
        await stop()
        await start()
    }

    // MARK: - Devices

    func refreshAvailableDevices() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )

        let sorted = discovery.devices.sorted { lhs, rhs in
            func rank(_ device: AVCaptureDevice) -> Int {
                switch device.deviceType {
                case .builtInWideAngleCamera where device.position == .front: return 0
                case .builtInWideAngleCamera: return 1
                case .continuityCamera: return 2
                default: return 3
                }
            }
            let lhsRank = rank(lhs)
            let rhsRank = rank(rhs)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return lhs.localizedName < rhs.localizedName
        }

        availableVideoDevices = sorted
        isCameraUnavailable = sorted.isEmpty
    }

    func switchToDevice(_ device: AVCaptureDevice) async {
        guard !isRecording, !isStartingRecording, !isCapturingPhoto else {
            errorMessage = "Wait for the current capture to finish before switching cameras."
            return
        }
        guard device.uniqueID != selectedDeviceUniqueID else { return }
        let resolution = AppSettings.videoResolution
        let frameRate = AppSettings.videoFrameRate
        let format = AppSettings.videoFormat

        await withCheckedContinuation { continuation in
            sessionQueue.async {
                guard self.session.isRunning else {
                    continuation.resume()
                    return
                }

                do {
                    let newInput = try AVCaptureDeviceInput(device: device)

                    self.session.beginConfiguration()

                    if let currentInput = self.videoDeviceInput {
                        self.session.removeInput(currentInput)
                    }

                    var selectedDeviceID: String?
                    if self.session.canAddInput(newInput) {
                        self.session.addInput(newInput)
                        self.videoDeviceInput = newInput
                        selectedDeviceID = device.uniqueID
                    } else if let currentInput = self.videoDeviceInput, self.session.canAddInput(currentInput) {
                        self.session.addInput(currentInput)
                        selectedDeviceID = currentInput.device.uniqueID
                    }

                    guard let selectedDeviceID else {
                        self.session.commitConfiguration()
                        DispatchQueue.main.async {
                            self.errorMessage = "Camera couldn't connect to “\(device.localizedName)”. Another app may be using it."
                            self.isCameraUnavailable = true
                            continuation.resume()
                        }
                        return
                    }

                    self.session.commitConfiguration()
                    self.publishVideoCapabilities(for: self.videoDeviceInput?.device ?? device)
                    self.publishSystemEffects(for: self.videoDeviceInput?.device ?? device)
                    self.applyCaptureSettingsOnQueue(
                        resolution: resolution,
                        frameRate: frameRate,
                        format: format
                    )

                    DispatchQueue.main.async {
                        self.selectedDeviceUniqueID = selectedDeviceID
                        self.isCameraUnavailable = false
                        if selectedDeviceID != device.uniqueID {
                            self.errorMessage = "Camera couldn't switch to “\(device.localizedName)”. The previous camera is still active."
                        }
                        continuation.resume()
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = "Camera couldn't open “\(device.localizedName)”: \(error.localizedDescription). Check that another app isn't using it."
                        continuation.resume()
                    }
                }
            }
        }
    }

    func flipCamera() async {
        guard availableVideoDevices.count > 1 else { return }

        let currentID = selectedDeviceUniqueID
        let currentIndex = availableVideoDevices.firstIndex { $0.uniqueID == currentID } ?? 0
        let nextIndex = (currentIndex + 1) % availableVideoDevices.count
        await switchToDevice(availableVideoDevices[nextIndex])
    }

    // MARK: - Timer

    func startTimer(duration: Int) async -> Bool {
        guard duration > 0 else {
            isTimerCountingDown = false
            timerCount = 0
            return true
        }

        timerCancelled = false
        isTimerCountingDown = true

        for count in (1...duration).reversed() {
            if timerCancelled || Task.isCancelled { break }
            timerCount = count
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                timerCancelled = true
                break
            }
        }

        isTimerCountingDown = false
        timerCount = 0
        return !timerCancelled && !Task.isCancelled
    }

    func cancelTimer() {
        timerCancelled = true
        isTimerCountingDown = false
        timerCount = 0
    }

    // MARK: - Photo Capture

    func capturePhoto() async -> URL? {
        guard !isCapturingPhoto else {
            errorMessage = "Camera is already taking a photo. Wait for it to finish."
            return nil
        }
        guard !isCameraUnavailable else {
            errorMessage = "No camera is available. Connect a camera and try again."
            return nil
        }
        guard isSessionRunning else {
            errorMessage = "The camera is still starting. Wait a moment and try again."
            return nil
        }

        let accessStatus = MediaSaveLocation.checkAccess()
        let directory: URL
        let scopedURL: URL?
        switch accessStatus {
        case .granted(let url):
            directory = url
            scopedURL = url
        case .usingDefault(let url):
            directory = url
            scopedURL = nil
        case .accessDenied, .bookmarkInvalid, .defaultUnavailable, .defaultCreationFailed:
            errorMessage = accessStatus.errorMessage
            return nil
        }
        defer {
            scopedURL?.stopAccessingSecurityScopedResource()
        }

        isCapturingPhoto = true
        defer {
            isCapturingPhoto = false
            if shouldApplySettingsAfterCapture {
                shouldApplySettingsAfterCapture = false
                applyCaptureSettings()
            }
        }

        let timerDuration = AppSettings.timerDuration
        if timerDuration.rawValue > 0 {
            let shouldProceed = await startTimer(duration: timerDuration.rawValue)
            guard shouldProceed else { return nil }
        }

        let photoFormat = AppSettings.photoFormat
        let data = await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            sessionQueue.async {
                guard self.photoOutput.connection(with: .video) != nil else {
                    DispatchQueue.main.async {
                        self.errorMessage = "The camera is not ready to take photos. Try switching cameras or restarting the app."
                        continuation.resume(returning: nil)
                    }
                    return
                }

                let settings: AVCapturePhotoSettings
                if photoFormat == .heic && self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                } else {
                    settings = AVCapturePhotoSettings()
                }

                self.photoCaptureDelegateSequenceID += 1
                let sequenceID = self.photoCaptureDelegateSequenceID

                let delegate = InMemoryPhotoCaptureDelegate { [weak self] result in
                    if let self {
                        self.sessionQueue.async {
                            self.photoCaptureDelegates.removeValue(forKey: sequenceID)
                        }
                    }
                    switch result {
                    case .success(let data):
                        continuation.resume(returning: data)
                    case .failure(let error):
                        DispatchQueue.main.async {
                            self?.errorMessage = "Camera couldn't take the photo: \(error.localizedDescription). Check that the camera is still connected."
                        }
                        continuation.resume(returning: nil)
                    }
                }

                self.photoCaptureDelegates[sequenceID] = delegate
                self.photoOutput.capturePhoto(with: settings, delegate: delegate)
            }
        }

        guard let data else { return nil }

        let fileExtension = data.starts(with: [0xFF, 0xD8]) ? "jpg" : "heic"
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let nanos = String(format: "%09d", Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 1_000_000_000))
        let filename = "IMG_\(formatter.string(from: Date()))_\(nanos).\(fileExtension)"
        let fileURL = directory.appendingPathComponent(filename)

        showShutterFlash = true

        do {
            try data.write(to: fileURL, options: .atomic)
            registerCapture(at: fileURL)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.showShutterFlash = false
            }
            return fileURL
        } catch {
            showShutterFlash = false
            errorMessage = "Camera couldn't save the photo to “\(directory.lastPathComponent)”: \(error.localizedDescription). Choose another folder in Settings if this keeps happening."
            return nil
        }
    }

    // MARK: - Video Recording

    func startRecording() async -> Bool {
        guard !isRecording, !isStartingRecording else {
            errorMessage = "A recording is already in progress."
            return false
        }
        guard !isCameraUnavailable else {
            errorMessage = "No camera is available. Connect a camera and try again."
            return false
        }
        guard isSessionRunning else {
            errorMessage = "The camera is still starting. Wait a moment and try again."
            return false
        }

        recordingStartGeneration += 1
        let startGeneration = recordingStartGeneration
        isStartingRecording = true

        hasAudioAccess = await Self.requestAccess(for: .audio)
        guard startGeneration == recordingStartGeneration else {
            isStartingRecording = false
            return false
        }
        guard hasAudioAccess else {
            isStartingRecording = false
            errorMessage = "Microphone access is off. Turn it on in System Settings → Privacy & Security → Microphone, then try again."
            return false
        }

        let accessStatus = MediaSaveLocation.checkAccess()
        let targetDirectory: URL
        switch accessStatus {
        case .granted(let url):
            targetDirectory = url
            activeSecurityScopedURL = url
        case .usingDefault(let url):
            targetDirectory = url
        case .accessDenied, .bookmarkInvalid, .defaultUnavailable, .defaultCreationFailed:
            isStartingRecording = false
            errorMessage = accessStatus.errorMessage
            return false
        }

        guard await ensureAudioInputConfigured() else {
            isStartingRecording = false
            releaseActiveSecurityScope()
            return false
        }
        guard startGeneration == recordingStartGeneration else {
            isStartingRecording = false
            releaseActiveSecurityScope()
            return false
        }

        let format = AppSettings.videoFormat
        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                let shouldStart = DispatchQueue.main.sync {
                    startGeneration == self.recordingStartGeneration && self.isStartingRecording
                }
                guard shouldStart else {
                    DispatchQueue.main.async {
                        self.releaseActiveSecurityScope()
                        continuation.resume(returning: false)
                    }
                    return
                }

                guard !self.movieOutput.isRecording else {
                    DispatchQueue.main.async {
                        self.isStartingRecording = false
                        self.releaseActiveSecurityScope()
                        continuation.resume(returning: false)
                    }
                    return
                }

                guard self.movieOutput.connection(with: .video)?.isEnabled == true else {
                    DispatchQueue.main.async {
                        self.isStartingRecording = false
                        self.releaseActiveSecurityScope()
                        self.errorMessage = "The camera isn't ready to record. Switch cameras or restart Camera."
                        continuation.resume(returning: false)
                    }
                    return
                }

                if let connection = self.movieOutput.connection(with: .video) {
                    self.movieOutput.setOutputSettings(
                        [AVVideoCodecKey: format.codecType.rawValue],
                        for: connection
                    )
                }

                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd_HHmmss"
                let fraction = Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 1_000_000)
                let filename = "VID_\(formatter.string(from: Date()))_\(String(format: "%06d", fraction)).mov"
                let fileURL = targetDirectory.appendingPathComponent(filename)

                self.movieOutput.startRecording(to: fileURL, recordingDelegate: self)
                continuation.resume(returning: true)
            }
        }
    }

    func stopRecording() async {
        recordingStartGeneration += 1
        isStartingRecording = false
        let shouldAwaitDelegate = isRecording

        await withCheckedContinuation { continuation in
            recordingFinishContinuations.append(continuation)
            sessionQueue.async {
                if self.movieOutput.isRecording {
                    self.movieOutput.stopRecording()
                } else if !shouldAwaitDelegate {
                    DispatchQueue.main.async {
                        self.isStartingRecording = false
                        self.releaseActiveSecurityScope()
                        self.resumeRecordingFinishContinuations()
                    }
                }
            }
        }
    }

    func registerCapture(at url: URL) {
        lastCaptureURL = url
    }

    private func releaseActiveSecurityScope() {
        activeSecurityScopedURL?.stopAccessingSecurityScopedResource()
        activeSecurityScopedURL = nil
    }

    private func resumeRecordingFinishContinuations() {
        let continuations = recordingFinishContinuations
        recordingFinishContinuations.removeAll()
        continuations.forEach { $0.resume() }
    }

    // MARK: - Configuration

    func applyCaptureSettings() {
        if isCapturingPhoto {
            shouldApplySettingsAfterCapture = true
            return
        }
        let resolution = AppSettings.videoResolution
        let frameRate = AppSettings.videoFrameRate
        let format = AppSettings.videoFormat
        sessionQueue.async {
            self.applyCaptureSettingsOnQueue(
                resolution: resolution,
                frameRate: frameRate,
                format: format
            )
        }
    }

    nonisolated private func publishVideoCapabilities(for device: AVCaptureDevice) {
        let supportedResolutions = Set(VideoResolution.allCases.filter { session.canSetSessionPreset($0.preset) })
        let effectFrameRateRanges = activeEffectFrameRateRanges(for: device)
        let frameRates = Set(VideoFrameRate.allCases.filter { frameRate in
            device.activeFormat.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= Double(frameRate.rawValue)
                    && Double(frameRate.rawValue) <= $0.maxFrameRate
            }
            && effectFrameRateRanges.allSatisfy {
                $0.minFrameRate <= Double(frameRate.rawValue)
                    && Double(frameRate.rawValue) <= $0.maxFrameRate
            }
        })
        let supportedFrameRates = Dictionary(
            uniqueKeysWithValues: supportedResolutions.map { ($0, frameRates) }
        )

        let capabilities = VideoCaptureCapabilities(
            cameraName: device.localizedName,
            supportedResolutions: supportedResolutions,
            supportedFrameRates: supportedFrameRates
        )
        DispatchQueue.main.async {
            CameraCapabilitiesStore.shared.update(video: capabilities)
        }
    }

    nonisolated private func activeEffectFrameRateRanges(for device: AVCaptureDevice) -> [AVFrameRateRange] {
        var ranges: [AVFrameRateRange] = []
        if #available(macOS 12.0, *), device.isPortraitEffectActive,
           let range = device.activeFormat.videoFrameRateRangeForPortraitEffect {
            ranges.append(range)
        }
        if #available(macOS 12.3, *), device.isCenterStageActive,
           let range = device.activeFormat.videoFrameRateRangeForCenterStage {
            ranges.append(range)
        }
        if #available(macOS 13.0, *), device.isStudioLightActive,
           let range = device.activeFormat.videoFrameRateRangeForStudioLight {
            ranges.append(range)
        }
        return ranges
    }

    nonisolated private func publishSystemEffects(for device: AVCaptureDevice) {
        var effects = SystemCameraEffects()

        if #available(macOS 12.0, *) {
            effects.portraitSupported = device.activeFormat.isPortraitEffectSupported
            effects.portraitActive = device.isPortraitEffectActive
        }
        if #available(macOS 12.3, *) {
            effects.centerStageSupported = device.activeFormat.isCenterStageSupported
            effects.centerStageActive = device.isCenterStageActive
        }
        if #available(macOS 13.0, *) {
            effects.studioLightSupported = device.activeFormat.isStudioLightSupported
            effects.studioLightActive = device.isStudioLightActive
        }
        if #available(macOS 26.2, *) {
            effects.edgeLightSupported = device.activeFormat.isEdgeLightSupported
            effects.edgeLightActive = AVCaptureDevice.isEdgeLightActive
        }

        DispatchQueue.main.async {
            self.systemEffects = effects
        }
    }

    nonisolated private func applyCaptureSettingsOnQueue(
        resolution: VideoResolution,
        frameRate: VideoFrameRate,
        format: VideoFormat
    ) {
        guard !movieOutput.isRecording else {
            DispatchQueue.main.async {
                self.errorMessage = "Video setting changes will apply after the current recording stops."
            }
            return
        }

        guard session.canSetSessionPreset(resolution.preset) else {
            DispatchQueue.main.async {
                self.errorMessage = "\(resolution.title) is not supported by the active camera. Choose a lower resolution in Settings."
            }
            return
        }

        session.beginConfiguration()
        session.sessionPreset = resolution.preset
        session.commitConfiguration()

        guard let device = videoDeviceInput?.device else { return }
        let requestedFPS = Double(frameRate.rawValue)
        guard device.activeFormat.videoSupportedFrameRateRanges.contains(where: {
            $0.minFrameRate <= requestedFPS && requestedFPS <= $0.maxFrameRate
        }) && activeEffectFrameRateRanges(for: device).allSatisfy({
            $0.minFrameRate <= requestedFPS && requestedFPS <= $0.maxFrameRate
        }) else {
            DispatchQueue.main.async {
                self.errorMessage = "\(frameRate.title) is not available while a video effect is active. Choose another frame rate."
            }
            return
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            let duration = CMTime(value: 1, timescale: CMTimeScale(frameRate.rawValue))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Camera couldn't set \(frameRate.rawValue) fps: \(error.localizedDescription)"
            }
            return
        }

        guard let connection = movieOutput.connection(with: .video) else { return }
        movieOutput.setOutputSettings(
            [AVVideoCodecKey: format.codecType.rawValue],
            for: connection
        )
        publishVideoCapabilities(for: device)
    }

    // MARK: - Notifications

    private func registerObservers() {
        guard !hasObserversRegistered else { return }
        hasObserversRegistered = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceWasDisconnected),
            name: AVCaptureDevice.wasDisconnectedNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceWasConnected),
            name: AVCaptureDevice.wasConnectedNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionRuntimeError),
            name: AVCaptureSession.runtimeErrorNotification,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionWasInterrupted),
            name: AVCaptureSession.wasInterruptedNotification,
            object: session
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded),
            name: AVCaptureSession.interruptionEndedNotification,
            object: session
        )
        registerSystemEffectObservers()
    }

    private func registerSystemEffectObservers() {
        guard !hasSystemEffectObservers else { return }
        AVCaptureDevice.self.addObserver(
            self,
            forKeyPath: "portraitEffectEnabled",
            options: [.new],
            context: &Self.systemEffectsObservationContext
        )
        AVCaptureDevice.self.addObserver(
            self,
            forKeyPath: "centerStageEnabled",
            options: [.new],
            context: &Self.systemEffectsObservationContext
        )
        if #available(macOS 13.0, *) {
            AVCaptureDevice.self.addObserver(
                self,
                forKeyPath: "studioLightEnabled",
                options: [.new],
                context: &Self.systemEffectsObservationContext
            )
        }
        if #available(macOS 26.2, *) {
            AVCaptureDevice.self.addObserver(
                self,
                forKeyPath: "edgeLightEnabled",
                options: [.new],
                context: &Self.systemEffectsObservationContext
            )
        }
        hasSystemEffectObservers = true
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        guard context == &Self.systemEffectsObservationContext else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        refreshSystemEffects()
    }

    private func refreshSystemEffects() {
        sessionQueue.async {
            guard let device = self.videoDeviceInput?.device else { return }
            self.publishSystemEffects(for: device)
            self.publishVideoCapabilities(for: device)
        }
    }

    @objc private func deviceWasDisconnected(_ notification: Notification) {
        guard let device = notification.object as? AVCaptureDevice else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshAvailableDevices()
            if device.uniqueID == self.selectedDeviceUniqueID {
                self.errorMessage = "“\(device.localizedName)” was disconnected. Trying another camera, if one is available."
                self.isCameraUnavailable = self.availableVideoDevices.isEmpty
                if self.isRecording {
                    Task { await self.stopRecording() }
                }
                if let fallback = self.availableVideoDevices.first {
                    Task { await self.switchToDevice(fallback) }
                }
            }
        }
    }

    @objc private func deviceWasConnected(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshAvailableDevices()
            if !self.isSessionRunning {
                Task { await self.restart() }
            }
        }
    }

    @objc private func sessionRuntimeError(_ notification: Notification) {
        guard let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCameraUnavailable = true
            self.errorMessage = "The camera stopped working: \(error.localizedDescription). Camera will try to reconnect."

            guard !self.isAttemptingRecovery else { return }
            self.isAttemptingRecovery = true

            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard let self else { return }
                await self.restart()
                self.isAttemptingRecovery = false
            }
        }
    }

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.isCameraUnavailable = true
            self?.errorMessage = "The camera was interrupted. It will reconnect when it becomes available."
        }
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCameraUnavailable = self.availableVideoDevices.isEmpty
            if !self.isCameraUnavailable {
                self.errorMessage = nil
            }
        }
    }

    // MARK: - Private

    nonisolated private func configureSession(
        resolution: VideoResolution,
        frameRate: VideoFrameRate,
        format: VideoFormat
    ) -> Bool {
        session.beginConfiguration()
        session.sessionPreset = .high

        if let videoInput = videoDeviceInput {
            session.removeInput(videoInput)
            videoDeviceInput = nil
        }
        if let audioInput = audioDeviceInput {
            session.removeInput(audioInput)
            audioDeviceInput = nil
        }

        for output in session.outputs {
            session.removeOutput(output)
        }

        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )

        let preferredDevice = AVCaptureDevice.systemPreferredCamera.flatMap { preferred in
            discovery.devices.first { $0.uniqueID == preferred.uniqueID }
        }
            ?? discovery.devices.first(where: { $0.deviceType == .builtInWideAngleCamera && $0.position == .front })
            ?? discovery.devices.first(where: { $0.deviceType == .builtInWideAngleCamera })
            ?? discovery.devices.first

        guard let videoDevice = preferredDevice else {
            DispatchQueue.main.async {
                self.errorMessage = "Camera couldn't find a camera. Connect one, then try again."
                self.isCameraUnavailable = true
            }
            session.commitConfiguration()
            return false
        }

        do {
            let videoInput = try AVCaptureDeviceInput(device: videoDevice)
            guard session.canAddInput(videoInput) else {
                DispatchQueue.main.async {
                    self.errorMessage = "Camera couldn't connect. Another app may be using the camera."
                    self.isCameraUnavailable = true
                }
                session.commitConfiguration()
                return false
            }
            session.addInput(videoInput)
            videoDeviceInput = videoInput
            let deviceID = videoDevice.uniqueID
            DispatchQueue.main.async {
                self.selectedDeviceUniqueID = deviceID
            }
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "The camera couldn't be opened: \(error.localizedDescription). Check that another app isn't using it."
                self.isCameraUnavailable = true
            }
            session.commitConfiguration()
            return false
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            let supportedDimensions = videoDevice.activeFormat.supportedMaxPhotoDimensions
            if let largest = supportedDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                photoOutput.maxPhotoDimensions = largest
            }
        } else {
            DispatchQueue.main.async {
                self.errorMessage = "This camera does not support photo capture."
            }
        }

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        } else {
            DispatchQueue.main.async {
                self.errorMessage = "This camera does not support video recording."
            }
        }

        session.commitConfiguration()

        publishVideoCapabilities(for: videoDevice)
        publishSystemEffects(for: videoDevice)

        applyCaptureSettingsOnQueue(
            resolution: resolution,
            frameRate: frameRate,
            format: format
        )
        return true
    }

    private func ensureAudioInputConfigured() async -> Bool {
        guard hasAudioAccess else { return false }
        if audioDeviceInput != nil { return true }

        return await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: false)
                    return
                }
                guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
                    DispatchQueue.main.async {
                        self.errorMessage = "Camera couldn't find a microphone. Connect one, then try recording again."
                        continuation.resume(returning: false)
                    }
                    return
                }

                do {
                    let audioInput = try AVCaptureDeviceInput(device: audioDevice)
                    self.session.beginConfiguration()
                    if self.session.canAddInput(audioInput) {
                        self.session.addInput(audioInput)
                        self.audioDeviceInput = audioInput
                        self.session.commitConfiguration()
                        continuation.resume(returning: true)
                    } else {
                        self.session.commitConfiguration()
                        DispatchQueue.main.async {
                            self.errorMessage = "Camera couldn't connect to the microphone. Another app may be using it."
                            continuation.resume(returning: false)
                        }
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = "Camera couldn't use the microphone: \(error.localizedDescription)."
                        continuation.resume(returning: false)
                    }
                }
            }
        }
    }

    private func startRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let started = self.recordingStartedAt else { return }
                self.recordingDuration = Date().timeIntervalSince(started)
            }
        }
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStartedAt = nil
        recordingDuration = 0
    }
}

// MARK: - Recording Delegate

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        Task { @MainActor in
            isStartingRecording = false
            isRecording = true
            recordingStartedAt = Date()
            startRecordingTimer()
        }
    }

    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        Task { @MainActor in
            isStartingRecording = false
            isRecording = false
            stopRecordingTimer()

            if let error {
                let nsError = error as NSError
                if nsError.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true {
                    registerCapture(at: outputFileURL)
                    releaseActiveSecurityScope()
                    applyCaptureSettings()
                    resumeRecordingFinishContinuations()
                    return
                }
                errorMessage = "Camera couldn't save the recording: \(error.localizedDescription). Check the save folder, or choose H.264 in Settings if this camera doesn't support HEVC."
                releaseActiveSecurityScope()
                applyCaptureSettings()
                resumeRecordingFinishContinuations()
                return
            }

            registerCapture(at: outputFileURL)
            releaseActiveSecurityScope()
            applyCaptureSettings()
            resumeRecordingFinishContinuations()
        }
    }
}

// MARK: - Photo Delegate

private nonisolated final class InMemoryPhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let completion: @Sendable (Result<Data, Error>) -> Void
    private let hasResumed = NSLock()
    private var didResume = false

    init(completion: @escaping @Sendable (Result<Data, Error>) -> Void) {
        self.completion = completion
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        guard let error else { return }
        resumeOnce(.failure(error))
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            resumeOnce(.failure(error))
            return
        }

        guard let data = photo.fileDataRepresentation() else {
            resumeOnce(.failure(NSError(
                domain: "CameraManager",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Camera couldn't process the photo."]
            )))
            return
        }

        resumeOnce(.success(data))
    }

    private func resumeOnce(_ result: Result<Data, Error>) {
        hasResumed.lock()
        defer { hasResumed.unlock() }
        guard !didResume else { return }
        didResume = true
        completion(result)
    }
}

// MARK: - Save Location

enum MediaSaveLocation {
    static func checkAccess() -> FileAccessStatus {
        guard let bookmarkData = UserDefaults.standard.data(forKey: "saveDirectoryBookmark") else {
            guard let url = AppSettings.defaultPicturesDirectory() else {
                return .defaultUnavailable
            }
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return .usingDefault(url)
            } catch {
                return .defaultCreationFailed(error.localizedDescription)
            }
        }

        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            if isStale {
                try AppSettings.setSaveDirectoryURL(url)
            }

            if url.startAccessingSecurityScopedResource() {
                return .granted(url)
            } else {
                return .accessDenied(url)
            }
        } catch {
            return .bookmarkInvalid
        }
    }
}

enum FileAccessStatus {
    case granted(URL)
    case usingDefault(URL)
    case accessDenied(URL)
    case bookmarkInvalid
    case defaultUnavailable
    case defaultCreationFailed(String)

    var errorMessage: String? {
        switch self {
        case .accessDenied(let url):
            return "Camera can't access “\(url.lastPathComponent)” anymore. Open Settings and choose the folder again."
        case .bookmarkInvalid:
            return "Camera can't find the saved folder. Open Settings and choose another one."
        case .defaultUnavailable:
            return "Camera can't find the Pictures folder. Open Settings and choose where to save captures."
        case .defaultCreationFailed(let reason):
            return "Camera couldn't prepare the Pictures folder: \(reason). Open Settings and choose another folder."
        case .granted, .usingDefault:
            return nil
        }
    }
}
