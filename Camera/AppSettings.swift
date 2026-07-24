import AppKit
import SwiftUI
import AVFoundation

enum PhotoFormat: String, CaseIterable, Identifiable {
    case heic
    case jpeg
    case proraw

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heic: return "HEIC (High Efficiency)"
        case .jpeg: return "JPEG (Most Compatible)"
        case .proraw: return "Apple ProRAW"
        }
    }

    var detail: String {
        switch self {
        case .heic: return "Smaller file size, requires macOS High Sierra+"
        case .jpeg: return "Larger file size, universally compatible"
        case .proraw: return "Full sensor data for professional editing (Pro models only)"
        }
    }

    var isProRAW: Bool { self == .proraw }
}

enum VideoResolution: String, CaseIterable, Identifiable {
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

    var preset: AVCaptureSession.Preset {
        switch self {
        case .p720: return .hd1280x720
        case .p1080: return .hd1920x1080
        case .p2160: return .hd4K3840x2160
        }
    }

    var is4K: Bool { self == .p2160 }
}

enum VideoFrameRate: Int, CaseIterable, Identifiable {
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

enum VideoFormat: String, CaseIterable, Identifiable {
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
        case .hevc: return "Smaller file size, great quality"
        case .h264: return "Larger file size, universally compatible"
        }
    }

    var codecType: AVVideoCodecType {
        switch self {
        case .hevc: return .hevc
        case .h264: return .h264
        }
    }
}

enum GridType: String, CaseIterable, Identifiable {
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

enum TimerDuration: Int, CaseIterable, Identifiable {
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
}

enum PreserveSetting: String, CaseIterable, Identifiable, Codable {
    case cameraMode
    case creativeControls
    case exposureAdjustment
    case nightMode
    case livePhoto
    case macroControl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cameraMode: return "Camera Mode"
        case .creativeControls: return "Creative Controls"
        case .exposureAdjustment: return "Exposure Adjustment"
        case .nightMode: return "Night Mode"
        case .livePhoto: return "Live Photo"
        case .macroControl: return "Macro Control"
        }
    }
}

struct AppSettings {
    private static let saveDirectoryBookmarkKey = "saveDirectoryBookmark"
    private static let showGridKey = "showGrid"
    private static let gridTypeKey = "gridType"
    private static let showLevelKey = "showLevel"
    private static let photoFormatKey = "photoFormat"
    private static let videoResolutionKey = "videoResolution"
    private static let videoFrameRateKey = "videoFrameRate"
    private static let videoFormatKey = "videoFormat"
    private static let timerDurationKey = "timerDuration"
    private static let hdrEnabledKey = "hdrEnabled"
    private static let preserveSettingsKey = "preserveSettings"
    private static let mirrorFrontCameraKey = "mirrorFrontCamera"
    private static let lensCorrectionKey = "lensCorrection"
    private static let macroControlKey = "macroControl"
    private static let prioritizeFasterShootingKey = "prioritizeFasterShooting"
    private static let sceneDetectionKey = "sceneDetection"
    private static let viewOutsideFrameKey = "viewOutsideFrame"
    private static let photographicStyleKey = "photographicStyle"
    private static let preserveSettingsItemsKey = "preserveSettingsItems"

    static var showGrid: Bool {
        get { UserDefaults.standard.bool(forKey: showGridKey) }
        set { UserDefaults.standard.set(newValue, forKey: showGridKey) }
    }

