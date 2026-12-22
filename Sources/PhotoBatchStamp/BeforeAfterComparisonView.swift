import SwiftUI

/// Interactive Before / After split-slider view comparing the untouched original image (left)
/// against the graded, cropped, and stamped output (right).
struct BeforeAfterComparisonView: View {
    let originalImage: NSImage
    let editedImage: NSImage
    @Binding var splitPosition: Double

    var body: some View {
        GeometryReader { geo in
            let containerSize = geo.size
            let splitX = max(24, min(containerSize.width - 24, containerSize.width * CGFloat(splitPosition)))

            ZStack {
                // Right side (full edited image underneath)
                Image(nsImage: editedImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .shadow(color: .black.opacity(0.32), radius: 14, x: 0, y: 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Left side (original image clipped to [0, splitX])
                Image(nsImage: originalImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .frame(width: splitX)
                    }

                // Vertical split divider & draggable handle
                ZStack {
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2)
                        .shadow(color: .black.opacity(0.5), radius: 3)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 30, height: 30)
                        .shadow(color: .black.opacity(0.35), radius: 4)
                        .overlay {
                            Image(systemName: "chevron.left.chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.black.opacity(0.8))
                        }
                }
                .position(x: splitX, y: containerSize.height / 2.0)
                .contentShape(Rectangle().size(width: 44, height: containerSize.height))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard containerSize.width > 0 else { return }
                            let normalized = Double(value.location.x / containerSize.width)
                            splitPosition = max(0.05, min(0.95, normalized))
                        }
                )

                // Corner badges
                VStack {
                    HStack {
                        Text("Original")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                        Spacer()
                        Text("Edited")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                }
                .padding(8)
                .allowsHitTesting(false)
            }
        }
    }
}
