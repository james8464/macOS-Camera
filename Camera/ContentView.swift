import SwiftUI
import AppKit
import AVFoundation
import Combine

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var showingRecents = false
    @State private var selectedMode: CameraMode = .photo
    @State private var selectedDeviceID: String?
    @State private var saveDirectoryPath = AppSettings.displayPath()
    @State private var showGrid = AppSettings.showGrid
    @State private var gridType = AppSettings.gridType
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showTimerCountdown = false
    @State private var timerCount = 0
    @State private var isSessionReady = false
    @State private var isTorchOn = false
    @State private var timerDuration = AppSettings.timerDuration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            CameraPreviewView(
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
        }
        .background(CameraTheme.background)
        .onDisappear { camera.cancelTimer() }
        .task {
            await camera.start()
            syncSelectedDevice()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let newGrid = AppSettings.showGrid
            let newGridType = AppSettings.gridType
            let newTimerDuration = AppSettings.timerDuration
            let newPath = AppSettings.displayPath()

            let gridChanged = newGrid != showGrid || newGridType != gridType
            showGrid = newGrid
            gridType = newGridType
            timerDuration = newTimerDuration
            saveDirectoryPath = newPath

            if gridChanged {
                camera.errorMessage = nil
                showError = false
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
                    ControlButton(systemName: isTorchOn ? "bolt.fill" : "bolt.slash.fill", action: {
                        toggleTorch()
                    }, isActive: isTorchOn)
                    .accessibilityLabel(isTorchOn ? "Edge Light on" : "Edge Light off")
                    .accessibilityHint("Double tap to toggle edge light")

                    ControlButton(systemName: "timer", action: {
                        cycleTimerDuration()
                    }, isActive: timerDuration != .off)
                    .accessibilityLabel("Timer: \(timerDuration.title)")
                    .accessibilityHint("Double tap to cycle timer duration")
                }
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
                    .background(CameraTheme.controlBackground, in: Circle())
                    .overlay(Circle().stroke(CameraTheme.controlStroke, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Controls

    private var recordingIndicator: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(CameraTheme.recordFill)
                .frame(width: 10, height: 10)
                .opacity(camera.isRecording ? 1 : 0.5)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                    value: camera.isRecording
                )

            Text(formattedRecordingDuration)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(CameraTheme.controlForeground)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.5), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Recording: \(formattedRecordingDuration)")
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
        .accessibilityLabel("Switch camera")
        .accessibilityHint("Double tap to cycle between available cameras")
    }

    private var galleryButton: some View {
        Button {
            if let latest = camera.lastCaptureURL { reveal([latest]) }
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
        .accessibilityHint("Press Command-Y to choose from this session.")
        .help("Show latest in Finder. Right-click or press ⌘Y for recent captures.")
        .overlay(alignment: .bottomTrailing) {
            if !camera.recentCaptures.isEmpty {
                Button {
                    showingRecents = true
                } label: {
                    Image(systemName: "chevron.up.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, CameraTheme.selectedMode)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recent captures")
                .help("Recent captures (⌘Y)")
                .keyboardShortcut("y", modifiers: .command)
                .offset(x: 10, y: 10)
            }
        }
        .contextMenu {
            Button("Recent Captures…") { showingRecents = true }
            Button("Show All in Finder") { reveal(Set(camera.recentCaptures)) }
        }
        .popover(isPresented: $showingRecents) {
            RecentCapturesView(files: camera.recentCaptures, reveal: reveal) {
                showingRecents = false
                camera.clearRecents()
            }
        }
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

    // MARK: - Error Handling

    private var persistentErrorOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: camera.isPermissionDenied ? "lock.shield.fill" : "camera.fill")
                .font(.system(size: 48))
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityHidden(true)

            if camera.isPermissionDenied {
                Text("Camera Access Required")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)

                Text("Camera needs access to your camera to take photos and videos. Please allow access in System Settings → Privacy & Security → Camera.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)

                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityLabel("Open System Settings to grant camera access")
            } else {
                Text("No Camera Available")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)

                if let message = camera.errorMessage {
                    Text(message)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 360)
                } else {
                    Text("No camera was found on this Mac. Connect a camera and reopen the app.")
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
            .accessibilityElement(children: .combine)

            Spacer()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .animation(
            reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8),
            value: showError
        )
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
        switch selectedMode {
        case .photo:
            _ = await camera.capturePhoto()
        case .video:
            if camera.isRecording {
                await camera.stopRecording()
            } else {
                let accessStatus = MediaSaveLocation.checkAccess()
                if accessStatus.hasPermission {
                    let directory = MediaSaveLocation.currentDirectoryURL()
                    if let directory {
                        _ = await camera.startRecording(to: directory)
                    } else {
                        camera.errorMessage = "No save location set. Open Settings and choose a folder to save photos and videos."
                    }
                } else {
                    camera.errorMessage = accessStatus.errorMessage
                }
            }
        }
    }

    private func toggleTorch() {
        guard let device = camera.activeVideoDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = isTorchOn ? .off : .on
            device.unlockForConfiguration()
            isTorchOn.toggle()
        } catch {
            camera.errorMessage = "Could not toggle flash: \(error.localizedDescription)"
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

    private func reveal(_ selection: Set<URL>) {
        showingRecents = false
        let available = camera.availableCaptures(selection)
        if !available.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(available)
        }
    }

    private var currentDeviceName: String {
        camera.availableVideoDevices.first(where: { $0.uniqueID == selectedDeviceID })?.localizedName
            ?? camera.activeVideoDevice?.localizedName
            ?? "Camera"
    }

    private var shutterAccessibilityLabel: String {
        if camera.isTimerCountingDown { return "Cancel countdown" }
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
        guard let device = camera.activeVideoDevice else { return false }
        return device.deviceType == .builtInWideAngleCamera
    }
}

struct ControlButton: View {
    let systemName: String
    let action: () -> Void
    let isActive: Bool
    var accessibilityLabel: String?
    var accessibilityHint: String?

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
        .accessibilityLabel(accessibilityLabel ?? systemName)
        .accessibilityHint(accessibilityHint ?? "")
    }
}

#Preview {
    ContentView()
        .frame(width: 960, height: 680)
}


private struct RecentCapturesView: View {
    let files: [URL]
    let reveal: (Set<URL>) -> Void
    let clear: () -> Void
    @State private var selection: Set<URL> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent captures").font(.headline)
                Spacer()
                Button("Clear List", action: clear)
                    .help("Keep every file and clear this list")
            }
            Text("Up to 12 photos and videos from this session. Clearing the list keeps your files.")
                .foregroundStyle(.secondary)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            List(files, id: \.self, selection: $selection) { url in
                HStack(spacing: 10) {
                    Image(systemName: url.pathExtension.lowercased() == "mov" ? "video" : "photo")
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Text(url.deletingLastPathComponent().lastPathComponent)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .help(url.path)
                .tag(url)
                .contextMenu {
                    Button("Show in Finder") { reveal([url]) }
                    Button("Copy File") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([url as NSURL])
                    }
                }
            }
            .listStyle(.bordered)
            .frame(height: min(300, CGFloat(files.count) * 48 + 12))
            HStack {
                Button("Select All") { selection = Set(files) }
                Spacer()
                Button(selection.isEmpty ? "Show Latest in Finder" : "Show Selected in Finder") {
                    reveal(selection.isEmpty ? Set(files.prefix(1)) : selection)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(files.isEmpty)
            }
        }
        .onChange(of: files) { _, current in selection.formIntersection(current) }
        .padding()
        .frame(width: 370)
    }
}
