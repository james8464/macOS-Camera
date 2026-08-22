import AppKit
import SwiftUI
import AVFoundation
import Combine
import Darwin

enum PhotoFormat: String, CaseIterable, Identifiable, Sendable {
    case heic
    case jpeg

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heic: return "HEIC (High Efficiency)"
        case .jpeg: return "JPEG (Most Compatible)"
        }
    }

    var detail: String {
        switch self {
        case .heic: return "Uses less storage at similar quality. Best supported on Apple devices."
        case .jpeg: return "Uses more storage, but opens in almost any app."
        }
    }
}

enum VideoResolution: String, CaseIterable, Identifiable, Sendable {
    case p720
    case p1080
    case p2160

    var id: String { rawValue }

    var title: String {
        switch self {
        case .p720: return "720p HD"
        case .p1080: return "1080p HD"
        case .p2160: return "4K"
        }
    }

    nonisolated var preset: AVCaptureSession.Preset {
        switch self {
        case .p720: return .hd1280x720
        case .p1080: return .hd1920x1080
        case .p2160: return .hd4K3840x2160
        }
    }

}

enum VideoFrameRate: Int, CaseIterable, Identifiable, Sendable {
    case fps24 = 24
    case fps25 = 25
    case fps30 = 30
    case fps60 = 60

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .fps24: return "24 fps (Cinematic)"
        case .fps25: return "25 fps (PAL)"
        case .fps30: return "30 fps"
        case .fps60: return "60 fps (Smooth)"
        }
    }
}

enum VideoFormat: String, CaseIterable, Identifiable, Sendable {
    case hevc
    case h264

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hevc: return "HEVC (High Efficiency)"
        case .h264: return "H.264 (Most Compatible)"
        }
    }

    var detail: String {
        switch self {
        case .hevc: return "Uses less storage at similar quality."
        case .h264: return "Uses more storage, but works with more apps and devices."
        }
    }

    nonisolated var codecType: AVVideoCodecType {
        switch self {
        case .hevc: return .hevc
        case .h264: return .h264
        }
    }
}

struct VideoCaptureCapabilities: Equatable, Sendable {
    let cameraName: String?
    let supportedResolutions: Set<VideoResolution>
    let supportedFrameRates: [VideoResolution: Set<VideoFrameRate>]

    static let unavailable = VideoCaptureCapabilities(
        cameraName: nil,
        supportedResolutions: [],
        supportedFrameRates: [:]
    )

    var isAvailable: Bool {
        cameraName != nil
    }

    func supports(_ resolution: VideoResolution) -> Bool {
        supportedResolutions.contains(resolution)
    }

    func supports(_ frameRate: VideoFrameRate, at resolution: VideoResolution) -> Bool {
        supportedFrameRates[resolution]?.contains(frameRate) == true
    }

    func preferredResolution(fallingBackFrom resolution: VideoResolution) -> VideoResolution? {
        supports(resolution) ? resolution : [.p1080, .p720, .p2160].first(where: supports)
    }

    func preferredFrameRate(
        fallingBackFrom frameRate: VideoFrameRate,
        at resolution: VideoResolution
    ) -> VideoFrameRate? {
        supports(frameRate, at: resolution)
            ? frameRate
            : [.fps30, .fps25, .fps24, .fps60].first { supports($0, at: resolution) }
    }
}

@MainActor
final class CameraCapabilitiesStore: ObservableObject {
    static let shared = CameraCapabilitiesStore()

    @Published private(set) var video = VideoCaptureCapabilities.unavailable

    func update(video capabilities: VideoCaptureCapabilities) {
        video = capabilities
    }
}

enum GridType: String, CaseIterable, Identifiable, Sendable {
    case off
    case threeByThree
    case square
    case goldenRatio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .threeByThree: return "3 × 3"
        case .square: return "Square"
        case .goldenRatio: return "Golden Ratio"
        }
    }

    var icon: String {
        switch self {
        case .off: return "grid"
        case .threeByThree: return "grid"
        case .square: return "square.grid.3x3"
        case .goldenRatio: return "seal"
        }
    }
}

enum TimerDuration: Int, CaseIterable, Identifiable, Sendable {
    case off = 0
    case sec3 = 3
    case sec5 = 5
    case sec10 = 10

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .sec3: return "3s"
        case .sec5: return "5s"
        case .sec10: return "10s"
        }
    }

    var menuTitle: String {
        switch self {
        case .off: return "Off"
        case .sec3: return "3 seconds"
        case .sec5: return "5 seconds"
        case .sec10: return "10 seconds"
        }
    }
}

struct AppSettings {
    private static let saveDirectoryBookmarkKey = "saveDirectoryBookmark"
    private static let gridTypeKey = "gridType"
    private static let photoFormatKey = "photoFormat"
    private static let videoResolutionKey = "videoResolution"
    private static let videoFrameRateKey = "videoFrameRate"
    private static let videoFormatKey = "videoFormat"
    private static let timerDurationKey = "timerDuration"
    private static let preserveSettingsKey = "preserveSettings"
    private static let selectedModeKey = "selectedMode"

