import SwiftUI
import AppKit
import AVFoundation
import Combine

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var selectedMode = AppSettings.selectedMode
    @State private var selectedDeviceID: String?
    @State private var showGrid = AppSettings.showGrid
    @State private var gridType = AppSettings.gridType
    @State private var showError = false
    @State private var showTimerCountdown = false
    @State private var timerCount = 0
    @State private var timerDuration = AppSettings.timerDuration
    @State private var videoResolution = AppSettings.videoResolution
    @State private var videoFrameRate = AppSettings.videoFrameRate
    @State private var videoFormat = AppSettings.videoFormat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShutterAnimating = false

    var body: some View {
        ZStack {
            LiveCameraPreview(
                session: camera.session,
                showGrid: showGrid,
                gridType: gridType,
                shouldMirror: isBuiltInCamera,
                selectedDeviceUniqueID: camera.selectedDeviceUniqueID
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            CameraTheme.topGradient
                .frame(height: 120)
                .frame(maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)

            CameraTheme.bottomGradient
                .frame(height: 200)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                Spacer()

                statusSlot
                    .padding(.bottom, 16)

                bottomControls
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
            }

            if camera.isPermissionDenied || camera.isCameraUnavailable {
                persistentErrorOverlay
            } else if let message = camera.errorMessage, !message.isEmpty, showError {
                errorBanner(message)
            }

            if camera.showShutterFlash {
                Color.white
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8),
            value: showError
        )
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.2),
            value: camera.showShutterFlash
        )
        .background(CameraTheme.background)
        .focusedSceneValue(\.cameraActions, focusedCameraActions)
        .task {
            await camera.start()
            syncSelectedDevice()
        }
        .onDisappear {
            camera.cancelTimer()
            Task { await camera.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let newGrid = AppSettings.showGrid
            let newGridType = AppSettings.gridType
            let newTimerDuration = AppSettings.timerDuration
            let newVideoResolution = AppSettings.videoResolution
            let newVideoFrameRate = AppSettings.videoFrameRate
            let newVideoFormat = AppSettings.videoFormat
            let videoSettingsChanged = newVideoResolution != videoResolution
                || newVideoFrameRate != videoFrameRate
                || newVideoFormat != videoFormat
            showGrid = newGrid
            gridType = newGridType
            timerDuration = newTimerDuration
            videoResolution = newVideoResolution
            videoFrameRate = newVideoFrameRate
            videoFormat = newVideoFormat
            if videoSettingsChanged {
                camera.applyCaptureSettings()
            }

        }
        .onChange(of: selectedDeviceID) { _, deviceID in
            guard let deviceID,
                  let device = camera.availableVideoDevices.first(where: { $0.uniqueID == deviceID })
            else { return }
            Task { await camera.switchToDevice(device) }
        }
        .onChange(of: camera.selectedDeviceUniqueID) { _, deviceID in
            selectedDeviceID = deviceID
        }
        .onChange(of: selectedMode) { oldMode, newMode in
            if camera.isRecording || camera.isStartingRecording {
                selectedMode = oldMode
                camera.errorMessage = "Stop recording before changing camera modes."
            } else {
                AppSettings.selectedMode = newMode
            }
        }
        .onChange(of: camera.isTimerCountingDown) { _, isCounting in
            showTimerCountdown = isCounting
            if isCounting {
                timerCount = camera.timerCount
            }
        }
        .onChange(of: camera.timerCount) { _, count in
            if camera.isTimerCountingDown {
                timerCount = count
            }
        }
        .onChange(of: camera.errorMessage) { _, error in
            if let error, !error.isEmpty {
                showError = true
            } else {
                showError = false
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 16) {
            if camera.availableVideoDevices.count > 1 {
                CameraSelectorMenu(
                    currentDeviceName: currentDeviceName,
                    devices: camera.availableVideoDevices.map {
                        CameraSelectionOption(id: $0.uniqueID, name: $0.localizedName)
                    },
                    selectDevice: { selectedDeviceID = $0 }
                )
                .disabled(!commandAvailability.canSwitchCamera)
            } else {
                Text(currentDeviceName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground.opacity(0.8))
                    .accessibilityLabel("Active camera: \(currentDeviceName)")
            }

            Spacer()

            if selectedMode == .photo {
                timerControl
            } else if !camera.isRecording {
                Text(AppSettings.videoResolution.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CameraTheme.controlBackground, in: Capsule())
                    .accessibilityLabel("Video resolution: \(AppSettings.videoResolution.title)")
            }

            SettingsLink {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(CameraControlButtonStyle())
            .accessibilityLabel("Settings")
            .help("Open Settings")
        }
    }

    // MARK: - Controls

    private var timerControl: some View {
        TimerMenu(selection: $timerDuration)
            .disabled(!commandAvailability.canChangeMode)
    }

    private var recordingIndicator: some View {
        HStack(spacing: 8) {
            if showTimerCountdown {
                Image(systemName: "timer")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground)
            } else {
                Circle()
                    .fill(CameraTheme.recordFill)
                    .frame(width: 10, height: 10)
                    .opacity(camera.isRecording ? 1 : 0.5)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                        value: camera.isRecording
                    )
            }

            Text(showTimerCountdown ? "\(timerCount)" : formattedRecordingDuration)
                .font(.system(size: showTimerCountdown ? 36 : 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(CameraTheme.controlForeground)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(CameraTheme.controlBorder, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            showTimerCountdown
                ? "Photo timer: \(timerCount) seconds"
                : "Recording: \(formattedRecordingDuration)"
        )
    }

    private var statusSlot: some View {
        Group {
            if showTimerCountdown || camera.isRecording {
                recordingIndicator
            } else if let message = camera.activity.presentation.message,
                      let systemImage = camera.activity.presentation.systemImage {
                activityIndicator(message: message, systemImage: systemImage)
            } else {
                Color.clear
            }
        }
        .frame(height: 64)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func activityIndicator(message: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
            Text(message)
                .font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(CameraTheme.controlForeground)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(CameraTheme.controlBorder, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }

    private var bottomControls: some View {
        VStack(spacing: 20) {
            ModePickerView(selectedMode: modeSelection, availableModes: camera.availableModes)
                .frame(height: 44)
                .disabled(!commandAvailability.canChangeMode)

            HStack(spacing: 0) {
                flipCameraButton
                    .frame(width: 80, alignment: .leading)

                Spacer()

                shutterButton

                Spacer()

                galleryButton
                    .frame(width: 80, alignment: .trailing)
            }
        }
    }

    private var flipCameraButton: some View {
        Button {
            switchCamera()
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(
                    camera.availableVideoDevices.count > 1
                        ? CameraTheme.controlForeground
                        : CameraTheme.controlForeground.opacity(0.25)
                )
                .frame(width: CameraTheme.controlButtonSize, height: CameraTheme.controlButtonSize)
        }
        .buttonStyle(CameraControlButtonStyle())
        .disabled(!commandAvailability.canSwitchCamera)
        .accessibilityLabel("Switch camera")
        .accessibilityHint("Uses the next available camera")
        .help("Switch Camera (Command-Shift-C)")
    }

    private var galleryButton: some View {
        Button {
            showLastCapture()
        } label: {
            RecentCaptureThumbnail(url: camera.lastCaptureURL)
        }
        .buttonStyle(CameraControlButtonStyle())
        .disabled(!commandAvailability.canShowLastCapture)
        .accessibilityLabel("Open last capture in Finder")
        .accessibilityHint("Shows the most recent photo or video in Finder")
        .help("Show Last Capture (Command-Shift-O)")
    }

    private var shutterButton: some View {
        Button {
            captureOrStop()
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(
                        commandAvailability.canCapture
                            ? CameraTheme.shutterRing
                            : CameraTheme.controlDisabledBorder,
                        style: StrokeStyle(
                            lineWidth: 3,
                            dash: commandAvailability.canCapture ? [] : [6, 4]
                        )
                    )
                    .frame(width: CameraTheme.captureButtonSize, height: CameraTheme.captureButtonSize)

                if selectedMode == .photo {
                    Circle()
                        .fill(CameraTheme.shutterFill)
                        .frame(width: CameraTheme.captureButtonInnerSize, height: CameraTheme.captureButtonInnerSize)
                } else if camera.isRecording {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CameraTheme.recordFill)
                        .frame(width: CameraTheme.recordButtonInnerSize, height: CameraTheme.recordButtonInnerSize)
                } else {
                    Circle()
                        .fill(CameraTheme.recordFill)
                        .frame(width: CameraTheme.captureButtonInnerSize, height: CameraTheme.captureButtonInnerSize)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!commandAvailability.canCapture)
        .opacity(commandAvailability.canCapture ? 1 : 0.72)
        .scaleEffect(isShutterAnimating ? 0.94 : 1.0)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: isShutterAnimating)
        .accessibilityLabel(shutterAccessibilityLabel)
        .accessibilityHint(camera.isTimerCountingDown ? "Cancels the timer" : "")
        .help(shutterHelp)
    }

    // MARK: - Error Handling

    private var persistentErrorOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: camera.isPermissionDenied ? "lock.shield.fill" : "camera.fill")
                .font(.system(size: 48))
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityHidden(true)

            if camera.isPermissionDenied {
                Text("Camera access required")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)

                Text(camera.errorMessage ?? "Camera access is off. Turn it on in System Settings → Privacy & Security → Camera, then try again.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)

                HStack {
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"),
                           !NSWorkspace.shared.open(url) {
                            camera.errorMessage = "Camera couldn't open System Settings. Open Privacy & Security → Camera directly."
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Retry") {
                        Task { await camera.restart() }
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            } else {
                Text("No camera available")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)

                if let message = camera.errorMessage {
                    Text(message)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                } else {
                    Text("Camera couldn't find a camera. Connect one, then try again.")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                }

                Button("Retry") {
                    Task { await camera.restart() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityLabel("Retry connecting to camera")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.85))
        .transition(.opacity)
        .accessibilityElement(children: .contain)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .accessibilityHidden(true)
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.leading)
                Spacer()
                Button("Dismiss") {
                    camera.errorMessage = nil
                    showError = false
                }
                .buttonStyle(.plain)
                .foregroundStyle(CameraTheme.selectedMode)
                .accessibilityLabel("Dismiss error")
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.top, 80)
            .accessibilityElement(children: .contain)

            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: - Actions

    private var focusedCameraActions: FocusedCameraActions {
        FocusedCameraActions(
            selectPhotoMode: { selectMode(.photo) },
            selectVideoMode: { selectMode(.video) },
            captureOrStop: { captureOrStop() },
            switchCamera: { switchCamera() },
            showLastCapture: { showLastCapture() },
            availability: commandAvailability
        )
    }

    private var modeSelection: Binding<CameraMode> {
        Binding(
            get: { selectedMode },
            set: { selectMode($0) }
        )
    }

    private func selectMode(_ mode: CameraMode) {
        guard commandAvailability.canChangeMode else { return }
        selectedMode = mode
    }

    private func captureOrStop() {
        guard commandAvailability.canCapture else { return }
        Task { await handleShutterTap() }
    }

    private func switchCamera() {
        guard commandAvailability.canSwitchCamera else { return }
        Task { await camera.flipCamera() }
    }

    private func showLastCapture() {
        guard commandAvailability.canShowLastCapture else { return }
        revealLastCapture()
    }

    private func syncSelectedDevice() {
        if let current = camera.selectedDeviceUniqueID {
            selectedDeviceID = current
        } else if let first = camera.availableVideoDevices.first?.uniqueID {
            selectedDeviceID = first
        }
    }

    private func handleShutterTap() async {
        if camera.isTimerCountingDown {
            camera.cancelTimer()
            return
        }
        await MainActor.run {
            if !reduceMotion {
                isShutterAnimating = true
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if !reduceMotion {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                    isShutterAnimating = false
                }
            } else {
                isShutterAnimating = false
            }
        }
        switch selectedMode {
        case .photo:
            _ = await camera.capturePhoto()
        case .video:
            if camera.isRecording {
                await camera.stopRecording()
            } else {
                _ = await camera.startRecording()
            }
        }
    }

    private func revealLastCapture() {
        guard let url = camera.lastCaptureURL else { return }
        let access = SaveDirectoryAccess.perform(
            scope: AppSettings.saveDirectoryAccessScope(for: url)
        ) {
            guard FileManager.default.fileExists(atPath: url.path) else { return false }
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return true
        }

        guard !access.value else { return }
        if access.disposition.canConfirmFileAbsence {
            camera.errorMessage = "Camera couldn't find the last capture. It may have been moved or deleted."
            camera.lastCaptureURL = nil
        } else {
            camera.errorMessage = "Camera couldn't access the last capture. Re-select the save folder in Settings and try again."
        }
    }

    private var currentDeviceName: String {
        camera.availableVideoDevices.first(where: { $0.uniqueID == selectedDeviceID })?.localizedName
            ?? "Camera"
    }

    private var shutterAccessibilityLabel: String {
        switch selectedMode {
        case .photo:
            return "Capture Photo"
        case .video:
            return camera.isRecording ? "Stop Recording" : "Start Recording"
        }
    }

    private var shutterHelp: String {
        switch selectedMode {
        case .photo:
            return "Capture Photo (Space)"
        case .video:
            return camera.isRecording ? "Stop Recording (Space)" : "Start Recording (Space)"
        }
    }

    private var formattedRecordingDuration: String {
        let totalSeconds = Int(camera.recordingDuration)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private var isBuiltInCamera: Bool {
        guard let selectedDeviceUniqueID = camera.selectedDeviceUniqueID,
              let device = camera.availableVideoDevices.first(where: { $0.uniqueID == selectedDeviceUniqueID })
        else { return false }
        return device.deviceType == .builtInWideAngleCamera
    }

    private var commandAvailability: CameraCommandAvailability {
        CameraCommandAvailability(
            activity: camera.activity,
            isRecording: camera.isRecording,
            cameraCount: camera.availableVideoDevices.count,
            hasLastCapture: camera.lastCaptureURL != nil,
            isCapturingPhoto: camera.isCapturingPhoto,
            isTimerCountingDown: camera.isTimerCountingDown,
            isSessionOperational: camera.isSessionRunning
                && !camera.isCameraUnavailable
                && !camera.isPermissionDenied
        )
    }
}

#Preview {
    ContentView()
        .frame(width: 960, height: 680)
}
