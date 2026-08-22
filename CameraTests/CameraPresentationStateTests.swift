import XCTest
@testable import Camera

final class CameraPresentationStateTests: XCTestCase {
    func testStartingAndSwitchingDisableCaptureWithSpecificStatus() {
        XCTAssertEqual(CameraActivity.starting.presentation.message, "Starting camera…")
        XCTAssertFalse(CameraActivity.starting.presentation.allowsCapture)
        XCTAssertEqual(CameraActivity.switching.presentation.message, "Switching camera…")
        XCTAssertFalse(CameraActivity.switching.presentation.allowsCapture)
    }

    func testReadyAndSavingKeepStableCaptureAvailability() {
        XCTAssertTrue(CameraActivity.ready.presentation.allowsCapture)
        XCTAssertEqual(CameraActivity.saving(folderName: "Pictures").presentation.message,
                       "Saved to Pictures")
        XCTAssertTrue(CameraActivity.saving(folderName: "Pictures").presentation.allowsCapture)
    }

    func testStartingRecordingBlocksCaptureButRecordingAllowsStop() {
        XCTAssertFalse(CameraActivity.startingRecording.presentation.allowsCapture)
        XCTAssertTrue(CameraActivity.recording.presentation.allowsCapture)
    }

    func testReadyPresentationHasNoStatusMessage() {
        XCTAssertNil(CameraActivity.ready.presentation.message)
    }

    func testCommandsRespectBusyAndDeviceState() {
        XCTAssertEqual(CameraCommandAvailability(activity: .ready,
                                                  isRecording: false,
                                                  cameraCount: 2,
                                                  hasLastCapture: true,
                                                  isCapturingPhoto: false,
                                                  isTimerCountingDown: false),
                       .init(canChangeMode: true, canCapture: true,
                             canSwitchCamera: true, canShowLastCapture: true))
        XCTAssertFalse(CameraCommandAvailability(activity: .switching,
                                                  isRecording: false,
                                                  cameraCount: 2,
                                                  hasLastCapture: false,
                                                  isCapturingPhoto: false,
                                                  isTimerCountingDown: false).canCapture)
    }

    func testRecordingAllowsStopButPreventsModeAndCameraChanges() {
        let availability = CameraCommandAvailability(activity: .recording,
                                                      isRecording: true,
                                                      cameraCount: 2,
                                                      hasLastCapture: true,
                                                      isCapturingPhoto: false,
                                                      isTimerCountingDown: false)
        XCTAssertTrue(availability.canCapture)
        XCTAssertFalse(availability.canChangeMode)
        XCTAssertFalse(availability.canSwitchCamera)
    }

    func testCaptureAvailabilityBlocksPhotoCaptureButKeepsTimerCancellationAvailable() {
        let photoCapture = CameraCommandAvailability(activity: .ready,
                                                      isRecording: false,
                                                      cameraCount: 2,
                                                      hasLastCapture: false,
                                                      isCapturingPhoto: true,
                                                      isTimerCountingDown: false)
        XCTAssertFalse(photoCapture.canChangeMode)
        XCTAssertFalse(photoCapture.canCapture)
        XCTAssertFalse(photoCapture.canSwitchCamera)

        let timerCountdown = CameraCommandAvailability(activity: .ready,
                                                        isRecording: false,
                                                        cameraCount: 2,
                                                        hasLastCapture: false,
                                                        isCapturingPhoto: false,
                                                        isTimerCountingDown: true)
        XCTAssertFalse(timerCountdown.canChangeMode)
        XCTAssertTrue(timerCountdown.canCapture)
        XCTAssertFalse(timerCountdown.canSwitchCamera)
    }

    func testStoppingReadySessionPublishesNonReadyActivity() {
        var lifecycle = CameraLifecycleState()
        lifecycle.sessionDidStart(isRunning: true)

        lifecycle.sessionDidStop()

        XCTAssertEqual(lifecycle.activity, .starting)
    }

    func testOlderSwitchCompletionKeepsLatestSwitchActive() {
        var lifecycle = CameraLifecycleState()
        lifecycle.sessionDidStart(isRunning: true)
        let firstSwitch = lifecycle.beginDeviceSwitch()
        let secondSwitch = lifecycle.beginDeviceSwitch()

        lifecycle.completeDeviceSwitch(firstSwitch, sessionIsRunning: true)

        XCTAssertEqual(lifecycle.activity, .switching)
        lifecycle.completeDeviceSwitch(secondSwitch, sessionIsRunning: true)
        XCTAssertEqual(lifecycle.activity, .ready)
    }

    func testTimerMenuTitlesAreExplicit() {
        XCTAssertEqual(TimerDuration.off.menuTitle, "Off")
        XCTAssertEqual(TimerDuration.sec3.menuTitle, "3 seconds")
        XCTAssertEqual(TimerDuration.sec5.menuTitle, "5 seconds")
        XCTAssertEqual(TimerDuration.sec10.menuTitle, "10 seconds")
    }
}
