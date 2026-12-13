# Camera for macOS

Take a timed photo or record a video from a Mac camera. Choose a capture folder, change the framing grid and reveal the last capture in Finder.

| Photo controls | Capture settings |
| --- | --- |
| ![Photo mode with shutter, timer and camera controls](Images/photo.png) | ![Folder, format, timer and resolution settings](Images/settings.png) |

These are offline renders of the SwiftUI views with a placeholder preview and example folder. No camera footage was captured.

## Run

Open `Camera.xcodeproj` in Xcode. Select Camera and run on a Mac with macOS 26.5 or later. Select a local signing team if required. Grant camera access to preview and microphone access for audio. Check the destination under Settings before recording.

Set a delay in Photo mode and press the shutter. Press it again during the countdown to cancel. A cancelled countdown cannot finish a later one.

## Verify the countdown

Run from the repository root with the Xcode toolchain. This test exercises cancellation during sleep, restart and normal completion without starting a capture session.

```sh
swiftc -default-isolation MainActor -swift-version 5 -parse-as-library Camera/{AppSettings,CameraManager,CameraPreviewView,CameraTheme,ContentView,ModePickerView}.swift Tests/Countdown.swift -o /tmp/camera-countdown
/tmp/camera-countdown
```
