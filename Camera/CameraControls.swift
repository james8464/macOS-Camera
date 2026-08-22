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
                shape.fill(controlFill)
            )
            .overlay(
                shape.stroke(
                    borderColor,
                    style: StrokeStyle(
                        lineWidth: isFocused ? 2 : (isEnabled ? 1 : 1.5),
                        dash: isEnabled ? [] : [4, 3]
                    )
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
        guard isEnabled else { return 0.55 }
        return configuration.isPressed ? 0.78 : 1
    }

    private var controlFill: Color {
        guard isEnabled else { return CameraTheme.controlDisabledFill }
        return isHovering ? CameraTheme.controlHoverFill : .clear
    }

    private var borderColor: Color {
        guard isEnabled else { return CameraTheme.controlDisabledBorder }
        return isFocused ? CameraTheme.controlFocusBorder : CameraTheme.controlBorder
    }
}

struct CameraSelectionOption: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
}

struct CameraSelectorMenu: View {
    let currentDeviceName: String
    let devices: [CameraSelectionOption]
    let selectDevice: (String) -> Void

    var body: some View {
        Menu {
            ForEach(devices) { device in
                Button(device.name) {
                    selectDevice(device.id)
                }
            }
        } label: {
            CameraSelectorMenuLabel(currentDeviceName: currentDeviceName)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Select camera: \(currentDeviceName)")
        .accessibilityHint("Choose the active camera")
        .help("Select camera")
    }
}

private struct CameraSelectorMenuLabel: View {
    let currentDeviceName: String

    var body: some View {
        CameraMenuLabelSurface(minWidth: 0, horizontalPadding: 12) {
            Label(currentDeviceName, systemImage: "camera.rotate")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CameraTheme.controlForeground)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Select camera: \(currentDeviceName)")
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

    var body: some View {
        CameraMenuLabelSurface(minWidth: 64, horizontalPadding: 8) {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: 17, weight: .semibold))

                Text(selection.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(selection == .off ? CameraTheme.controlForeground : CameraTheme.selectedMode)
        }
    }
}

private struct CameraMenuLabelSurface<Label: View>: View {
    let minWidth: CGFloat
    let horizontalPadding: CGFloat
    let label: Label

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    init(
        minWidth: CGFloat,
        horizontalPadding: CGFloat,
        @ViewBuilder label: () -> Label
    ) {
        self.minWidth = minWidth
        self.horizontalPadding = horizontalPadding
        self.label = label()
    }

    var body: some View {
        label
            .frame(minWidth: minWidth, minHeight: 44)
            .padding(.horizontal, horizontalPadding)
            .contentShape(Capsule())
            .background(.regularMaterial, in: Capsule())
            .background(
                Capsule().fill(controlFill)
            )
            .overlay(
                Capsule().stroke(
                    isEnabled ? CameraTheme.controlBorder : CameraTheme.controlDisabledBorder,
                    style: StrokeStyle(
                        lineWidth: isEnabled ? 1 : 1.5,
                        dash: isEnabled ? [] : [4, 3]
                    )
                )
            )
            .shadow(
                color: CameraTheme.controlShadow.opacity(isHovering && isEnabled ? 1 : 0),
                radius: 8,
                y: 2
            )
            .scaleEffect(isHovering && isEnabled && !reduceMotion ? 1.025 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.14),
                value: isHovering
            )
            .onHover { isHovering = $0 }
    }

    private var controlFill: Color {
        guard isEnabled else { return CameraTheme.controlDisabledFill }
        return isHovering ? CameraTheme.controlHoverFill : .clear
    }
}
