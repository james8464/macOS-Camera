import SwiftUI

struct ModePickerView: View {
    @Binding var selectedMode: CameraMode
    let availableModes: [CameraMode]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(availableModes) { mode in
                            Button {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                    selectedMode = mode
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    Text(mode.title)
                                        .font(.system(size: 13, weight: selectedMode == mode ? .semibold : .regular, design: .default))
                                        .foregroundStyle(selectedMode == mode ? CameraTheme.selectedMode : CameraTheme.unselectedMode)
                                        .frame(minWidth: 72)
                                        .frame(height: 24)
                                }
                                .frame(height: 44)
                                .frame(minWidth: 72, maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .id(mode)
                            .accessibilityLabel("\(mode.title) mode")
                            .accessibilityAddTraits(selectedMode == mode ? .isSelected : [])
                        }
                    }
                    .frame(height: 44)
                }
                .onChange(of: selectedMode) { _, mode in
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                        proxy.scrollTo(mode, anchor: .center)
                    }
                }
                .onAppear {
                    proxy.scrollTo(selectedMode, anchor: .center)
                }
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