import SwiftUI
import AVFoundation
import AppKit

struct CameraPreviewView: NSViewRepresentable {
    var session: AVCaptureSession?
    var showGrid: Bool = false
    var gridType: GridType = .threeByThree
    var showLevel: Bool = false
    var levelValue: Double = 0.0

    func makeNSView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.showGrid = showGrid
        view.gridType = gridType
        view.showLevel = showLevel
        view.levelValue = levelValue
        return view
    }

    func updateNSView(_ nsView: PreviewContainerView, context: Context) {
        nsView.previewLayer.session = session
        nsView.showGrid = showGrid
        nsView.gridType = gridType
        nsView.showLevel = showLevel
        nsView.levelValue = levelValue
        nsView.updatePreviewFrame()
        nsView.updateGridLayer()
        nsView.updateLevelLayer()
    }

    final class PreviewContainerView: NSView {
        let previewLayer = AVCaptureVideoPreviewLayer()
        var showGrid = false
        var gridType: GridType = .threeByThree
        var showLevel = false
        var levelValue: Double = 0.0

        private let gridLayer = CAShapeLayer()
        private let levelLayer = CAShapeLayer()
        private let levelBackgroundLayer = CAShapeLayer()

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

            gridLayer.strokeColor = NSColor.white.withAlphaComponent(0.3).cgColor
            gridLayer.lineWidth = 0.5
            gridLayer.fillColor = nil
            gridLayer.frame = bounds
            layer?.addSublayer(gridLayer)

            levelBackgroundLayer.strokeColor = NSColor.white.withAlphaComponent(0.15).cgColor
            levelBackgroundLayer.lineWidth = 2
            levelBackgroundLayer.fillColor = nil
            levelBackgroundLayer.lineDashPattern = [4, 4]
            levelBackgroundLayer.frame = bounds
            layer?.addSublayer(levelBackgroundLayer)

            levelLayer.strokeColor = NSColor.systemYellow.cgColor
            levelLayer.lineWidth = 2
            levelLayer.fillColor = nil
            levelLayer.frame = bounds
            layer?.addSublayer(levelLayer)
        }

        override func layout() {
            super.layout()
            updatePreviewFrame()
            updateGridLayer()
            updateLevelLayer()
        }

        func updatePreviewFrame() {
            previewLayer.frame = bounds
        }

        func updateGridLayer() {
            gridLayer.frame = bounds
            gridLayer.isHidden = !showGrid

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

        func updateLevelLayer() {
            levelBackgroundLayer.frame = bounds
            levelLayer.frame = bounds

            guard showLevel, bounds.width > 0, bounds.height > 0 else {
                levelLayer.isHidden = true
                levelBackgroundLayer.isHidden = true
                return
            }

            levelLayer.isHidden = false
            levelBackgroundLayer.isHidden = false

            let w = bounds.width
            let h = bounds.height
            let centerY = h / 2
            let halfWidth: CGFloat = 120
            let centerX = w / 2

            let backgroundPath = CGMutablePath()
            backgroundPath.move(to: CGPoint(x: centerX - halfWidth, y: centerY))
            backgroundPath.addLine(to: CGPoint(x: centerX + halfWidth, y: centerY))
            levelBackgroundLayer.path = backgroundPath

            let levelPath = CGMutablePath()
            let maxOffset: CGFloat = halfWidth * 0.8
            let offset = CGFloat(levelValue) * maxOffset
            let lineY = centerY + offset

            levelPath.move(to: CGPoint(x: centerX - halfWidth, y: lineY))
            levelPath.addLine(to: CGPoint(x: centerX + halfWidth, y: lineY))
            levelLayer.path = levelPath

            if abs(levelValue) < 0.02 {
                levelLayer.strokeColor = NSColor.systemGreen.cgColor
            } else {
                levelLayer.strokeColor = NSColor.systemYellow.cgColor
            }
        }
    }
}

#Preview {
    CameraPreviewView(session: AVCaptureSession(), showGrid: true, gridType: .threeByThree, showLevel: true, levelValue: 0.1)
        .frame(width: 640, height: 480)
}