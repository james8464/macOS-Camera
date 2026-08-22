import AppKit
@preconcurrency import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct RecentCaptureThumbnail: View {
    let url: URL?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thumbnail: NSImage?

    var body: some View {
        ZStack {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .id(url)
                    .transition(thumbnailTransition)
            } else {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 24, weight: .medium))
                    .transition(thumbnailTransition)
            }
        }
        .foregroundStyle(CameraTheme.controlForeground)
        .frame(width: CameraTheme.controlButtonSize, height: CameraTheme.controlButtonSize)
        .clipShape(Circle())
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: thumbnail != nil)
        .task(id: url) {
            thumbnail = nil
            guard let url else { return }
            let accessScope = AppSettings.saveDirectoryAccessScope(for: url)
            let loadedThumbnail = await RecentCaptureThumbnailLoader.load(
                from: url,
                accessScope: accessScope
            )
            guard !Task.isCancelled else { return }
            thumbnail = loadedThumbnail
        }
    }

    private var thumbnailTransition: AnyTransition {
        reduceMotion
            ? .identity
            : .opacity.combined(with: .scale(scale: 0.9))
    }
}

private enum RecentCaptureThumbnailLoader {
    nonisolated private static let thumbnailPixelSize = 144

    nonisolated static func load(
        from url: URL,
        accessScope: SaveDirectoryAccessScope
    ) async -> NSImage? {
        await Task.detached(priority: .utility) {
            SaveDirectoryAccess.perform(scope: accessScope) {
                loadSynchronously(from: url)
            }.value
        }.value
    }

    nonisolated private static func loadSynchronously(from url: URL) -> NSImage? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        let contentType = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        if contentType?.conforms(to: .movie) == true {
            return movieThumbnail(from: url)
        }

        if let image = NSImage(contentsOf: url),
           let sourceImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return croppedThumbnail(from: sourceImage)
        }

        return movieThumbnail(from: url)
    }

    nonisolated private static func movieThumbnail(from url: URL) -> NSImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: thumbnailPixelSize * 2, height: thumbnailPixelSize * 2)

        guard let frame = try? generator.copyCGImage(
            at: CMTime(seconds: 0, preferredTimescale: 600),
            actualTime: nil
        ) else { return nil }

        return croppedThumbnail(from: frame)
    }

    nonisolated private static func croppedThumbnail(from source: CGImage) -> NSImage? {
        let side = min(source.width, source.height)
        let cropRect = CGRect(
            x: (source.width - side) / 2,
            y: (source.height - side) / 2,
            width: side,
            height: side
        )
        guard let cropped = source.cropping(to: cropRect),
              let context = CGContext(
                data: nil,
                width: thumbnailPixelSize,
                height: thumbnailPixelSize,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        context.interpolationQuality = .high
        context.draw(
            cropped,
            in: CGRect(x: 0, y: 0, width: thumbnailPixelSize, height: thumbnailPixelSize)
        )
        guard let thumbnail = context.makeImage() else { return nil }
        return NSImage(cgImage: thumbnail, size: NSSize(width: 56, height: 56))
    }
}
