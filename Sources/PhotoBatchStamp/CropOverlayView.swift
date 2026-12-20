import PhotoBatchCore
import SwiftUI

/// Interactive crop overlay rendered directly over the uncropped preview image.
/// Supports moving the crop box and resizing from any of the four corners with optional aspect-ratio locking.
struct CropOverlayView: View {
    let image: NSImage
    @Binding var cropRect: NormalizedCropRect
    let aspectRatio: CropAspectRatio

    @State private var dragStartRect: NormalizedCropRect?

    var body: some View {
        GeometryReader { container in
            let imageFrame = fittedImageFrame(imageSize: image.size, in: container.size)

            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: imageFrame.width, height: imageFrame.height)
                    .position(x: imageFrame.midX, y: imageFrame.midY)

                if imageFrame.width > 10, imageFrame.height > 10 {
                    let box = pixelBox(for: cropRect, in: imageFrame)

                    // Dimmed mask outside the crop rectangle
                    Path { path in
                        path.addRect(imageFrame)
                        path.addRect(box)
                    }
                    .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                    // Rule-of-thirds grid and crisp border
                    cropGridOverlay(box: box)
                        .allowsHitTesting(false)

                    // Draggable interior area to pan the crop box
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .frame(width: max(20, box.width - 24), height: max(20, box.height - 24))
                        .position(x: box.midX, y: box.midY)
                        .gesture(panGesture(imageFrame: imageFrame))

                    // Four corner resize handles
                    cornerHandle(.topLeft, at: CGPoint(x: box.minX, y: box.minY), imageFrame: imageFrame)
                    cornerHandle(.topRight, at: CGPoint(x: box.maxX, y: box.minY), imageFrame: imageFrame)
                    cornerHandle(.bottomLeft, at: CGPoint(x: box.minX, y: box.maxY), imageFrame: imageFrame)
                    cornerHandle(.bottomRight, at: CGPoint(x: box.maxX, y: box.maxY), imageFrame: imageFrame)
                }
            }
        }
    }

    private enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private func cropGridOverlay(box: CGRect) -> some View {
        ZStack {
            Rectangle()
                .stroke(Color.white, lineWidth: 1.5)
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)

            Path { path in
                let thirdW = box.width / 3.0
                let thirdH = box.height / 3.0
                for i in 1...2 {
                    let x = box.minX + thirdW * CGFloat(i)
                    path.move(to: CGPoint(x: x, y: box.minY))
                    path.addLine(to: CGPoint(x: x, y: box.maxY))

                    let y = box.minY + thirdH * CGFloat(i)
                    path.move(to: CGPoint(x: box.minX, y: y))
                    path.addLine(to: CGPoint(x: box.maxX, y: y))
                }
            }
            .stroke(Color.white.opacity(0.45), lineWidth: 0.75)
        }
    }

    private func cornerHandle(_ corner: Corner, at point: CGPoint, imageFrame: CGRect) -> some View {
        Circle()
            .fill(Color.white)
            .overlay(Circle().stroke(Color.black.opacity(0.4), lineWidth: 1))
            .frame(width: 14, height: 14)
            .shadow(color: .black.opacity(0.35), radius: 2)
            .padding(8)
            .contentShape(Rectangle())
            .position(point)
            .gesture(resizeGesture(corner: corner, imageFrame: imageFrame))
    }

    private func panGesture(imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStartRect ?? cropRect
                if dragStartRect == nil { dragStartRect = start }

                let dx = Double(value.translation.width / imageFrame.width)
                let dy = Double(value.translation.height / imageFrame.height)
                let newX = max(0, min(1.0 - start.width, start.x + dx))
                let newY = max(0, min(1.0 - start.height, start.y + dy))
                cropRect = NormalizedCropRect(x: newX, y: newY, width: start.width, height: start.height).clamped()
            }
            .onEnded { _ in
                dragStartRect = nil
            }
    }

    private func resizeGesture(corner: Corner, imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStartRect ?? cropRect
                if dragStartRect == nil { dragStartRect = start }

                let dx = Double(value.translation.width / imageFrame.width)
                let dy = Double(value.translation.height / imageFrame.height)
                let minSize = 0.08

                var left = start.x
                var top = start.y
                var right = start.x + start.width
                var bottom = start.y + start.height

                switch corner {
                case .topLeft:
                    left = max(0, min(right - minSize, left + dx))
                    top = max(0, min(bottom - minSize, top + dy))
                case .topRight:
                    right = min(1, max(left + minSize, right + dx))
                    top = max(0, min(bottom - minSize, top + dy))
                case .bottomLeft:
                    left = max(0, min(right - minSize, left + dx))
                    bottom = min(1, max(top + minSize, bottom + dy))
                case .bottomRight:
                    right = min(1, max(left + minSize, right + dx))
                    bottom = min(1, max(top + minSize, bottom + dy))
                }

                var newW = right - left
                var newH = bottom - top

                if let targetRatio = aspectRatio.numericRatio(for: image.size),
                   image.size.width > 0, image.size.height > 0 {
                    // Convert normalized deltas to pixel aspect ratio lock.
                    let imgAspect = Double(image.size.width / image.size.height)
                    // Desired normalized width/height ratio = targetRatio / imgAspect
                    let normRatio = targetRatio / imgAspect

                    // Drive sizing from whichever drag axis moved further so both horizontal
                    // and vertical corner drags respond smoothly.
                    if abs(dx) >= abs(dy) {
                        let candidateH = newW / normRatio
                        if candidateH <= 1.0 {
                            newH = max(minSize, candidateH)
                            newW = min(1.0, newH * normRatio)
                        } else {
                            newH = 1.0
                            newW = min(1.0, newH * normRatio)
                        }
                    } else {
                        let candidateW = newH * normRatio
                        if candidateW <= 1.0 {
                            newW = max(minSize, candidateW)
                            newH = min(1.0, newW / normRatio)
                        } else {
                            newW = 1.0
                            newH = min(1.0, newW / normRatio)
                        }
                    }

                    // Anchor the opposite corner so resizing feels natural.
                    switch corner {
                    case .topLeft:
                        left = right - newW
                        top = bottom - newH
                        if left < 0 {
                            left = 0
                            newW = right
                            newH = newW / normRatio
                            top = bottom - newH
                        }
                        if top < 0 {
                            top = 0
                            newH = bottom
                            newW = newH * normRatio
                            left = right - newW
                        }
                    case .topRight:
                        top = bottom - newH
                        if left + newW > 1 {
                            newW = 1 - left
                            newH = newW / normRatio
                            top = bottom - newH
                        }
                        if top < 0 {
                            top = 0
                            newH = bottom
                            newW = newH * normRatio
                        }
                    case .bottomLeft:
                        left = right - newW
                        if left < 0 {
                            left = 0
                            newW = right
                            newH = newW / normRatio
                        }
                        if top + newH > 1 {
                            newH = 1 - top
                            newW = newH * normRatio
                            left = right - newW
                        }
                    case .bottomRight:
                        if left + newW > 1 {
                            newW = 1 - left
                            newH = newW / normRatio
                        }
                        if top + newH > 1 {
                            newH = 1 - top
                            newW = newH * normRatio
                        }
                    }
                }

                cropRect = NormalizedCropRect(x: left, y: top, width: newW, height: newH).clamped(minExtent: minSize)
            }
            .onEnded { _ in
                dragStartRect = nil
            }
    }

    private func fittedImageFrame(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return .zero
        }
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (containerSize.width - w) / 2.0,
            y: (containerSize.height - h) / 2.0,
            width: w,
            height: h
        )
    }

    private func pixelBox(for crop: NormalizedCropRect, in frame: CGRect) -> CGRect {
        let c = crop.clamped()
        return CGRect(
            x: frame.minX + CGFloat(c.x) * frame.width,
            y: frame.minY + CGFloat(c.y) * frame.height,
            width: CGFloat(c.width) * frame.width,
            height: CGFloat(c.height) * frame.height
        )
    }
}
