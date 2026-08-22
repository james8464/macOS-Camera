# Camera Native Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver the approved fluid, accessible, macOS-native polish pass for Camera and push the verified branch to GitHub.

**Architecture:** Add a small pure UI-state layer that converts camera activity into stable presentation state, while `CameraManager` remains responsible for AVFoundation. Compose the capture screen from focused SwiftUI controls, route menu commands through focused values, and split Settings into native tabs without introducing dependencies.

**Tech Stack:** Swift 5, SwiftUI, AppKit, AVFoundation, XCTest, Xcode 17; macOS 14.0 minimum.

**Spec:** `docs/superpowers/specs/2026-08-22-camera-native-polish-design.md`

## Global Constraints

- Preserve the immersive full-bleed viewfinder and existing photo/video capture behaviour.
- Preserve macOS 14.0 as the deployment target.
- Preserve Reduce Motion behaviour and explicit accessibility labels.
- Add no third-party dependencies.
- Do not add editing, zoom, exposure, focus, filters, a media library, or new formats.
- Push `codex/camera-polish` to `origin` without force-pushing.

---

### Task 1: Test target and pure presentation state

**Files:**
- Create: `Camera/CameraPresentationState.swift`
- Create: `CameraTests/CameraPresentationStateTests.swift`
- Modify: `Camera.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: `CameraActivity`, `CameraStatusPresentation`, `CameraCommandAvailability`, and `TimerDuration.menuTitle`.

- [ ] **Step 1: Add the XCTest target and failing tests**

```swift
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

    func testCommandsRespectBusyAndDeviceState() {
        XCTAssertEqual(CameraCommandAvailability(activity: .ready,
                                                  isRecording: false,
                                                  cameraCount: 2,
                                                  hasLastCapture: true),
                       .init(canChangeMode: true, canCapture: true,
                             canSwitchCamera: true, canShowLastCapture: true))
        XCTAssertFalse(CameraCommandAvailability(activity: .switching,
                                                  isRecording: false,
                                                  cameraCount: 2,
                                                  hasLastCapture: false).canCapture)
    }

    func testTimerMenuTitlesAreExplicit() {
        XCTAssertEqual(TimerDuration.off.menuTitle, "Off")
        XCTAssertEqual(TimerDuration.sec3.menuTitle, "3 seconds")
        XCTAssertEqual(TimerDuration.sec10.menuTitle, "10 seconds")
    }
}
```

- [ ] **Step 2: Run the tests and verify they fail because the presentation types do not exist**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS'`

- [ ] **Step 3: Implement the minimal pure state types**

```swift
enum CameraActivity: Equatable {
    case starting, ready, switching, startingRecording, recording
    case saving(folderName: String)
}

struct CameraStatusPresentation: Equatable {
    let message: String?
    let systemImage: String?
    let allowsCapture: Bool
}

struct CameraCommandAvailability: Equatable {
    let canChangeMode: Bool
    let canCapture: Bool
    let canSwitchCamera: Bool
    let canShowLastCapture: Bool

    init(activity: CameraActivity, isRecording: Bool, cameraCount: Int, hasLastCapture: Bool) {
        let busy = activity == .starting || activity == .switching || activity == .startingRecording
        canChangeMode = !busy && !isRecording
        canCapture = !busy
        canSwitchCamera = !busy && !isRecording && cameraCount > 1
        canShowLastCapture = hasLastCapture
    }
}
```

- [ ] **Step 4: Run the full test suite and verify it passes**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS'`

- [ ] **Step 5: Commit**

```bash
git add Camera/CameraPresentationState.swift CameraTests/CameraPresentationStateTests.swift Camera.xcodeproj/project.pbxproj
git commit -m "test(camera): add presentation state coverage"
```

### Task 2: Camera lifecycle, stable status, and capture feedback

**Files:**
- Modify: `Camera/CameraManager.swift`
- Modify: `Camera/CameraPreviewView.swift`
- Modify: `Camera/ContentView.swift`
- Modify: `CameraTests/CameraPresentationStateTests.swift`

**Interfaces:**
- Consumes: `CameraActivity.presentation` and `CameraCommandAvailability`.
- Produces: `CameraManager.activity`, a retriggerable preview transition identity, and transient saved-state feedback.

- [ ] **Step 1: Add failing tests for recording and error-safe presentation transitions**

```swift
func testStartingRecordingBlocksCaptureButRecordingAllowsStop() {
    XCTAssertFalse(CameraActivity.startingRecording.presentation.allowsCapture)
    XCTAssertTrue(CameraActivity.recording.presentation.allowsCapture)
}

func testReadyPresentationHasNoStatusMessage() {
    XCTAssertNil(CameraActivity.ready.presentation.message)
}
```

- [ ] **Step 2: Run the focused tests and verify the new expectations fail**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' -only-testing:CameraTests/CameraPresentationStateTests`

