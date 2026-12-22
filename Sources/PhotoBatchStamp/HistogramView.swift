import PhotoBatchCore
import SwiftUI

/// Compact live RGB + luminance histogram display for tonal inspection.
struct HistogramView: View {
    let histogram: ImageHistogram

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.black.opacity(0.82))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                )

            if histogram.binCount > 1 {
                GeometryReader { geo in
                    let size = geo.size
                    ZStack {
                        // Subtle quarter guide lines
                        Path { path in
                            for fraction in [0.25, 0.5, 0.75] {
                                let x = size.width * CGFloat(fraction)
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x, y: size.height))
                            }
                        }
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)

                        channelPath(values: histogram.red, in: size)
                            .fill(Color.red.opacity(0.42))
                        channelPath(values: histogram.green, in: size)
                            .fill(Color.green.opacity(0.42))
                        channelPath(values: histogram.blue, in: size)
                            .fill(Color.blue.opacity(0.45))
                        channelPath(values: histogram.luminance, in: size)
                            .fill(Color.white.opacity(0.28))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(3)
            } else {
                Text("Histogram")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 62)
    }

    private func channelPath(values: [Double], in size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }

        let stepX = size.width / CGFloat(values.count - 1)
        path.move(to: CGPoint(x: 0, y: size.height))
        for (index, val) in values.enumerated() {
            let clamped = max(0, min(1, val))
            let x = CGFloat(index) * stepX
            let y = size.height * (1.0 - CGFloat(clamped))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
}
