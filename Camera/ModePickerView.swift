import SwiftUI

struct ModePickerView: View {
    @Binding var selectedMode: CameraMode
    let availableModes: [CameraMode]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 24) {
            ForEach(availableModes) { mode in
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                        selectedMode = mode
                    }
                } label: {
                    Text(mode.title)
                        .font(.system(size: 13, weight: selectedMode == mode ? .semibold : .regular))
                        .foregroundStyle(selectedMode == mode ? CameraTheme.selectedMode : CameraTheme.unselectedMode)
                        .frame(minWidth: 72, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.title) mode")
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
