import Charts
import SwiftUI

/// A short history of numbers as a small filled line chart, oldest on the left.
struct Sparkline: View {
    let values: [Double]
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { sample in
            AreaMark(
                x: .value("Sample", sample.offset),
                y: .value("Value", sample.element)
            )
            .foregroundStyle(
                .linearGradient(
                    colors: [tint.opacity(0.35), tint.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LineMark(
                x: .value("Sample", sample.offset),
                y: .value("Value", sample.element)
            )
            .foregroundStyle(tint)
            .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...max(values.max() ?? 0, 1))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: values)
    }
}
