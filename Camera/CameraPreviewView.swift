import SwiftUI
import AVFoundation
import AppKit

struct LiveCameraPreview: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var session: AVCaptureSession?
    var showGrid: Bool = false
    var gridType: GridType = .threeByThree
    var shouldMirror: Bool = false
    var selectedDeviceUniqueID: String?

    func makeNSView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.showGrid = showGrid
        view.gridType = gridType
        view.shouldMirror = shouldMirror
        view.selectedDeviceUniqueID = selectedDeviceUniqueID
        view.animationsEnabled = !reduceMotion
        view.updateMirror()
        view.fadeInIfNeeded()
        return view
    }

    func updateNSView(_ nsView: PreviewContainerView, context: Context) {
        if nsView.previewLayer.session !== session {
            nsView.previewLayer.session = session
        }
        nsView.showGrid = showGrid
        nsView.gridType = gridType
        nsView.animationsEnabled = !reduceMotion
        if nsView.shouldMirror != shouldMirror {
            nsView.shouldMirror = shouldMirror
            nsView.updateMirror()
        }
        nsView.transitionForDeviceChange(to: selectedDeviceUniqueID)
        nsView.fadeInIfNeeded()
        nsView.updatePreviewFrame()
        nsView.updateGridLayer()
    }

    final class PreviewContainerView: NSView {
        let previewLayer = AVCaptureVideoPreviewLayer()
        var showGrid = false
        var gridType: GridType = .threeByThree
        var shouldMirror = false
        var animationsEnabled = true
        var selectedDeviceUniqueID: String?

        private let gridLayer = CAShapeLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            setup()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setup()
        }

        private func setup() {
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            previewLayer.videoGravity = .resizeAspectFill
            layer?.addSublayer(previewLayer)
            previewLayer.opacity = 0

            gridLayer.strokeColor = NSColor.white.withAlphaComponent(0.35).cgColor
            gridLayer.lineWidth = 1.0
            gridLayer.fillColor = nil
            gridLayer.frame = bounds
            gridLayer.zPosition = 10
            layer?.addSublayer(gridLayer)
        }

        override func layout() {
            super.layout()
            updatePreviewFrame()
            updateGridLayer()
        }

        func updatePreviewFrame() {
            previewLayer.frame = bounds
        }

        func fadeInIfNeeded() {
            guard previewLayer.opacity < 1 else { return }
            guard animationsEnabled else {
                previewLayer.opacity = 1
                return
            }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = previewLayer.presentation()?.opacity ?? 0
            fade.toValue = 1
            fade.duration = 0.25
            previewLayer.add(fade, forKey: "previewFadeIn")
            previewLayer.opacity = 1
        }

        func transitionForDeviceChange(to deviceUniqueID: String?) {
            guard selectedDeviceUniqueID != deviceUniqueID else { return }
            selectedDeviceUniqueID = deviceUniqueID
            previewLayer.removeAnimation(forKey: "previewFadeIn")
            previewLayer.opacity = 0
            fadeInIfNeeded()
        }

        func updateMirror() {
            if shouldMirror {
                previewLayer.transform = CATransform3DMakeScale(-1, 1, 1)
            } else {
                previewLayer.transform = CATransform3DIdentity
            }
        }

        func updateGridLayer() {
            gridLayer.frame = bounds
            let targetOpacity: Float = showGrid ? 1 : 0
            if gridLayer.opacity != targetOpacity {
                gridLayer.removeAnimation(forKey: "gridFade")
                if animationsEnabled {
                    let fade = CABasicAnimation(keyPath: "opacity")
                    fade.fromValue = gridLayer.presentation()?.opacity ?? gridLayer.opacity
                    fade.toValue = targetOpacity
                    fade.duration = 0.2
                    gridLayer.add(fade, forKey: "gridFade")
                }
                gridLayer.opacity = targetOpacity
            }

            guard showGrid, bounds.width > 0, bounds.height > 0 else { return }

            let path = CGMutablePath()
            let w = bounds.width
            let h = bounds.height

            switch gridType {
            case .threeByThree:
                let xSpacing = w / 3
                let ySpacing = h / 3

                path.move(to: CGPoint(x: xSpacing, y: 0))
                path.addLine(to: CGPoint(x: xSpacing, y: h))
                path.move(to: CGPoint(x: xSpacing * 2, y: 0))
                path.addLine(to: CGPoint(x: xSpacing * 2, y: h))
                path.move(to: CGPoint(x: 0, y: ySpacing))
                path.addLine(to: CGPoint(x: w, y: ySpacing))
                path.move(to: CGPoint(x: 0, y: ySpacing * 2))
                path.addLine(to: CGPoint(x: w, y: ySpacing * 2))

            case .square:
                let squareSize = min(w, h)
                let xOffset = (w - squareSize) / 2
                let yOffset = (h - squareSize) / 2

                let rect = CGRect(x: xOffset, y: yOffset, width: squareSize, height: squareSize)
                path.addRect(rect)

                let third = squareSize / 3
                for i in 1...2 {
                    path.move(to: CGPoint(x: xOffset + CGFloat(i) * third, y: yOffset))
                    path.addLine(to: CGPoint(x: xOffset + CGFloat(i) * third, y: yOffset + squareSize))
                    path.move(to: CGPoint(x: xOffset, y: yOffset + CGFloat(i) * third))
                    path.addLine(to: CGPoint(x: xOffset + squareSize, y: yOffset + CGFloat(i) * third))
                }

            case .goldenRatio:
                let phi: CGFloat = 1.618
                let xSpacing = w / (phi + 1)
                let ySpacing = h / (phi + 1)

                path.move(to: CGPoint(x: xSpacing, y: 0))
                path.addLine(to: CGPoint(x: xSpacing, y: h))
                path.move(to: CGPoint(x: w - xSpacing, y: 0))
                path.addLine(to: CGPoint(x: w - xSpacing, y: h))
                path.move(to: CGPoint(x: 0, y: ySpacing))
                path.addLine(to: CGPoint(x: w, y: ySpacing))
                path.move(to: CGPoint(x: 0, y: h - ySpacing))
                path.addLine(to: CGPoint(x: w, y: h - ySpacing))

            case .off:
                break
            }

            gridLayer.path = path
        }
    }
}

#Preview {
    LiveCameraPreview(session: AVCaptureSession(), showGrid: true, gridType: GridType.threeByThree)
        .frame(width: 640, height: 480)
}
