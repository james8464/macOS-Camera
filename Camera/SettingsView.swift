import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject private var capabilities = CameraCapabilitiesStore.shared
    @State private var saveDirectoryPath = AppSettings.displayPath()
    @State private var statusMessage: String?
    @State private var gridType = AppSettings.gridType.rawValue
    @AppStorage("photoFormat") private var photoFormat = PhotoFormat.heic.rawValue
    @AppStorage("videoResolution") private var videoResolution = VideoResolution.p1080.rawValue
    @AppStorage("videoFrameRate") private var videoFrameRate = VideoFrameRate.fps30.rawValue
    @AppStorage("videoFormat") private var videoFormat = VideoFormat.hevc.rawValue
    @AppStorage("timerDuration") private var timerDuration = TimerDuration.off.rawValue
    @AppStorage("preserveSettings") private var preserveSettings = false

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            captureTab
                .tabItem {
                    Label("Capture", systemImage: "camera")
                }

            viewfinderTab
                .tabItem {
                    Label("Viewfinder", systemImage: "viewfinder")
                }
        }
        .onAppear {
            refreshPath()
            normalizeVideoSettings()
        }
        .onChange(of: capabilities.video) { _, _ in
            normalizeVideoSettings()
        }
    }

    private var generalTab: some View {
        Form {
            Section("Save Location") {
                LabeledContent("Folder") {
                    Text(saveDirectoryPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                        .help(saveDirectoryPath)
                }

                HStack {
                    Button("Choose…") {
                        Task { await chooseFolder() }
                    }

                    Menu {
                        Button("Reveal in Finder") {
                            revealSaveFolder()
                        }
                        .disabled(AppSettings.saveDirectoryURL == nil)

                        Divider()

                        Button("Reset to Pictures") {
                            AppSettings.clearSaveDirectory()
                            refreshPath()
                            statusMessage = "Photos and videos will be saved to Pictures."
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Save Location Actions")
                    .help("Reveal or reset the save location")
                }
            }

            Section("General") {
                Toggle("Remember last camera mode", isOn: $preserveSettings)
                    .help("Open in the last-used Photo or Video mode")
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 560, height: 420)
    }

    private var captureTab: some View {
        Form {
            Section("Photo Capture") {
                Picker("Format", selection: $photoFormat) {
                    ForEach(PhotoFormat.allCases) { format in
                        Text(format.title).tag(format.rawValue)
                    }
                }

                Text(PhotoFormat(rawValue: photoFormat)?.detail ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Timer", selection: $timerDuration) {
                    ForEach(TimerDuration.allCases) { duration in
                        Text(duration.title).tag(duration.rawValue)
                    }
                }
            }

            Section("Video Capture") {
                Picker("Resolution", selection: $videoResolution) {
                    ForEach(VideoResolution.allCases) { res in
                        Text(res.title)
                            .tag(res.rawValue)
                            .disabled(!capabilities.video.supports(res))
                            .help(capabilities.video.supports(res) ? "" : "Not supported by the active camera")
                    }
                }

                Picker("Frame Rate", selection: $videoFrameRate) {
                    ForEach(VideoFrameRate.allCases) { rate in
                        Text(rate.title)
                            .tag(rate.rawValue)
                            .disabled(!capabilities.video.supports(rate, at: selectedResolution))
                            .help(capabilities.video.supports(rate, at: selectedResolution) ? "" : "Not supported at this resolution")
                    }
                }

                Picker("Format", selection: $videoFormat) {
                    ForEach(VideoFormat.allCases) { format in
                        Text(format.title).tag(format.rawValue)
                    }
                }

                Text(VideoFormat(rawValue: videoFormat)?.detail ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 560, height: 420)
    }

    private var viewfinderTab: some View {
        Form {
            Section("Viewfinder") {
                Picker("Grid", selection: $gridType) {
                    ForEach(GridType.allCases) { type in
                        Label(type.title, systemImage: type.icon).tag(type.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: gridType) { _, value in
                    AppSettings.gridType = GridType(rawValue: value) ?? .off
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 560, height: 420)
    }

    private func refreshPath() {
        saveDirectoryPath = AppSettings.displayPath()
    }

    private var selectedResolution: VideoResolution {
        VideoResolution(rawValue: videoResolution) ?? .p1080
    }

    private func normalizeVideoSettings() {
        let videoCapabilities = capabilities.video
        guard videoCapabilities.isAvailable,
              let resolution = videoCapabilities.preferredResolution(fallingBackFrom: selectedResolution)
        else { return }

        if videoResolution != resolution.rawValue {
            videoResolution = resolution.rawValue
        }

        let frameRate = VideoFrameRate(rawValue: videoFrameRate) ?? .fps30
        if let supportedFrameRate = videoCapabilities.preferredFrameRate(
            fallingBackFrom: frameRate,
            at: resolution
        ), videoFrameRate != supportedFrameRate.rawValue {
            videoFrameRate = supportedFrameRate.rawValue
        }
    }

    private func chooseFolder() async {
        guard let picked = await AppSettings.pickDirectory() else { return }

        do {
            try AppSettings.setSaveDirectoryURL(picked)
            refreshPath()
            statusMessage = "Save location changed."
        } catch {
            statusMessage = "Camera couldn't use that folder: \(error.localizedDescription)"
        }
    }

    private func revealSaveFolder() {
        guard let url = AppSettings.saveDirectoryURL else {
            statusMessage = "Camera can't access the save folder. Choose another folder."
            return
        }
        let access = SaveDirectoryAccess.perform(
            scope: AppSettings.saveDirectoryAccessScope(for: url)
        ) {
            NSWorkspace.shared.open(url)
        }
        if !access.value {
            statusMessage = access.disposition == .unavailable
                ? "Camera can't access “\(url.lastPathComponent)” anymore. Choose the folder again."
                : "Finder couldn't open “\(url.lastPathComponent)”."
        }
    }
}

#Preview {
    SettingsView()
}
