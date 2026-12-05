import SwiftUI

/// Small filled line chart for a short history of numbers, oldest on the left.
struct Sparkline: View {
    let values: [Double]
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let peak = max(values.max() ?? 0, 1)
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1)),
                    y: size.height - size.height * CGFloat(value / peak)
                )
            }

            ZStack {
                Path { path in
                    guard let first = points.first, let last = points.last else {
                        return
                    }
                    path.move(to: CGPoint(x: first.x, y: size.height))
                    path.addLine(to: first)
                    for point in points.dropFirst() {
                        path.addLine(to: point)
                    }
                    path.addLine(to: CGPoint(x: last.x, y: size.height))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.35), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    guard let first = points.first else {
                        return
                    }
                    path.move(to: first)
                    for point in points.dropFirst() {
                        path.addLine(to: point)
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: values)
        }
    }
}
