import CryptoKit
import Foundation
import UIKit

struct LivePhotoCapture: Sendable {
    let jpegData: Data
    let thumbnailData: Data?
    let capturedAt: Date
    let sessionID: UUID
    let sha256Hex: String
}

enum ImageProcessingError: LocalizedError, Equatable, Sendable {
    case encodingFailed
    case emptyImageData

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Unable to compress the captured photograph."
        case .emptyImageData:
            return "Captured photograph was empty."
        }
    }
}

struct ImageProcessor {
    static let maxUploadDimension: CGFloat = 1024
    static let jpegCompressionQuality: CGFloat = 0.78
    static let thumbnailDimension: CGFloat = 240

    /// Resizes, re-renders (stripping EXIF/GPS metadata), and JPEG-compresses a live camera image.
    static func processCapturedImage(
        _ image: UIImage,
        sessionID: UUID,
        capturedAt: Date = Date(),
        generateThumbnail: Bool = false
    ) throws -> LivePhotoCapture {
        let resized = resizeImage(image, maxDimension: maxUploadDimension)
        guard let jpegData = resized.jpegData(compressionQuality: jpegCompressionQuality), !jpegData.isEmpty else {
            throw ImageProcessingError.encodingFailed
        }

        let thumbData: Data?
        if generateThumbnail {
            let thumb = resizeImage(image, maxDimension: thumbnailDimension)
            thumbData = thumb.jpegData(compressionQuality: 0.65)
        } else {
            thumbData = nil
        }

        return LivePhotoCapture(
            jpegData: jpegData,
            thumbnailData: thumbData,
            capturedAt: capturedAt,
            sessionID: sessionID,
            sha256Hex: sha256Hex(for: jpegData)
        )
    }

    static func sha256Hex(for data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }

        let maxSide = max(size.width, size.height)
        let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
        let targetSize = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

/// Basic client-side anti-replay guard to prevent reusing stale or duplicate image buffers.
actor AntiReplayGuard {
    static let maxCaptureAgeSeconds: TimeInterval = 45

    private var seenHashes: Set<String> = []

    func validateFreshSubmission(
        _ capture: LivePhotoCapture,
        expectedSessionID: UUID,
        sessionStartedAt: Date,
        now: Date = Date()
    ) -> String? {
        guard !capture.jpegData.isEmpty else {
            return "Captured photograph was empty. Please take a new live photo."
        }

        guard capture.sessionID == expectedSessionID else {
            return "Photo does not belong to the active alarm session. Capture a fresh photo."
        }

        if capture.capturedAt < sessionStartedAt.addingTimeInterval(-2) {
            return "Photo predates this wake-up session. Please capture a live photo right now."
        }

        let age = now.timeIntervalSince(capture.capturedAt)
        if age > Self.maxCaptureAgeSeconds {
            return "Captured photo expired before verification. Please take a fresh live photo."
        }

        if seenHashes.contains(capture.sha256Hex) {
            return "This exact photo was already submitted. Capture a brand new live photo."
        }

        seenHashes.insert(capture.sha256Hex)
        return nil
    }

    func reset() {
        seenHashes.removeAll()
    }
}
