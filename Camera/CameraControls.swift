import SwiftUI

struct CameraControlButtonStyle: ButtonStyle {
    enum Shape {
        case circle
        case capsule

        fileprivate var value: AnyShape {
            switch self {
            case .circle:
                return AnyShape(Circle())
            case .capsule:
                return AnyShape(Capsule())
            }
        }
    }

    var shape: Shape = .circle

    func makeBody(configuration: Configuration) -> some View {
        CameraControlButtonStyleBody(
            configuration: configuration,
            shape: shape.value
        )
    }
}

private struct CameraControlButtonStyleBody: View {
    let configuration: ButtonStyleConfiguration
    let shape: AnyShape

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .contentShape(shape)
            .background(.regularMaterial, in: shape)
            .background(
                shape.fill(isHovering ? CameraTheme.controlHoverFill : .clear)
            )
            .overlay(
                shape.stroke(
                    isFocused ? CameraTheme.controlFocusBorder : CameraTheme.controlBorder,
                    lineWidth: isFocused ? 2 : 1
                )
            )
            .shadow(
                color: CameraTheme.controlShadow.opacity(isHovering && isEnabled ? 1 : 0),
                radius: 8,
                y: 2
            )
            .scaleEffect(scale)
            .opacity(opacity)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.14),
                value: configuration.isPressed
            )
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.14),
                value: isHovering
            )
            .onHover { isHovering = $0 }
    }

    private var scale: CGFloat {
        guard !reduceMotion else { return 1 }
        if configuration.isPressed { return 0.96 }
        return isHovering && isEnabled ? 1.025 : 1
    }

    private var opacity: Double {
        guard isEnabled else { return 0.4 }
        return configuration.isPressed ? 0.78 : 1
    }
}

struct TimerMenu: View {
    @Binding var selection: TimerDuration

    var body: some View {
        Menu {
            ForEach(TimerDuration.allCases) { duration in
                Button {
                    selection = duration
                    AppSettings.timerDuration = duration
                } label: {
                    HStack {
                        Text(duration.menuTitle)
                        if selection == duration {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            TimerMenuLabel(selection: selection)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Timer: \(selection.menuTitle)")
        .accessibilityHint("Choose a timer duration")
        .help("Choose photo timer duration")
    }
}

private struct TimerMenuLabel: View {
    let selection: TimerDuration

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "timer")
                .font(.system(size: 17, weight: .semibold))

            Text(selection.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(selection == .off ? CameraTheme.controlForeground : CameraTheme.selectedMode)
        .frame(minWidth: 64, minHeight: 44)
        .padding(.horizontal, 8)
        .contentShape(Capsule())
        .background(.regularMaterial, in: Capsule())
        .background(
            Capsule().fill(isHovering ? CameraTheme.controlHoverFill : .clear)
        )
        .overlay(
            Capsule().stroke(CameraTheme.controlBorder, lineWidth: 1)
        )
        .shadow(
            color: CameraTheme.controlShadow.opacity(isHovering ? 1 : 0),
            radius: 8,
            y: 2
        )
        .scaleEffect(isHovering && !reduceMotion ? 1.025 : 1)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.14),
            value: isHovering
        )
        .onHover { isHovering = $0 }
    }
}
