# Camera Native Polish Design

## Goal

Make Camera feel fluid and intentionally designed for macOS while preserving its immersive, full-bleed viewfinder and existing capture behaviour.

## Scope

The polish pass covers the main photo/video capture experience, camera lifecycle feedback, recent-capture feedback, keyboard and menu commands, accessibility state communication, and the Settings window. It does not add editing, zoom, exposure, focus, filters, a media library, or new capture formats.

## Experience Design

### Capture lifecycle

The UI will model camera startup and camera switching explicitly. While the first preview is becoming usable, the viewfinder shows a restrained material status pill and capture controls remain disabled. Switching cameras uses the same stable status treatment instead of leaving controls apparently active over an unavailable feed. The existing preview fade remains motion-sensitive and is retriggered when the active device changes.

Photo capture keeps the existing shutter flash and press animation, then confirms persistence with a transient, non-blocking “Saved to …” status. Video capture reserves space for recording status so starting or stopping recording does not move the lower controls. Recording startup has an in-progress state, and the recording timer remains visible in a stable location.

### Controls and visual hierarchy

The full-bleed preview remains the dominant surface. Top and bottom controls receive a consistent material treatment with semantic foreground colours, hover feedback, pressed feedback, and visible focus behaviour. The controls continue to respect Reduce Motion.

The Photo/Video selector keeps the camera-specific presentation rather than becoming a generic form control, but gains an animated selection capsule/underline so selection is communicated by shape as well as colour. Text uses title case for a more macOS-native tone.

The timer becomes a menu with explicit Off, 3 seconds, 5 seconds, and 10 seconds choices and a checkmark for the current value. The gallery control shows an asynchronously loaded thumbnail for the latest saved capture, falling back to the existing SF Symbol when no capture exists or a thumbnail cannot be produced.

### macOS integration

The app menu gains Camera commands for Photo Mode, Video Mode, Capture/Start/Stop, Switch Camera, and Show Last Capture, with standard shortcuts where practical. Settings continues to use the system Settings scene and Command-comma. Commands dispatch through focused values so they affect the active camera window without coupling the App scene to a particular view instance.

The immersive hidden-title-bar window remains because the preview is the primary content. Controls are kept clear of the traffic-light region and retain tooltips so pointer and keyboard users can discover them.

### Settings

Settings is reorganised into three native tabs: General, Capture, and Viewfinder. General contains save location and remembered-mode preferences. Capture contains photo and video encoding settings. Viewfinder contains grid settings. The default window size should show each tab without requiring the user to scroll through unrelated categories.

Folder actions use a primary Choose button plus a compact secondary menu for Reveal and Reset. Copy changes to “Remember last camera mode” and uses title-case section headings.

### Accessibility

All icon-only controls retain explicit labels and gain useful help text. Selection is no longer communicated by colour alone. Capture, save, countdown, camera switching, and recording state changes expose concise accessibility announcements or live status text. Disabled controls remain distinguishable without relying only on reduced opacity. Existing Reduce Motion behaviour is preserved.

## Architecture

- `CameraManager` remains the source of capture truth and publishes explicit lifecycle/status state plus the last capture URL.
- `ContentView` coordinates the capture surface and exposes focused command actions.
- Small SwiftUI views encapsulate the material control style, recent-capture thumbnail, stable status overlay, and tabbed Settings content.
- Pure presentation/state helpers are separated from AVFoundation work so they can be unit tested without camera hardware.
- No third-party dependencies are introduced.

## Error Handling

Existing persistent permission and unavailable-camera overlays remain. Transient operational errors continue to use the dismissible banner. Progress/status overlays never obscure those higher-priority errors. Thumbnail creation failure silently falls back to the gallery symbol because it does not affect the saved capture.

## Testing and Acceptance

- Add a unit-test target if the project does not already have one.
- Unit test pure command availability, timer choices, capture-status presentation, and recent-capture thumbnail state where practical.
- Build the macOS app with warnings treated as errors for project Swift code.
- Exercise launch, Photo/Video switching, timer selection, Settings tabs, keyboard shortcuts, Reduce Motion, and camera switching in the running app.
- Confirm VoiceOver-visible labels and selected traits from the accessibility tree.
- Confirm the Git worktree is clean, commit all intended source/test/spec changes, and push `codex/camera-polish` to `origin` without force-pushing.