- [ ] **Step 3: Publish activity at the existing AVFoundation boundaries**

Set `.starting` before session configuration, `.ready` only after a running session is published, `.switching` around device reconfiguration, `.startingRecording` around recording startup, `.recording` after the delegate confirms recording, and `.saving(folderName:)` after a photo or movie is persisted. Return to `.ready` after a short cancellable status delay; persistent errors continue to supersede activity presentation.

- [ ] **Step 4: Make preview fade retrigger when the selected device identity changes**

Pass `selectedDeviceUniqueID` into `LiveCameraPreview`; when it changes, set the preview layer opacity to zero and run the existing 0.25-second fade unless Reduce Motion is enabled.

- [ ] **Step 5: Reserve a fixed status slot in `ContentView`**

Render countdown, recording time, startup/switching, starting-recording, and saved confirmation through one fixed-height status container. Disable controls from `CameraCommandAvailability` rather than several divergent Boolean expressions.

- [ ] **Step 6: Run tests and build**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' && xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Debug -destination 'platform=macOS'`

- [ ] **Step 7: Commit**

```bash
git add Camera/CameraManager.swift Camera/CameraPreviewView.swift Camera/ContentView.swift Camera/CameraPresentationState.swift CameraTests/CameraPresentationStateTests.swift
git commit -m "feat(camera): smooth capture lifecycle feedback"
```

### Task 3: Native material controls, timer menu, mode transition, and thumbnail

**Files:**
- Create: `Camera/CameraControls.swift`
- Create: `Camera/RecentCaptureThumbnail.swift`
- Modify: `Camera/ContentView.swift`
- Modify: `Camera/ModePickerView.swift`
- Modify: `Camera/CameraTheme.swift`

**Interfaces:**
- Consumes: `CameraManager.lastCaptureURL`, `TimerDuration.allCases`, and Reduce Motion.
- Produces: `CameraControlButtonStyle`, `TimerMenu`, and `RecentCaptureThumbnail`.

- [ ] **Step 1: Add the timer-title behavioural test from Task 1 for every duration and run it red**

Expected values: `Off`, `3 seconds`, `5 seconds`, `10 seconds`.

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' -only-testing:CameraTests/CameraPresentationStateTests/testTimerMenuTitlesAreExplicit`

- [ ] **Step 2: Implement material hover/press/focus styling**

Create a reusable button style backed by `.regularMaterial`, a semantic border, `configuration.isPressed` scale/opacity, and `onHover` emphasis. Apply it to camera selector, settings, flip, gallery, and timer controls, preserving 44-point minimum targets and `.help` text.

- [ ] **Step 3: Replace timer cycling with a checkmarked menu**

Use `ForEach(TimerDuration.allCases)` menu buttons, show a checkmark beside the current choice, and persist selection through `AppSettings.timerDuration`.

- [ ] **Step 4: Add the motion-sensitive mode selection indicator**

Use a local `@Namespace`, title-case labels, and `matchedGeometryEffect` for a material selection capsule. With Reduce Motion, change selection without animation. Preserve selected accessibility traits.

- [ ] **Step 5: Load and display the latest capture thumbnail**

Use `NSImage(contentsOf:)` off the main actor, return a cropped thumbnail for images, and use an AVFoundation frame generator for movies. On nil or decoding failure, render the existing gallery SF Symbol. Transition the thumbnail with opacity/scale while respecting Reduce Motion.

- [ ] **Step 6: Run the test suite and build**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' && xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Debug -destination 'platform=macOS'`

- [ ] **Step 7: Commit**

```bash
git add Camera/CameraControls.swift Camera/RecentCaptureThumbnail.swift Camera/ContentView.swift Camera/ModePickerView.swift Camera/CameraTheme.swift Camera/AppSettings.swift CameraTests/CameraPresentationStateTests.swift
git commit -m "feat(camera): polish native capture controls"
```

### Task 4: Focused menu commands and keyboard shortcuts

**Files:**
- Create: `Camera/CameraCommands.swift`
- Modify: `Camera/CameraApp.swift`
- Modify: `Camera/ContentView.swift`
- Modify: `CameraTests/CameraPresentationStateTests.swift`

**Interfaces:**
- Consumes: `CameraCommandAvailability`.
- Produces: `FocusedCameraActions`, `FocusedCameraActionsKey`, and `CameraCommands`.

- [ ] **Step 1: Add a failing availability test for recording mode**

```swift
func testRecordingAllowsStopButPreventsModeAndCameraChanges() {
    let availability = CameraCommandAvailability(activity: .recording,
                                                  isRecording: true,
                                                  cameraCount: 2,
                                                  hasLastCapture: true)
    XCTAssertTrue(availability.canCapture)
    XCTAssertFalse(availability.canChangeMode)
    XCTAssertFalse(availability.canSwitchCamera)
}
```

