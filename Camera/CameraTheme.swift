import SwiftUI

enum CameraTheme {
    static let background = Color.black
    static let chrome = Color.black.opacity(0.6)

    static let selectedMode = Color(red: 1.0, green: 0.82, blue: 0.0)
    static let unselectedMode = Color.white.opacity(0.5)
    static let controlForeground = Color.white

    static let shutterRing = Color.white
    static let shutterFill = Color.white
    static let recordFill = Color(red: 1.0, green: 0.23, blue: 0.19)
    static let timerActive = Color(red: 1.0, green: 0.58, blue: 0.0)

    static let controlBackground = Color.black.opacity(0.4)
    static let controlStroke = Color.white.opacity(0.15)

    static let gridLine = Color.white.opacity(0.25)
    static let timerText = Color.white
    static let errorBackground = Color.red.opacity(0.2)
    static let errorText = Color.white

    static let bottomGradient = LinearGradient(
        colors: [.clear, .black.opacity(0.15), .black.opacity(0.5), .black.opacity(0.85)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let topGradient = LinearGradient(
        colors: [.black.opacity(0.6), .black.opacity(0.25), .clear],
        startPoint: .top,
        endPoint: .bottom
    )

    static let modePickerBackground = Color.black.opacity(0.4)
    static let modeIndicatorLine = Color.white

    static let captureButtonSize: CGFloat = 76
    static let captureButtonInnerSize: CGFloat = 62
    static let recordButtonInnerSize: CGFloat = 32

    static let controlButtonSize: CGFloat = 44
    static let controlButtonIconSize: CGFloat = 22
}