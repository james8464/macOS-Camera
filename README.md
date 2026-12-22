# Camera for macOS

Camera is a SwiftUI app for taking photos and recording video on a Mac. Pick a save folder, line up the shot with the grid and set a timer. You can open the latest capture in Finder from the viewfinder.

| Photo controls | Capture settings |
| --- | --- |
| ![Photo mode with shutter, timer and camera controls](Images/photo.png) | ![Folder, format, timer and resolution settings](Images/settings.png) |

These are offline renders of the SwiftUI views with a placeholder preview and example folder. No camera footage was captured.

## Run

Open `Camera.xcodeproj` in Xcode. Select Camera and run on a Mac with macOS 26.5 or later. Select a local signing team if required. Grant camera access to preview and microphone access for audio. Check the destination under Settings before recording.

Set a delay in Photo mode and press the shutter. Press it again during the countdown to cancel. Start a second timer straight away. The first timer should never trigger the shutter.

## Verify the countdown

Run from the repository root with the Xcode toolchain. This test exercises cancellation during sleep, restart and normal completion without starting a capture session.

```sh
swiftc -default-isolation MainActor -swift-version 5 -parse-as-library Camera/{AppSettings,CameraManager,CameraPreviewView,CameraTheme,ContentView,ModePickerView}.swift Tests/Countdown.swift -o /tmp/camera-countdown
/tmp/camera-countdown
```
