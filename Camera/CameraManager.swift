import SwiftUI
import Combine
@preconcurrency import AVFoundation
import AppKit

enum CameraMode: String, CaseIterable, Identifiable {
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

@MainActor
final class CameraManager: NSObject, ObservableObject {
    @Published var isSessionRunning = false
    @Published var isRecording = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var availableVideoDevices: [AVCaptureDevice] = []
    @Published var selectedDeviceUniqueID: String?
    @Published var errorMessage: String?
    @Published var isTimerCountingDown = false
    @Published var timerCount = 0
    @Published var isCameraUnavailable = false
    @Published var isSessionInterrupted = false
    @Published var isPermissionDenied = false

    @Published private(set) var recentCaptures: [URL] = []
    var lastCaptureURL: URL? { recentCaptures.first }

    let availableModes: [CameraMode] = CameraMode.allCases
    nonisolated let session = AVCaptureSession()

    private var videoDeviceInput: AVCaptureDeviceInput?
    private var audioDeviceInput: AVCaptureDeviceInput?
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let sessionQueue = DispatchQueue(label: "camera.session.queue")

    private var photoCaptureDelegates: [Int64: InMemoryPhotoCaptureDelegate] = [:]
    private var photoCaptureDelegateSequenceID: Int64 = 0
    private var recordingTimer: Timer?
    private var recordingStartedAt: Date?
    private var hasAudioAccess = false
    private var hasObserversRegistered = false
    private var activeCountdown: UUID?
    private var isAttemptingRecovery = false

    var activeVideoDevice: AVCaptureDevice? {
        videoDeviceInput?.device
    }

    deinit {
        recordingTimer?.invalidate()
        removeObserversSync()
    }

    nonisolated private func removeObserversSync() {
        NotificationCenter.default.removeObserver(self)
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
            errorMessage = "Camera access is required. Allow Camera to access your camera in System Settings → Privacy & Security → Camera, then reopen the app."
            return
        }

        hasAudioAccess = await Self.requestAccess(for: .audio)

        registerObservers()

        await withCheckedContinuation { continuation in
            sessionQueue.async {
                self.configureSession()
                self.session.startRunning()
                DispatchQueue.main.async {
                    self.isSessionRunning = self.session.isRunning
                    self.isCameraUnavailable = !self.session.isRunning
                    self.isPermissionDenied = false
                    self.refreshAvailableDevices()
                    if self.isCameraUnavailable {
                        self.errorMessage = "No camera was found. Connect a camera to this Mac and try again."
                    }
                    continuation.resume()
                }
            }
        }
    }

    func stop() async {
        cancelTimer()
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

                    var switched = false
                    if self.session.canAddInput(newInput) {
                        self.session.addInput(newInput)
                        self.videoDeviceInput = newInput
                        switched = true
                    } else if let currentInput = self.videoDeviceInput, self.session.canAddInput(currentInput) {
                        self.session.addInput(currentInput)
                        switched = true
                    }

                    guard switched else {
                        self.session.commitConfiguration()
                        DispatchQueue.main.async {
                            self.errorMessage = "Could not connect to \"\(device.localizedName)\". This camera may be in use by another app or unavailable on this Mac."
                            self.isCameraUnavailable = true
                            continuation.resume()
                        }
                        return
                    }

                    self.session.commitConfiguration()

                    let deviceID = device.uniqueID
                    DispatchQueue.main.async {
                        self.selectedDeviceUniqueID = deviceID
                        self.isCameraUnavailable = false
                        continuation.resume()
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = "Could not open \"\(device.localizedName)\": \(error.localizedDescription). Make sure the camera is not being used by another application."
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
        guard duration > 0, !Task.isCancelled, activeCountdown == nil else { return false }
        let id = UUID()
        activeCountdown = id
        isTimerCountingDown = true
        defer {
            if activeCountdown == id { cancelTimer() }
        }
        for count in (1...duration).reversed() {
            guard activeCountdown == id, !Task.isCancelled else { return false }
            timerCount = count
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                return false
            }
        }
        return activeCountdown == id && !Task.isCancelled
    }

