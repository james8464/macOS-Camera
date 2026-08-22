import SwiftUI

struct ModePickerView: View {
    @Binding var selectedMode: CameraMode
    let availableModes: [CameraMode]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionIndicator

    var body: some View {
        HStack(spacing: 24) {
            ForEach(availableModes) { mode in
                Button {
                    if reduceMotion {
                        selectedMode = mode
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            selectedMode = mode
                        }
                    }
                } label: {
                    Text(mode.title.capitalized)
                        .font(.system(size: 13, weight: selectedMode == mode ? .semibold : .regular))
                        .foregroundStyle(selectedMode == mode ? CameraTheme.selectedMode : CameraTheme.unselectedMode)
                        .frame(minWidth: 72, minHeight: 44)
                        .background {
                            if selectedMode == mode {
                                Capsule()
                                    .fill(.regularMaterial)
                                    .overlay(Capsule().strokeBorder(CameraTheme.controlBorder, lineWidth: 1))
                                    .matchedGeometryEffect(id: "mode-selection", in: selectionIndicator)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.title.capitalized) mode")
                .accessibilityAddTraits(selectedMode == mode ? .isSelected : [])
            }
        }
        .frame(height: 44)
    }
}

#Preview {
    ModePickerView(selectedMode: .constant(.photo), availableModes: CameraMode.allCases)
        .preferredColorScheme(.dark)
        .frame(width: 400)
}
