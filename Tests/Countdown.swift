import SwiftUI
import AppKit
@main struct Review {
    @MainActor static func main() async throws {
        let camera = CameraManager()
        let task = Task { await camera.startTimer(duration: 1) }
        while !camera.isTimerCountingDown { await Task.yield() }
        task.cancel()
        let didFire = await task.value
        print("cancelled countdown proceeds:", didFire)
        guard !didFire else { exit(1) }
        let old = Task { await camera.startTimer(duration: 3) }
        while !camera.isTimerCountingDown { await Task.yield() }
        camera.cancelTimer()
        let normal = await camera.startTimer(duration: 1)
        let stale = await old.value
        precondition(normal && !stale && camera.timerCount == 0 && !camera.isTimerCountingDown)
        print("Countdown checks passed")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = (0..<14).map { folder.appendingPathComponent("\($0).jpg") }
        for file in files {
            try Data([1]).write(to: file)
            camera.registerCapture(at: file)
        }
        precondition(camera.recentCaptures == Array(files.suffix(12).reversed()))
        camera.registerCapture(at: files[3])
        precondition(camera.lastCaptureURL == files[3] && Set(camera.recentCaptures).count == 12)
        try FileManager.default.removeItem(at: files[3])
        try FileManager.default.removeItem(at: files[5])
        let visible = camera.availableCaptures([files[3], files[13], files[11], files[0]])
        precondition(visible == [files[13], files[11]] && camera.lastCaptureURL == files[13])
        precondition(camera.errorMessage != nil && camera.recentCaptures.contains(files[5]))
        camera.clearRecents()
        precondition(camera.lastCaptureURL == nil && camera.recentCaptures.isEmpty)
        precondition(FileManager.default.fileExists(atPath: files[13].path))
        print("Capture history checks passed")
    }
}
