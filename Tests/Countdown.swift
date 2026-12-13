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
    }
}
