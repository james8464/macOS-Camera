import SwiftUI
import AppKit
import AVFoundation
import Combine

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var selectedMode: CameraMode = .photo
    @State private var selectedDeviceID: String?
    @State private var saveDirectoryPath = AppSettings.displayPath()
    @State private var showGrid = AppSettings.showGrid
    @State private var gridType = AppSettings.gridType
    @State private var showLevel = AppSettings.showLevel
    @State private var levelValue: Double = 0.0
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showTimerCountdown = false
    @State private var timerCount = 0
    @State private var isSessionReady = false

    var body: some View {
        ZStack {
            CameraPreviewView(
                session: camera.session,
                showGrid: showGrid,
                gridType: gridType,
                showLevel: showLevel,
                levelValue: levelValue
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

            if let message = camera.errorMessage, !message.isEmpty {
                errorBanner(message)
            }
        }
        .background(CameraTheme.background)
        .task {
            await camera.start()
            syncSelectedDevice()
            updateSettingsFromAppSettings()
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
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            updateSettingsFromAppSettings()
            saveDirectoryPath = AppSettings.displayPath()
        }
        .onChange(of: camera.errorMessage) { _, error in
            if let error, !error.isEmpty, !showError {
                errorMessage = error
                showError = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    if self.errorMessage == error {
                        self.showError = false
                        self.camera.errorMessage = nil
                    }
                }
            }
        }
    }

    private func updateSettingsFromAppSettings() {
        showGrid = AppSettings.showGrid
        gridType = AppSettings.gridType
        showLevel = AppSettings.showLevel
    }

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
            } else {
                Text(currentDeviceName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground.opacity(0.8))
            }

            Spacer()

            if selectedMode == .photo {
                HStack(spacing: 8) {
                    ControlButton(systemName: "bolt.fill", action: { /* Flash */ }, isActive: false)
                        .help("Flash")
                    ControlButton(systemName: "timer", action: { /* Timer */ }, isActive: AppSettings.timerDuration != .off)
                        .help("Timer")
                    ControlButton(systemName: "camera.filters", action: { /* Filters */ }, isActive: false)
                        .help("Filters")
                }
            } else if !camera.isRecording {
                Text("HD")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CameraTheme.controlForeground.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CameraTheme.controlBackground, in: Capsule())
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
            .help("Settings")
        }
    }

    private var recordingIndicator: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(CameraTheme.recordFill)
                .frame(width: 10, height: 10)
                .opacity(camera.isRecording ? 1 : 0.5)
                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: camera.isRecording)

            Text(formattedRecordingDuration)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(CameraTheme.controlForeground)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.5), in: Capsule())
    }

    private var bottomControls: some View {
        VStack(spacing: 20) {
            ModePickerView(selectedMode: $selectedMode, availableModes: camera.availableModes)
                .frame(height: 44)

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
        .disabled(camera.availableVideoDevices.count <= 1)
        .help("Switch camera")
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
        .help("Open last capture in Finder")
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
        .accessibilityLabel(shutterAccessibilityLabel)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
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
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.top, 80)

            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: showError)
    }

    private func syncSelectedDevice() {
        if let current = camera.selectedDeviceUniqueID {
            selectedDeviceID = current
        } else if let first = camera.availableVideoDevices.first?.uniqueID {
            selectedDeviceID = first
        }
    }

    private func handleShutterTap() async {
        switch selectedMode {
        case .photo:
            if await camera.capturePhoto() == nil, camera.errorMessage == nil {
                camera.errorMessage = "Could not save photo to \(saveDirectoryPath)."
            }
        case .video:
            if camera.isRecording {
                await camera.stopRecording()
            } else if let directory = MediaSaveLocation.currentDirectoryURL() {
                _ = await camera.startRecording(to: directory)
            } else {
                camera.errorMessage = "Choose a save location in Settings before recording."
            }
        }
    }

    private func revealLastCapture() {
        guard let url = camera.lastCaptureURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private var currentDeviceName: String {
        camera.availableVideoDevices.first(where: { $0.uniqueID == selectedDeviceID })?.localizedName
            ?? camera.activeVideoDevice?.localizedName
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
}

struct ControlButton: View {
    let systemName: String
    let action: () -> Void
    let isActive: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isActive ? CameraTheme.selectedMode : CameraTheme.controlForeground)
                .frame(width: 44, height: 44)
                .background(CameraTheme.controlBackground, in: Circle())
                .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
        .frame(width: 960, height: 680)
}