    static var gridType: GridType {
        get {
            guard let raw = UserDefaults.standard.string(forKey: gridTypeKey) else { return .threeByThree }
            return GridType(rawValue: raw) ?? .threeByThree
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: gridTypeKey) }
    }

    static var showLevel: Bool {
        get { UserDefaults.standard.bool(forKey: showLevelKey) }
        set { UserDefaults.standard.set(newValue, forKey: showLevelKey) }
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

    static var hdrEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: hdrEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: hdrEnabledKey) }
    }

    static var preserveSettings: Bool {
        get { UserDefaults.standard.bool(forKey: preserveSettingsKey) }
        set { UserDefaults.standard.set(newValue, forKey: preserveSettingsKey) }
    }

    static var mirrorFrontCamera: Bool {
        get { UserDefaults.standard.bool(forKey: mirrorFrontCameraKey) }
        set { UserDefaults.standard.set(newValue, forKey: mirrorFrontCameraKey) }
    }

    static var lensCorrection: Bool {
        get { UserDefaults.standard.bool(forKey: lensCorrectionKey) }
        set { UserDefaults.standard.set(newValue, forKey: lensCorrectionKey) }
    }

    static var macroControl: Bool {
        get { UserDefaults.standard.bool(forKey: macroControlKey) }
        set { UserDefaults.standard.set(newValue, forKey: macroControlKey) }
    }

    static var prioritizeFasterShooting: Bool {
        get { UserDefaults.standard.bool(forKey: prioritizeFasterShootingKey) }
        set { UserDefaults.standard.set(newValue, forKey: prioritizeFasterShootingKey) }
    }

    static var sceneDetection: Bool {
        get { UserDefaults.standard.bool(forKey: sceneDetectionKey) }
        set { UserDefaults.standard.set(newValue, forKey: sceneDetectionKey) }
    }

    static var viewOutsideFrame: Bool {
        get { UserDefaults.standard.bool(forKey: viewOutsideFrameKey) }
        set { UserDefaults.standard.set(newValue, forKey: viewOutsideFrameKey) }
    }

    static var photographicStyle: String {
        get { UserDefaults.standard.string(forKey: photographicStyleKey) ?? "Standard" }
        set { UserDefaults.standard.set(newValue, forKey: photographicStyleKey) }
    }

    static var preserveSettingsItems: [PreserveSetting] {
        get {
            guard let data = UserDefaults.standard.data(forKey: preserveSettingsItemsKey),
                  let items = try? JSONDecoder().decode([PreserveSetting].self, from: data) else {
                return [.cameraMode, .creativeControls, .exposureAdjustment]
            }
            return items
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: preserveSettingsItemsKey)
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

            guard url.startAccessingSecurityScopedResource() else {
                return defaultPicturesDirectory()
            }
            return url
        } catch {
            return defaultPicturesDirectory()
        }
    }

    static func defaultPicturesDirectory() -> URL? {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
    }

    @MainActor
    static func pickDirectory() async -> URL? {
        await withCheckedContinuation { continuation in
            let panel = NSOpenPanel()
            panel.title = "Choose Save Location"
            panel.message = "Photos and videos captured in Camera will be saved here."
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
    @State private var saveDirectoryPath = AppSettings.displayPath()
    @State private var statusMessage: String?
    @AppStorage("showGrid") private var showGrid = false
    @AppStorage("gridType") private var gridType = GridType.threeByThree.rawValue
    @AppStorage("showLevel") private var showLevel = false
    @AppStorage("photoFormat") private var photoFormat = PhotoFormat.heic.rawValue
    @AppStorage("videoResolution") private var videoResolution = VideoResolution.p1080.rawValue
    @AppStorage("videoFrameRate") private var videoFrameRate = VideoFrameRate.fps30.rawValue
    @AppStorage("videoFormat") private var videoFormat = VideoFormat.hevc.rawValue
    @AppStorage("timerDuration") private var timerDuration = TimerDuration.off.rawValue
    @AppStorage("hdrEnabled") private var hdrEnabled = false
    @AppStorage("preserveSettings") private var preserveSettings = false
    @AppStorage("mirrorFrontCamera") private var mirrorFrontCamera = true
    @AppStorage("lensCorrection") private var lensCorrection = true
    @AppStorage("macroControl") private var macroControl = false
    @AppStorage("prioritizeFasterShooting") private var prioritizeFasterShooting = false
    @AppStorage("sceneDetection") private var sceneDetection = true
    @AppStorage("viewOutsideFrame") private var viewOutsideFrame = false
    @AppStorage("photographicStyle") private var photographicStyle = "Standard"
    @State private var preserveSettingsItems = AppSettings.preserveSettingsItems

    private let photographicStyles = ["Standard", "Rich Contrast", "Vibrant", "Warm", "Cool"]

    var body: some View {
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
                    Button("Choose...") {
                        Task { await chooseFolder() }
                    }

                    Button("Reset to Pictures") {
                        AppSettings.clearSaveDirectory()
                        refreshPath()
                        statusMessage = "Saving to your Pictures folder."
                    }

                    Button("Reveal in Finder") {
                        revealSaveFolder()
                    }
                    .disabled(AppSettings.saveDirectoryURL == nil)
                }
            }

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
                        Text(duration.title).tag(String(duration.rawValue))
                    }
                }

                Toggle("HDR (High Dynamic Range)", isOn: $hdrEnabled)
                    .help("Automatically blend multiple exposures for better highlight and shadow detail")

                Toggle("Lens Correction", isOn: $lensCorrection)
                    .help("Automatically correct lens distortion for ultra-wide and front cameras")

                Toggle("Macro Control", isOn: $macroControl)
                    .help("Show button to manually toggle macro mode when close to subject")

                Toggle("Prioritize Faster Shooting", isOn: $prioritizeFasterShooting)
                    .help("Reduce processing time for faster capture (may reduce quality)")

                Toggle("Scene Detection", isOn: $sceneDetection)
                    .help("Automatically detect scenes and optimize settings")

                Toggle("View Outside Frame", isOn: $viewOutsideFrame)
                    .help("Show what's outside the frame to help with composition")

                Picker("Photographic Style", selection: $photographicStyle) {
                    ForEach(photographicStyles, id: \.self) { style in
                        Text(style)
                    }
                }
                .help("Choose a tone and warmth style applied at capture")
            }

            Section("Video Capture") {
                Picker("Resolution", selection: $videoResolution) {
                    ForEach(VideoResolution.allCases) { res in
                        Text(res.title).tag(res.rawValue)
                    }
                }

                Picker("Frame Rate", selection: $videoFrameRate) {
                    ForEach(VideoFrameRate.allCases) { rate in
                        Text(rate.title).tag(String(rate.rawValue))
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

                Toggle("Level", isOn: $showLevel)
                    .help("Show horizon level indicator for straight horizons")
            }

            Section("Camera") {
                Toggle("Mirror Front Camera", isOn: $mirrorFrontCamera)
                    .help("Flip selfie preview to match mirror view")

                if preserveSettings {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Preserve Settings")
                            .font(.headline)
                        ForEach(PreserveSetting.allCases) { setting in
                            Toggle(setting.title, isOn: bindingForPreserveSetting(setting))
                        }
                    }
                }
            }

            Section("General") {
                Toggle("Preserve Settings", isOn: $preserveSettings)
                    .help("Remember the last used mode and settings across app launches")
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
        .onAppear(perform: refreshPath)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            refreshPath()
            preserveSettingsItems = AppSettings.preserveSettingsItems
        }
    }

    private func bindingForPreserveSetting(_ setting: PreserveSetting) -> Binding<Bool> {
        Binding(
            get: { preserveSettingsItems.contains(setting) },
            set: { newValue in
                if newValue {
                    preserveSettingsItems.append(setting)
                } else {
                    preserveSettingsItems.removeAll { $0 == setting }
                }
                AppSettings.preserveSettingsItems = preserveSettingsItems
            }
        )
    }

    private func refreshPath() {
        saveDirectoryPath = AppSettings.displayPath()
    }

    private func chooseFolder() async {
        guard let picked = await AppSettings.pickDirectory() else { return }

        do {
            try AppSettings.setSaveDirectoryURL(picked)
            refreshPath()
            statusMessage = "Save location updated."
        } catch {
            statusMessage = "Could not save that location: \(error.localizedDescription)"
        }
    }

    private func revealSaveFolder() {
        guard let url = AppSettings.saveDirectoryURL else { return }
        NSWorkspace.shared.open(url)
    }
}

#Preview {
    SettingsView()
}