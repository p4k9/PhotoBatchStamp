import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import Vision

/// Output of `AIAutoCropper` analysis.
public struct AutoCropResult: Equatable, Sendable {
    /// Recommended normalized top-left crop rectangle (`[0, 1]`).
    public let cropRect: NormalizedCropRect
    /// Number of salient visual regions detected by Vision attention/objectness models.
    public let salientRegionCount: Int
    /// Number of human faces detected and protected by the crop.
    public let detectedFaceCount: Int

    public init(cropRect: NormalizedCropRect, salientRegionCount: Int, detectedFaceCount: Int) {
        self.cropRect = cropRect
        self.salientRegionCount = salientRegionCount
        self.detectedFaceCount = detectedFaceCount
    }
}

/// On-device AI photo auto-cropper powered by Apple's Vision neural saliency and face detection models.
public final class AIAutoCropper: @unchecked Sendable {
    private let ciContext: CIContext
    private let adjustmentPipeline: ImageAdjustmentPipeline

    public init(
        ciContext: CIContext = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any
        ]),
        adjustmentPipeline: ImageAdjustmentPipeline = ImageAdjustmentPipeline()
    ) {
        self.ciContext = ciContext
        self.adjustmentPipeline = adjustmentPipeline
    }

    /// Computes an AI-recommended crop for a `CGImage`.
    public func suggestCrop(
        for cgImage: CGImage,
        aspectRatio: CropAspectRatio = .original
    ) -> AutoCropResult {
        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        return runVisionAnalysis(handler: handler, imageSize: imageSize, aspectRatio: aspectRatio)
    }

    /// Computes an AI-recommended crop for a `CIImage` (optionally applying rotation first so the crop aligns).
    public func suggestCrop(
        for ciImage: CIImage,
        rotation: RotationDelta = .zero,
        aspectRatio: CropAspectRatio = .original
    ) -> AutoCropResult {
        let oriented = adjustmentPipeline.applyRotation(rotation, to: ciImage)
        let imageSize = oriented.extent.size
        guard let cgImage = ciContext.createCGImage(oriented, from: CGRect(origin: .zero, size: imageSize)) else {
            return fallbackCrop(imageSize: imageSize, aspectRatio: aspectRatio)
        }
        return suggestCrop(for: cgImage, aspectRatio: aspectRatio)
    }

    /// Computes an AI-recommended crop directly from an image file URL.
    public func suggestCrop(
        at url: URL,
        rotation: RotationDelta = .zero,
        aspectRatio: CropAspectRatio = .original
    ) -> AutoCropResult {
        guard let ciImage = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            return AutoCropResult(cropRect: .full, salientRegionCount: 0, detectedFaceCount: 0)
        }
        return suggestCrop(for: ciImage, rotation: rotation, aspectRatio: aspectRatio)
    }

    // MARK: - Vision AI Pipeline

    private func runVisionAnalysis(
        handler: VNImageRequestHandler,
        imageSize: CGSize,
        aspectRatio: CropAspectRatio
    ) -> AutoCropResult {
        let attentionRequest = VNGenerateAttentionBasedSaliencyImageRequest()
        let objectnessRequest = VNGenerateObjectnessBasedSaliencyImageRequest()
        let faceRequest = VNDetectFaceRectanglesRequest()

        do {
            try handler.perform([attentionRequest, objectnessRequest, faceRequest])
        } catch {
            return fallbackCrop(imageSize: imageSize, aspectRatio: aspectRatio)
        }

        // Vision bounding boxes are normalized in bottom-left coordinates (`[0, 1]`).
        let faces = (faceRequest.results ?? []).map(\.boundingBox)
        let attentionObs = attentionRequest.results?.first
        let attentionBoxes = (attentionObs?.salientObjects ?? []).map(\.boundingBox)
        let objectnessBoxes = (objectnessRequest.results?.first?.salientObjects ?? []).map(\.boundingBox)

        var subjectBoxes: [CGRect] = []

        // Expand faces slightly upward for headroom and downward for shoulders/chin.
        for face in faces {
            let expanded = CGRect(
                x: max(0, face.minX - face.width * 0.45),
                y: max(0, face.minY - face.height * 0.55),
                width: min(1, face.width * 1.9),
                height: min(1, face.height * 2.15)
            ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            if !expanded.isNull && !expanded.isEmpty {
                subjectBoxes.append(expanded)
            }
        }

        if !attentionBoxes.isEmpty {
            subjectBoxes.append(contentsOf: attentionBoxes)
        } else if let heatmapBox = attentionObs.flatMap({ extractHeatmapFocusBox(from: $0.pixelBuffer) }) {
            subjectBoxes.append(heatmapBox)
        } else if !objectnessBoxes.isEmpty {
            subjectBoxes.append(contentsOf: objectnessBoxes)
        }

        guard let unionBox = unionRect(of: subjectBoxes) else {
            return fallbackCrop(imageSize: imageSize, aspectRatio: aspectRatio)
        }

        // Add photographic breathing room around detected salient subject(s).
        let padX = max(0.06, unionBox.width * 0.16)
        let padY = max(0.06, unionBox.height * 0.16)
        var padded = CGRect(
            x: unionBox.minX - padX,
            y: unionBox.minY - padY,
            width: unionBox.width + padX * 2.0,
            height: unionBox.height + padY * 2.0
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))

        // Enforce a reasonable minimum crop extent so we never over-zoom into a tiny artifact.
        let minDim: CGFloat = 0.42
        if padded.width < minDim {
            let centerX = padded.midX
            let newW = minDim
            let newX = max(0, min(1 - newW, centerX - newW / 2.0))
            padded = CGRect(x: newX, y: padded.minY, width: newW, height: padded.height)
        }
        if padded.height < minDim {
            let centerY = padded.midY
            let newH = minDim
            let newY = max(0, min(1 - newH, centerY - newH / 2.0))
            padded = CGRect(x: padded.minX, y: newY, width: padded.width, height: newH)
        }

        let fittedBottomLeft = fitToAspectRatio(
            padded,
            imageSize: imageSize,
            aspectRatio: aspectRatio
        )

        let normalizedTopLeft = NormalizedCropRect.fromBottomLeftNormalized(fittedBottomLeft)
        return AutoCropResult(
            cropRect: normalizedTopLeft,
            salientRegionCount: max(attentionBoxes.count, objectnessBoxes.count),
            detectedFaceCount: faces.count
        )
    }

    /// Reads the Vision attention saliency float heatmap (`CVPixelBuffer`) to find the high-attention bounding box.
    private func extractHeatmapFocusBox(from pixelBuffer: CVPixelBuffer) -> CGRect? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let pixelFormat = CVPixelBufferGetPixelFormatType(pixelBuffer)
        guard width > 0, height > 0,
              pixelFormat == kCVPixelFormatType_OneComponent32Float,
              let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return nil
        }

        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        var maxVal: Float = 0
        for row in 0..<height {
            let ptr = baseAddress.advanced(by: row * bytesPerRow).assumingMemoryBound(to: Float.self)
            for col in 0..<width {
                let v = ptr[col]
                if v > maxVal { maxVal = v }
            }
        }
        guard maxVal > 0.1 else { return nil }

        let threshold = maxVal * 0.45
        var minCol = width
        var maxCol = 0
        var minRow = height
        var maxRow = 0
        var found = false

        for row in 0..<height {
            let ptr = baseAddress.advanced(by: row * bytesPerRow).assumingMemoryBound(to: Float.self)
            for col in 0..<width {
                if ptr[col] >= threshold {
                    found = true
                    if col < minCol { minCol = col }
                    if col > maxCol { maxCol = col }
                    if row < minRow { minRow = row }
                    if row > maxRow { maxRow = row }
                }
            }
        }
        guard found else { return nil }

        // Saliency pixel buffers are top-down; convert to Vision bottom-left normalized coordinates.
        let normX = CGFloat(minCol) / CGFloat(width)
        let normW = CGFloat(maxCol - minCol + 1) / CGFloat(width)
        let topDownY = CGFloat(minRow) / CGFloat(height)
        let normH = CGFloat(maxRow - minRow + 1) / CGFloat(height)
        let bottomLeftY = 1.0 - (topDownY + normH)

        return CGRect(x: normX, y: bottomLeftY, width: normW, height: normH)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    /// Fits a normalized bottom-left rect to the requested `CropAspectRatio` while keeping it inside `[0, 1]`.
    private func fitToAspectRatio(
        _ rect: CGRect,
        imageSize: CGSize,
        aspectRatio: CropAspectRatio
    ) -> CGRect {
        guard let targetRatio = aspectRatio.numericRatio(for: imageSize),
              imageSize.width > 0, imageSize.height > 0 else {
            return rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        }

        let imgW = Double(imageSize.width)
        let imgH = Double(imageSize.height)

        // Work in pixel space so aspect ratio math is exact.
        var pxW = Double(rect.width) * imgW
        var pxH = Double(rect.height) * imgH
        let centerX = Double(rect.midX) * imgW
        let centerY = Double(rect.midY) * imgH

        let currentRatio = pxW / max(1, pxH)
        if currentRatio < targetRatio {
            // Need wider rect to match targetRatio
            pxW = pxH * targetRatio
            if pxW > imgW {
                pxW = imgW
                pxH = pxW / targetRatio
            }
        } else {
            // Need taller rect to match targetRatio
            pxH = pxW / targetRatio
            if pxH > imgH {
                pxH = imgH
                pxW = pxH * targetRatio
            }
        }

        let normW = min(1.0, max(0.05, pxW / imgW))
        let normH = min(1.0, max(0.05, pxH / imgH))
        let normCenterX = centerX / imgW
        let normCenterY = centerY / imgH

        let normX = max(0.0, min(1.0 - normW, normCenterX - normW / 2.0))
        let normY = max(0.0, min(1.0 - normH, normCenterY - normH / 2.0))

        return CGRect(x: normX, y: normY, width: normW, height: normH)
    }

    private func unionRect(of rects: [CGRect]) -> CGRect? {
        guard var union = rects.first else { return nil }
        for rect in rects.dropFirst() {
            union = union.union(rect)
        }
        let clamped = union.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return clamped.isEmpty ? nil : clamped
    }

    private func fallbackCrop(imageSize: CGSize, aspectRatio: CropAspectRatio) -> AutoCropResult {
        // Gentle centered crop respecting target aspect ratio if Vision couldn't find distinct saliency.
        let base = CGRect(x: 0.05, y: 0.05, width: 0.90, height: 0.90)
        let fitted = fitToAspectRatio(base, imageSize: imageSize, aspectRatio: aspectRatio)
        return AutoCropResult(
            cropRect: NormalizedCropRect.fromBottomLeftNormalized(fitted),
            salientRegionCount: 0,
            detectedFaceCount: 0
        )
    }
}