- [ ] **Step 2: Run the focused test and verify it fails for the expected availability branch**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' -only-testing:CameraTests/CameraPresentationStateTests/testRecordingAllowsStopButPreventsModeAndCameraChanges`

- [ ] **Step 3: Implement focused actions and commands**

Expose closures for photo mode, video mode, capture/stop, switch camera, and show last capture. Install them with `.focusedSceneValue`, then add a `CommandMenu("Camera")` using shortcuts Command-1, Command-2, Space, Command-Shift-C, and Command-Shift-O. Disable each command from the matching availability flag.

- [ ] **Step 4: Remove duplicate local keyboard shortcuts and add discoverable help**

Let menu commands own shortcuts, keep button help strings such as `Capture Photo (Space)`, and ensure the active window supplies actions.

- [ ] **Step 5: Run tests and build**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' && xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Debug -destination 'platform=macOS'`

- [ ] **Step 6: Commit**

```bash
git add Camera/CameraCommands.swift Camera/CameraApp.swift Camera/ContentView.swift Camera/CameraPresentationState.swift CameraTests/CameraPresentationStateTests.swift
git commit -m "feat(camera): add native camera commands"
```

### Task 5: Tabbed native Settings and accessibility polish

**Files:**
- Create: `Camera/SettingsView.swift`
- Modify: `Camera/AppSettings.swift`
- Modify: `Camera/ContentView.swift`
- Modify: `Camera.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: existing `AppSettings`, `CameraCapabilitiesStore`, and capture status.
- Produces: `SettingsView` with General, Capture, and Viewfinder tabs.

- [ ] **Step 1: Move `SettingsView` into its own file without changing behaviour and build**

Run: `xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Debug -destination 'platform=macOS'`

- [ ] **Step 2: Split Settings into native tabs**

Use `TabView` with `Label("General", systemImage: "gearshape")`, `Label("Capture", systemImage: "camera")`, and `Label("Viewfinder", systemImage: "viewfinder")`. Give each tab a stable 560-by-420 content frame and avoid a single cross-category scroll view.

- [ ] **Step 3: Simplify folder actions and copy**

Keep `Choose…` visible and move Reveal and Reset into an ellipsis menu. Rename the toggle to `Remember last camera mode`; use title case for headings.

- [ ] **Step 4: Finish accessibility state communication**

Mark the stable status container as a frequently updating status element, ensure mode selection uses shape and selected traits, add help to every icon-only control, and keep motion optional. Do not claim VoiceOver compliance from code alone.

- [ ] **Step 5: Run the full suite and build**

Run: `xcodebuild test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' && xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Debug -destination 'platform=macOS'`

- [ ] **Step 6: Commit**

```bash
git add Camera/SettingsView.swift Camera/AppSettings.swift Camera/ContentView.swift Camera.xcodeproj/project.pbxproj
git commit -m "feat(settings): adopt native tabbed preferences"
```

### Task 6: Visual QA, review, cleanup, and push

**Files:**
- Modify only files needed to fix verified defects.
- Remove internal `.codex-audit/` evidence from the working tree; do not commit it.
- Modify: `docs/superpowers/plans/2026-08-22-camera-native-polish.md` to mark completed checkboxes.

**Interfaces:**
- Consumes: the complete app and test suite.
- Produces: a clean, reviewed, pushed `codex/camera-polish` branch.

- [x] **Step 1: Run automated verification from a clean build directory**

Run: `xcodebuild clean test -project Camera.xcodeproj -scheme Camera -destination 'platform=macOS' && xcodebuild build -project Camera.xcodeproj -scheme Camera -configuration Release -destination 'platform=macOS'`

- [ ] **Step 2: Run the app and inspect the required states**

Inspect startup, Photo, Video, timer menu, recording-start state without actually preserving an unwanted movie, all Settings tabs, hover/press feedback, recent-thumbnail fallback, and accessibility labels. Repeat with Reduce Motion enabled when feasible.

- [ ] **Step 3: Request code review against commit `0d2706c` and fix all Critical or Important findings**

Re-run the full test and build commands after any fix.

- [x] **Step 4: Remove internal audit screenshots and verify the diff**

Run: `git status --short && git diff --check && git diff --stat 0d2706c..HEAD`

- [x] **Step 5: Commit the completed plan and any final fixes**

```bash
git add docs/superpowers/plans/2026-08-22-camera-native-polish.md Camera CameraTests Camera.xcodeproj
git commit -m "docs(camera): record native polish verification"
```

- [ ] **Step 6: Push without force and verify the remote SHA**

```bash
git push origin codex/camera-polish
test "$(git rev-parse HEAD)" = "$(git ls-remote origin refs/heads/codex/camera-polish | cut -f1)"
```
