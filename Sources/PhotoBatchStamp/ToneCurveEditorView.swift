import PhotoBatchCore
import SwiftUI

/// Interactive draggable 5-point spline Tone Curve editor supporting Master (Luma), Red, Green, and Blue channels.
struct ToneCurveEditorView: View {
    @Binding var curves: ToneCurveChannels
    var histogram: ImageHistogram

    @State private var selectedChannel: CurveChannel = .master
    @State private var draggingIndex: Int?

    enum CurveChannel: String, CaseIterable, Identifiable {
        case master = "RGB"
        case red = "R"
        case green = "G"
        case blue = "B"

        var id: String { rawValue }

        var color: Color {
            switch self {
            case .master: return Color.white
            case .red: return Color(red: 1.0, green: 0.36, blue: 0.34)
            case .green: return Color(red: 0.30, green: 0.88, blue: 0.52)
            case .blue: return Color(red: 0.34, green: 0.68, blue: 1.0)
            }
        }
    }

    private var activeCurveBinding: Binding<ToneCurve> {
        Binding(
            get: {
                switch selectedChannel {
                case .master: return curves.master
                case .red: return curves.red
                case .green: return curves.green
                case .blue: return curves.blue
                }
            },
            set: { newValue in
                switch selectedChannel {
                case .master: curves.master = newValue
                case .red: curves.red = newValue
                case .green: curves.green = newValue
                case .blue: curves.blue = newValue
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Channel selector pills + Reset
            HStack(spacing: 5) {
                ForEach(CurveChannel.allCases) { ch in
                    let isSelected = selectedChannel == ch
                    Button {
                        withAnimation(StudioTheme.quickSpring) {
                            selectedChannel = ch
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(ch.color)
                                .frame(width: 6, height: 6)
                            Text(ch.rawValue)
                                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium, design: .monospaced))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isSelected ? ch.color.opacity(0.22) : Color.white.opacity(0.06),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(isSelected ? ch.color.opacity(0.75) : Color.white.opacity(0.1), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if !curves.isIdentity {
                    Button("Reset") {
                        withAnimation(StudioTheme.quickSpring) {
                            curves = .linear
                        }
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }

            // Interactive 5-point Spline Graph
            GeometryReader { geo in
                let size = geo.size
                let curve = activeCurveBinding.wrappedValue

                ZStack {
                    // Subtle obsidian graph surface
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.45))

                    // Faint background luma histogram silhouette
                    if !histogram.luminance.isEmpty {
                        Path { path in
                            let bins = histogram.luminance
                            let stepX = size.width / CGFloat(max(1, bins.count - 1))
                            path.move(to: CGPoint(x: 0, y: size.height))
                            for (i, v) in bins.enumerated() {
                                let x = CGFloat(i) * stepX
                                let y = size.height * (1.0 - CGFloat(v) * 0.78)
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                            path.addLine(to: CGPoint(x: size.width, y: size.height))
                            path.closeSubpath()
                        }
                        .fill(Color.white.opacity(0.07))
                    }

                    // 4×4 subtle grid & identity diagonal
                    Path { path in
                        for i in 1...3 {
                            let fx = size.width * CGFloat(i) / 4.0
                            let fy = size.height * CGFloat(i) / 4.0
                            path.move(to: CGPoint(x: fx, y: 0))
                            path.addLine(to: CGPoint(x: fx, y: size.height))
                            path.move(to: CGPoint(x: 0, y: fy))
                            path.addLine(to: CGPoint(x: size.width, y: fy))
                        }
                    }
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.75)

                    Path { path in
                        path.move(to: CGPoint(x: 0, y: size.height))
                        path.addLine(to: CGPoint(x: size.width, y: 0))
                    }
                    .stroke(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    // Ghost inactive RGB curves if modified
                    ForEach(CurveChannel.allCases) { ch in
                        if ch != selectedChannel {
                            let c = curveFor(ch)
                            if !c.isIdentity {
                                curvePath(for: c, in: size)
                                    .stroke(ch.color.opacity(0.32), lineWidth: 1.2)
                            }
                        }
                    }

                    // Active spline curve with subtle glow
                    curvePath(for: curve, in: size)
                        .stroke(selectedChannel.color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .shadow(color: selectedChannel.color.opacity(0.5), radius: 4)

                    // Draggable 5 control handles
                    let pts = curve.points
                    ForEach(0..<5, id: \.self) { index in
                        let pt = pts[index]
                        let cx = CGFloat(pt.x) * size.width
                        let cy = (1.0 - CGFloat(pt.y)) * size.height
                        let isDragging = draggingIndex == index

                        Circle()
                            .fill(isDragging ? selectedChannel.color : Color(red: 0.12, green: 0.13, blue: 0.16))
                            .frame(width: isDragging ? 13 : 10.5, height: isDragging ? 13 : 10.5)
                            .overlay(
                                Circle()
                                    .stroke(selectedChannel.color, lineWidth: 2)
                            )
                            .shadow(color: .black.opacity(0.5), radius: 2)
                            .position(x: cx, y: cy)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        draggingIndex = index
                                        let nx = max(0.0, min(1.0, Double(value.location.x / max(1, size.width))))
                                        let ny = max(0.0, min(1.0, 1.0 - Double(value.location.y / max(1, size.height))))
                                        updatePoint(index: index, x: nx, y: ny)
                                    }
                                    .onEnded { _ in
                                        draggingIndex = nil
                                    }
                            )
                            .onTapGesture(count: 2) {
                                resetPoint(index: index)
                            }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
            }
            .frame(height: 150)

            // 1-Click Film Curve Presets
            HStack(spacing: 5) {
                curvePresetButton("Linear", curve: .linear)
                curvePresetButton("Film S", curve: .filmSCurve)
                curvePresetButton("Matte", curve: .matteFade)
                curvePresetButton("Punch", curve: .highContrast)
            }
        }
    }

    private func curvePresetButton(_ title: String, curve target: ToneCurve) -> some View {
        Button(title) {
            withAnimation(StudioTheme.quickSpring) {
                activeCurveBinding.wrappedValue = target
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .frame(maxWidth: .infinity)
    }

    private func curveFor(_ channel: CurveChannel) -> ToneCurve {
        switch channel {
        case .master: return curves.master
        case .red: return curves.red
        case .green: return curves.green
        case .blue: return curves.blue
        }
    }

    private func curvePath(for curve: ToneCurve, in size: CGSize) -> Path {
        Path { path in
            let steps = 48
            for i in 0...steps {
                let x = Double(i) / Double(steps)
                let y = curve.evaluate(at: x)
                let pt = CGPoint(x: CGFloat(x) * size.width, y: (1.0 - CGFloat(y)) * size.height)
                if i == 0 {
                    path.move(to: pt)
                } else {
                    path.addLine(to: pt)
                }
            }
        }
    }

    private func updatePoint(index: Int, x: Double, y: Double) {
        var c = activeCurveBinding.wrappedValue
        switch index {
        case 0:
            c.p0 = ToneCurve.Point(x: min(x, c.p1.x - 0.04), y: y)
        case 1:
            c.p1 = ToneCurve.Point(x: max(c.p0.x + 0.04, min(x, c.p2.x - 0.04)), y: y)
        case 2:
            c.p2 = ToneCurve.Point(x: max(c.p1.x + 0.04, min(x, c.p3.x - 0.04)), y: y)
        case 3:
            c.p3 = ToneCurve.Point(x: max(c.p2.x + 0.04, min(x, c.p4.x - 0.04)), y: y)
        case 4:
            c.p4 = ToneCurve.Point(x: max(x, c.p3.x + 0.04), y: y)
        default:
            break
        }
        activeCurveBinding.wrappedValue = c
    }

    private func resetPoint(index: Int) {
        var c = activeCurveBinding.wrappedValue
        switch index {
        case 0: c.p0 = ToneCurve.linear.p0
        case 1: c.p1 = ToneCurve.linear.p1
        case 2: c.p2 = ToneCurve.linear.p2
        case 3: c.p3 = ToneCurve.linear.p3
        case 4: c.p4 = ToneCurve.linear.p4
        default: break
        }
        activeCurveBinding.wrappedValue = c
    }
}