    func cancelTimer() {
        activeCountdown = nil
        isTimerCountingDown = false
        timerCount = 0
    }

    // MARK: - Photo Capture

    func capturePhoto() async -> URL? {
        guard !isCameraUnavailable else {
            errorMessage = "No camera is available. Connect a camera and try again."
            return nil
        }

        let timerDuration = AppSettings.timerDuration
        if timerDuration.rawValue > 0 {
            let shouldProceed = await startTimer(duration: timerDuration.rawValue)
            guard shouldProceed else { return nil }
        }

        guard !Task.isCancelled else { return nil }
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
                let useHEIC = AppSettings.photoFormat == .heic
                if useHEIC && self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    settings = AVCapturePhotoSettings()
                }

                if #available(macOS 13.0, *) {
                    // maxPhotoDimensions is already configured on the output
                } else {
                    if self.photoOutput.isHighResolutionCaptureEnabled {
                        settings.isHighResolutionPhotoEnabled = true
                    }
                }

                self.photoCaptureDelegateSequenceID += 1
                let sequenceID = self.photoCaptureDelegateSequenceID

                let delegate = InMemoryPhotoCaptureDelegate { [weak self] result in
                    guard let self else { return }
                    self.sessionQueue.async {
                        self.photoCaptureDelegates.removeValue(forKey: sequenceID)
                    }
                    switch result {
                    case .success(let data):
                        continuation.resume(returning: data)
                    case .failure(let error):
                        DispatchQueue.main.async {
                            self.errorMessage = "Could not capture photo: \(error.localizedDescription). Check that the camera lens is not obstructed."
                        }
                        continuation.resume(returning: nil)
                    }
                }

                self.photoCaptureDelegates[sequenceID] = delegate
                self.photoOutput.capturePhoto(with: settings, delegate: delegate)
            }
        }

        guard let data else { return nil }

        let accessStatus = MediaSaveLocation.checkAccess()
        guard accessStatus.hasPermission else {
            errorMessage = accessStatus.errorMessage
            return nil
        }

        let directory: URL
        switch accessStatus {
        case .granted(let url): directory = url
        case .usingDefault: directory = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first!
        case .accessDenied, .bookmarkInvalid: return nil
        }

        let fileExtension = data.starts(with: [0xFF, 0xD8]) ? "jpg" : "heic"
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let nanos = String(format: "%09d", Int(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 1_000_000_000))
        let filename = "IMG_\(formatter.string(from: Date()))_\(nanos).\(fileExtension)"
        let fileURL = directory.appendingPathComponent(filename)

        do {
            try data.write(to: fileURL, options: .atomic)
            registerCapture(at: fileURL)
            return fileURL
        } catch {
            errorMessage = "Could not save photo to \"\(directory.lastPathComponent)\": \(error.localizedDescription). Check that you have write permission for this folder."
            return nil
        }
    }

    // MARK: - Video Recording

    func startRecording(to directoryURL: URL) async -> Bool {
        guard !isCameraUnavailable else {
            errorMessage = "No camera is available. Connect a camera and try again."
            return false
        }

        let accessStatus = MediaSaveLocation.checkAccess()
        guard accessStatus.hasPermission else {
            errorMessage = accessStatus.errorMessage
            return false
        }

        let targetDirectory: URL
        switch accessStatus {
        case .granted(let url): targetDirectory = url
        case .usingDefault: targetDirectory = directoryURL
        case .accessDenied, .bookmarkInvalid: return false
        }

        guard hasAudioAccess else {
            errorMessage = "Microphone access is required for video recording. Allow Camera to access your microphone in System Settings → Privacy & Security → Microphone."
            return false
        }

        await ensureAudioInputConfigured()

        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                guard !self.movieOutput.isRecording else {
                    continuation.resume(returning: true)
                    return
                }

                guard self.movieOutput.connection(with: .video)?.isEnabled == true else {
                    DispatchQueue.main.async {
                        self.errorMessage = "The camera is not ready to record video. Try switching cameras or restarting the app."
                        continuation.resume(returning: false)
                    }
                    return
                }

                if let connection = self.movieOutput.connection(with: .video) {
                    self.movieOutput.setOutputSettings(
                        [AVVideoCodecKey: AppSettings.videoFormat.codecType.rawValue],
                        for: connection
                    )
                }

                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd_HHmmss"
                let filename = "VID_\(formatter.string(from: Date()))_\(UUID().uuidString.prefix(8)).mov"
                let fileURL = targetDirectory.appendingPathComponent(filename)

                self.movieOutput.startRecording(to: fileURL, recordingDelegate: self)
                continuation.resume(returning: true)
            }
        }
    }

    func stopRecording() async {
        await withCheckedContinuation { continuation in
            sessionQueue.async {
                if self.movieOutput.isRecording {
                    self.movieOutput.stopRecording()
                }
                continuation.resume()
            }
        }
    }

    func registerCapture(at url: URL) {
        let file = url.standardizedFileURL
        recentCaptures = [file] + recentCaptures.filter { $0 != file }.prefix(11)
    }

    func clearRecents() {
        recentCaptures.removeAll()
    }

    // Only forget files the user actually tried to open. A disconnected
    // external drive shouldn't wipe the rest of the session.
    func availableCaptures(_ selection: Set<URL>) -> [URL] {
        let requested = recentCaptures.filter(selection.contains)
        let missing = Set(requested.filter { !FileManager.default.fileExists(atPath: $0.path) })
        if !missing.isEmpty {
            recentCaptures.removeAll(where: missing.contains)
            errorMessage = missing.count == 1
                ? "One capture is unavailable. Check whether the file moved or the drive is connected."
                : "\(missing.count) captures are unavailable. Check the save folder."
        }
        return requested.filter { !missing.contains($0) }
    }

    // MARK: - Configuration

    func configureVideoResolution(_ resolution: VideoResolution) {
        sessionQueue.async {
            let preset: AVCaptureSession.Preset
            switch resolution {
            case .p720: preset = .hd1280x720
            case .p1080: preset = .hd1920x1080
            case .p2160: preset = .hd4K3840x2160
            }

            guard self.session.canSetSessionPreset(preset) else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = preset
            self.session.commitConfiguration()
        }
    }

    func configureVideoFrameRate(_ frameRate: VideoFrameRate) {
        sessionQueue.async {
            guard let device = self.videoDeviceInput?.device else { return }
            do {
                try device.lockForConfiguration()
                let duration = CMTime(value: 1, timescale: CMTimeScale(frameRate.rawValue))
                device.activeVideoMinFrameDuration = duration
                device.activeVideoMaxFrameDuration = duration
                device.unlockForConfiguration()
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Could not set frame rate to \(frameRate.rawValue) fps: \(error.localizedDescription)"
                }
            }
        }
    }

    func configureVideoFormat(_ format: VideoFormat) {
        sessionQueue.async {
            guard let connection = self.movieOutput.connection(with: .video) else { return }
            self.movieOutput.setOutputSettings(
                [AVVideoCodecKey: format.codecType.rawValue],
                for: connection
            )
        }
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
    }

    private func removeObservers() {
        guard hasObserversRegistered else { return }
        hasObserversRegistered = false
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func deviceWasDisconnected(_ notification: Notification) {
        guard let device = notification.object as? AVCaptureDevice else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshAvailableDevices()
            if device.uniqueID == self.selectedDeviceUniqueID {
                self.errorMessage = "\"\(device.localizedName)\" was disconnected. Switching to another camera if available."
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
            self.errorMessage = "A camera error occurred: \(error.localizedDescription). The app will try to reconnect automatically."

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
            self?.isSessionInterrupted = true
            self?.errorMessage = "Camera session was interrupted. The app will try to reconnect when the interruption ends."
        }
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.isSessionInterrupted = false
            self?.errorMessage = nil
        }
    }

    // MARK: - Private

    private func configureSession() {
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

        let preferredDevice = discovery.devices.first(where: { $0.deviceType == .builtInWideAngleCamera && $0.position == .front })
            ?? discovery.devices.first(where: { $0.deviceType == .builtInWideAngleCamera })
            ?? discovery.devices.first

        guard let videoDevice = preferredDevice else {
            DispatchQueue.main.async {
                self.errorMessage = "No camera was found on this Mac. Connect a camera and restart the app."
                self.isCameraUnavailable = true
            }
            session.commitConfiguration()
            return
        }

        do {
            let videoInput = try AVCaptureDeviceInput(device: videoDevice)
            guard session.canAddInput(videoInput) else {
                DispatchQueue.main.async {
                    self.errorMessage = "Could not connect to the camera. It may be in use by another application."
                    self.isCameraUnavailable = true
                }
                session.commitConfiguration()
                return
            }
            session.addInput(videoInput)
            videoDeviceInput = videoInput
            let deviceID = videoDevice.uniqueID
            DispatchQueue.main.async {
                self.selectedDeviceUniqueID = deviceID
            }
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Could not open the camera: \(error.localizedDescription). Make sure no other app is using it."
                self.isCameraUnavailable = true
            }
            session.commitConfiguration()
            return
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            if #available(macOS 13.0, *) {
                let supportedDimensions = videoDevice.activeFormat.supportedMaxPhotoDimensions
                if let largest = supportedDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                    photoOutput.maxPhotoDimensions = largest
                }
            } else {
                photoOutput.isHighResolutionCaptureEnabled = true
            }
        }

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }

        session.commitConfiguration()

        applyCurrentSettings()
    }

    private func applyCurrentSettings() {
        sessionQueue.async {
            self.configureVideoResolution(AppSettings.videoResolution)
            self.configureVideoFrameRate(AppSettings.videoFrameRate)
        }
    }

    private func ensureAudioInputConfigured() async {
        guard hasAudioAccess, audioDeviceInput == nil else { return }

        await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }
                guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
                    continuation.resume()
                    return
                }

                do {
                    let audioInput = try AVCaptureDeviceInput(device: audioDevice)
                    self.session.beginConfiguration()
                    if self.session.canAddInput(audioInput) {
                        self.session.addInput(audioInput)
                        DispatchQueue.main.async {
                            self.audioDeviceInput = audioInput
                        }
                    }
                    self.session.commitConfiguration()
                    continuation.resume()
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = "Could not enable the microphone: \(error.localizedDescription). Video will be recorded without sound."
                    }
                    continuation.resume()
                }
            }
        }
    }

    private func startRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, let started = self.recordingStartedAt else { return }
            Task { @MainActor in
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
            isRecording = false
            stopRecordingTimer()

            if let error {
                let nsError = error as NSError
                if nsError.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true {
                    registerCapture(at: outputFileURL)
                    return
                }
                errorMessage = "Recording failed: \(error.localizedDescription). The file may be corrupted or the save location may be unavailable."
                return
            }

            registerCapture(at: outputFileURL)
        }
    }
}

// MARK: - Photo Delegate

private final class InMemoryPhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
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
                userInfo: [NSLocalizedDescriptionKey: "Could not process the captured photo."]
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
    static func currentDirectoryURL() -> URL? {
        if let bookmarked = AppSettings.resolveBookmark() {
            return bookmarked
        }
        return FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
    }

    static func checkAccess() -> FileAccessStatus {
        guard let bookmarkData = UserDefaults.standard.data(forKey: "saveDirectoryBookmark") else {
            return .usingDefault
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
    case usingDefault
    case accessDenied(URL)
    case bookmarkInvalid

    var hasPermission: Bool {
        switch self {
        case .granted, .usingDefault: return true
        case .accessDenied, .bookmarkInvalid: return false
        }
    }

    var errorMessage: String? {
        switch self {
        case .accessDenied(let url):
            return "Camera no longer has permission to access \"\(url.lastPathComponent)\". Open Settings and re-select the folder to restore access."
        case .bookmarkInvalid:
            return "The saved folder location is no longer valid. Open Settings and choose a new save location."
        case .granted, .usingDefault:
            return nil
        }
    }
}
