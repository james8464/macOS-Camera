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
                shouldMirror: isBuiltInCamera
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

                if camera.isRecording || showTimerCountdown {
                    recordingIndicator
                        .padding(.bottom, 16)
                }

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
                Menu {
                    ForEach(camera.availableVideoDevices, id: \.uniqueID) { device in
                        Button(device.localizedName) {
                            selectedDeviceID = device.uniqueID
                        }
                    }
                } label: {
                    Label(currentDeviceName, systemImage: "camera.rotate")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CameraTheme.controlForeground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(CameraTheme.controlBackground, in: Capsule())
                        .overlay(Capsule().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(isCaptureBusy)
                .accessibilityLabel("Select camera: \(currentDeviceName)")
            } else {
                Text(currentDeviceName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground.opacity(0.8))
                    .accessibilityLabel("Active camera: \(currentDeviceName)")
            }

            Spacer()

            if selectedMode == .photo {
                HStack(spacing: 8) {
                    if camera.systemEffects.hasSupportedEffects {
                        systemEffectsMenu
                    }

                    timerControl
                }
            } else if !camera.isRecording {
                HStack(spacing: 8) {
                    if camera.systemEffects.hasSupportedEffects {
                        systemEffectsMenu
                    }

                    Text(AppSettings.videoResolution.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CameraTheme.controlForeground.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(CameraTheme.controlBackground, in: Capsule())
                        .accessibilityLabel("Video resolution: \(AppSettings.videoResolution.title)")
                }
            }

            SettingsLink {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground)
                    .frame(width: 44, height: 44)
                    .background(CameraTheme.controlBackground, in: Circle())
                    .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Controls

    private var timerControl: some View {
        Button {
            cycleTimerDuration()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: 17, weight: .semibold))

                Text(timerDuration.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(timerDuration == .off ? CameraTheme.controlForeground : CameraTheme.selectedMode)
            .frame(minWidth: 64, minHeight: 44)
            .padding(.horizontal, 8)
            .background(CameraTheme.controlBackground, in: Capsule())
            .overlay(Capsule().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Timer: \(timerDuration.title)")
        .accessibilityHint("Cycles through the available timer durations")
    }

    private var systemEffectsMenu: some View {
        Menu {
            systemEffectRow("Portrait", supported: camera.systemEffects.portraitSupported, active: camera.systemEffects.portraitActive)
            systemEffectRow("Studio Light", supported: camera.systemEffects.studioLightSupported, active: camera.systemEffects.studioLightActive)
            systemEffectRow("Center Stage", supported: camera.systemEffects.centerStageSupported, active: camera.systemEffects.centerStageActive)
            if #available(macOS 26.2, *) {
                systemEffectRow("Edge Light", supported: camera.systemEffects.edgeLightSupported, active: camera.systemEffects.edgeLightActive)
            }
            Divider()
            Text("Change video effects in Control Center.")
        } label: {
            Image(systemName: "camera.filters")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(activeSystemEffect ? CameraTheme.selectedMode : CameraTheme.controlForeground)
                .frame(width: 44, height: 44)
                .background(CameraTheme.controlBackground, in: Circle())
                .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Video Effects")
        .accessibilityHint(systemEffectsAccessibilityHint)
    }

    private func systemEffectRow(_ name: String, supported: Bool, active: Bool) -> some View {
        Label {
            Text(supported ? name : "\(name) (Not available)")
        } icon: {
            Image(systemName: active ? "checkmark" : "minus")
        }
        .disabled(!supported)
    }

    private var activeSystemEffect: Bool {
        camera.systemEffects.portraitActive
            || camera.systemEffects.studioLightActive
            || camera.systemEffects.centerStageActive
            || camera.systemEffects.edgeLightActive
    }

    private var systemEffectsAccessibilityHint: String {
        let activeEffects = [
            camera.systemEffects.portraitActive ? "Portrait" : nil,
            camera.systemEffects.studioLightActive ? "Studio Light" : nil,
            camera.systemEffects.centerStageActive ? "Center Stage" : nil,
            camera.systemEffects.edgeLightActive ? "Edge Light" : nil
        ].compactMap { $0 }
        return activeEffects.isEmpty
            ? "Change supported effects in Control Center"
            : "Active: \(activeEffects.joined(separator: ", ")). Change effects in Control Center"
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
        .background(Color.black.opacity(0.5), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            showTimerCountdown
                ? "Photo timer: \(timerCount) seconds"
                : "Recording: \(formattedRecordingDuration)"
        )
    }

    private var bottomControls: some View {
        VStack(spacing: 20) {
            ModePickerView(selectedMode: $selectedMode, availableModes: camera.availableModes)
                .frame(height: 44)
                .disabled(camera.isRecording || camera.isStartingRecording || camera.isCapturingPhoto || camera.isTimerCountingDown)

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
            Task { await camera.flipCamera() }
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(
                    camera.availableVideoDevices.count > 1
                        ? CameraTheme.controlForeground
                        : CameraTheme.controlForeground.opacity(0.25)
                )
                .frame(width: CameraTheme.controlButtonSize, height: CameraTheme.controlButtonSize)
                .background(CameraTheme.controlBackground, in: Circle())
                .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(camera.availableVideoDevices.count <= 1 || isCaptureBusy)
        .accessibilityLabel("Switch camera")
        .accessibilityHint("Uses the next available camera")
    }

    private var galleryButton: some View {
        Button {
            revealLastCapture()
        } label: {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(CameraTheme.controlForeground)
                .frame(width: CameraTheme.controlButtonSize, height: CameraTheme.controlButtonSize)
                .background(CameraTheme.controlBackground, in: Circle())
                .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(camera.lastCaptureURL == nil)
        .opacity(camera.lastCaptureURL == nil ? 0.4 : 1.0)
        .accessibilityLabel("Open last capture in Finder")
        .accessibilityHint("Shows the most recent photo or video in Finder")
    }

    private var shutterButton: some View {
        Button {
            Task { await handleShutterTap() }
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(CameraTheme.shutterRing, lineWidth: 3)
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
        .keyboardShortcut(.space, modifiers: [])
        .disabled(camera.isStartingRecording || (camera.isCapturingPhoto && !camera.isTimerCountingDown))
        .opacity(camera.isStartingRecording || (camera.isCapturingPhoto && !camera.isTimerCountingDown) ? 0.65 : 1)
        .scaleEffect(isShutterAnimating ? 0.94 : 1.0)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: isShutterAnimating)
        .accessibilityLabel(shutterAccessibilityLabel)
        .accessibilityHint(camera.isTimerCountingDown ? "Cancels the timer" : "")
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

    private func cycleTimerDuration() {
        let durations: [TimerDuration] = [.off, .sec3, .sec5, .sec10]
        if let index = durations.firstIndex(of: timerDuration) {
            let nextIndex = (index + 1) % durations.count
            AppSettings.timerDuration = durations[nextIndex]
            timerDuration = durations[nextIndex]
        } else {
            AppSettings.timerDuration = .off
            timerDuration = .off
        }
    }

    private func revealLastCapture() {
        guard let url = camera.lastCaptureURL else { return }
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            camera.errorMessage = "Camera couldn't find the last capture. It may have been moved or deleted."
            camera.lastCaptureURL = nil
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

    private var isCaptureBusy: Bool {
        camera.isRecording
            || camera.isStartingRecording
            || camera.isCapturingPhoto
            || camera.isTimerCountingDown
    }
}

#Preview {
    ContentView()
        .frame(width: 960, height: 680)
}
