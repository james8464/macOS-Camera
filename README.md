# Camera for macOS

Camera is a small Mac app for taking photos and recording video. Pick a folder before you start, line up the shot using the grid and set a timer if you need a few seconds to get into position.

If you’ve recorded the same thing five times, press **⌘Y** to see your recent takes. Select the ones you want and open them together in Finder.

| Photo controls | Capture settings |
| --- | --- |
| ![Photo mode with shutter, timer and camera controls](Images/photo.png) | ![Folder, format, timer and resolution settings](Images/settings.png) |

The screenshots use a placeholder image in place of a live camera feed.

## Run

Open `Camera.xcodeproj` in Xcode. Select Camera and run on a Mac with macOS 26.5 or later. Select a local signing team if required. Grant camera access to preview and microphone access for audio. Check the destination under Settings before recording.

Set a delay in Photo mode and press the shutter. Press it again during the countdown to cancel. Start a second timer straight away. The first timer should never trigger the shutter.

## Find a few takes

Click the gallery button to show the last shot in Finder. If you took a few versions, press **⌘Y** or click the yellow arrow. Choose the takes you want with ⌘-click and show them together in Finder. Right-click one to copy the file into another app.

The list remembers the last 12 files in this window. It starts empty and never scans your Pictures folder. Clear List only forgets the entries. If a file has moved, Camera still reveals the other files you selected.

## Verify the countdown and capture history

Run from the repository root with the Xcode toolchain. This test exercises cancellation during sleep, restart and normal completion without starting a capture session. It also uses temporary files to check ordering, duplicate captures, the 12-file limit, missing files and clearing the list.

```sh
swiftc -default-isolation MainActor -swift-version 5 -parse-as-library Camera/{AppSettings,CameraManager,CameraPreviewView,CameraTheme,ContentView,ModePickerView}.swift Tests/Countdown.swift -o /tmp/camera-countdown
/tmp/camera-countdown
```
