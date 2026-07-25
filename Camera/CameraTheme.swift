import SwiftUI

enum CameraTheme {
    // Background
    static let background = Color.black

    // Gradients
    static var topGradient: some View {
        LinearGradient(colors: [Color.black.opacity(0.65), Color.clear], startPoint: .top, endPoint: .bottom)
    }

    static var bottomGradient: some View {
        LinearGradient(colors: [Color.clear, Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
    }

    // Controls
    static let controlForeground = Color.white
    static let controlBackground = Color.white.opacity(0.08)
    static let controlStroke = Color.white.opacity(0.25)
    static let selectedMode = Color(red: 1.0, green: 0.84, blue: 0.0)
    static let unselectedMode = Color.white.opacity(0.55)

    // Capture
    static let recordFill = Color.red
    static let shutterRing = Color.white.opacity(0.9)
    static let shutterFill = Color.white

    // Sizes
    static let captureButtonSize: CGFloat = 84
    static let captureButtonInnerSize: CGFloat = 64
    static let recordButtonInnerSize: CGFloat = 34
    static let controlButtonSize: CGFloat = 56
}