    static var showGrid: Bool {
        gridType != .off
    }

    static var gridType: GridType {
        get {
            guard let raw = UserDefaults.standard.string(forKey: gridTypeKey) else {
                return UserDefaults.standard.bool(forKey: "showGrid") ? .threeByThree : .off
            }
            return GridType(rawValue: raw) ?? .threeByThree
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: gridTypeKey) }
    }

    static var photoFormat: PhotoFormat {
        get {
            guard let raw = UserDefaults.standard.string(forKey: photoFormatKey) else { return .heic }
            return PhotoFormat(rawValue: raw) ?? .heic
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: photoFormatKey) }
    }

    static var videoResolution: VideoResolution {
        get {
            guard let raw = UserDefaults.standard.string(forKey: videoResolutionKey) else { return .p1080 }
            return VideoResolution(rawValue: raw) ?? .p1080
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: videoResolutionKey) }
    }

    static var videoFrameRate: VideoFrameRate {
        get {
            let raw = UserDefaults.standard.integer(forKey: videoFrameRateKey)
            return VideoFrameRate(rawValue: raw) ?? .fps30
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: videoFrameRateKey) }
    }

    static var videoFormat: VideoFormat {
        get {
            guard let raw = UserDefaults.standard.string(forKey: videoFormatKey) else { return .hevc }
            return VideoFormat(rawValue: raw) ?? .hevc
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: videoFormatKey) }
    }

    static var timerDuration: TimerDuration {
        get {
            let raw = UserDefaults.standard.integer(forKey: timerDurationKey)
            return TimerDuration(rawValue: raw) ?? .off
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: timerDurationKey) }
    }

    static var preserveSettings: Bool {
        get { UserDefaults.standard.bool(forKey: preserveSettingsKey) }
        set { UserDefaults.standard.set(newValue, forKey: preserveSettingsKey) }
    }

    static var selectedMode: CameraMode {
        get {
            guard preserveSettings,
                  let rawValue = UserDefaults.standard.string(forKey: selectedModeKey)
            else { return .photo }
            return CameraMode(rawValue: rawValue) ?? .photo
        }
        set {
            if preserveSettings {
                UserDefaults.standard.set(newValue.rawValue, forKey: selectedModeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: selectedModeKey)
            }
        }
    }

    static var saveDirectoryURL: URL? {
        resolveBookmark()
    }

    static func displayPath() -> String {
        if let url = saveDirectoryURL {
            return url.path
        }
        return defaultPicturesDirectory()?.path ?? "Pictures"
    }

    static func setSaveDirectoryURL(_ url: URL) throws {
        let bookmarkData = try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        UserDefaults.standard.set(bookmarkData, forKey: saveDirectoryBookmarkKey)
    }

    static func clearSaveDirectory() {
        UserDefaults.standard.removeObject(forKey: saveDirectoryBookmarkKey)
    }

    static func resolveBookmark() -> URL? {
        guard let bookmarkData = UserDefaults.standard.data(forKey: saveDirectoryBookmarkKey) else {
            return defaultPicturesDirectory()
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
                try setSaveDirectoryURL(url)
            }

            return url
        } catch {
            return defaultPicturesDirectory()
        }
    }

    static func defaultPicturesDirectory() -> URL? {
        guard let passwordEntry = getpwuid(getuid()),
              let homeDirectory = passwordEntry.pointee.pw_dir
        else { return nil }

        return URL(fileURLWithPath: String(cString: homeDirectory), isDirectory: true)
            .appendingPathComponent("Pictures", isDirectory: true)
    }

    @MainActor
    static func pickDirectory() async -> URL? {
        await withCheckedContinuation { continuation in
            let panel = NSOpenPanel()
            panel.title = "Choose save location"
            panel.message = "Choose where Camera saves new photos and videos."
            panel.prompt = "Choose"
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
            panel.directoryURL = saveDirectoryURL ?? defaultPicturesDirectory()

            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }
    }
}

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
        Form {
            Section("Save location") {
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

                    Button("Reset to Pictures") {
                        AppSettings.clearSaveDirectory()
                        refreshPath()
                        statusMessage = "Photos and videos will be saved to Pictures."
                    }

                    Button("Reveal in Finder") {
                        revealSaveFolder()
                    }
                    .disabled(AppSettings.saveDirectoryURL == nil)
                }
            }

            Section("Photo capture") {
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

            Section("Video capture") {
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

            Section("General") {
                Toggle("Preserve camera mode", isOn: $preserveSettings)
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
        .frame(minWidth: 560, minHeight: 580)
        .onAppear {
            refreshPath()
            normalizeVideoSettings()
        }
        .onChange(of: capabilities.video) { _, _ in
            normalizeVideoSettings()
        }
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
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        if !NSWorkspace.shared.open(url) {
            statusMessage = "Finder couldn't open “\(url.lastPathComponent)”."
        }
    }
}

#Preview {
    SettingsView()
}
