import MacDoctorCore
import SwiftUI

/// Free space on the startup disk. It is content, so it sits on a standard fill rather than
/// glass.
struct StorageBanner: View {
    let storage: StorageInfo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color {
        switch storage.level {
        case .healthy:
            return .green
        case .filling:
            return .orange
        case .critical:
            return .red
        }
    }

    private var verdict: (text: String, symbol: String) {
        switch storage.level {
        case .healthy:
            return ("Plenty of space", "checkmark.circle.fill")
        case .filling:
            return ("Getting full", "exclamationmark.triangle.fill")
        case .critical:
            return ("Almost full", "xmark.octagon.fill")
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(showVerdict: true)
            row(showVerdict: false)
        }
        .padding(WindowLayout.cardPadding)
        .background(
            .quaternary,
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Storage")
        .accessibilityValue(
            "\(formatBytes(storage.freeBytes)) free of \(formatBytes(storage.totalBytes)). \(verdict.text)"
        )
        .animation(reduceMotion ? nil : .smooth, value: storage)
    }

    private func row(showVerdict: Bool) -> some View {
        HStack(spacing: 16) {
            Gauge(value: storage.usedFraction) {
                Text("Used")
            } currentValueLabel: {
                Text("\(Int((storage.usedFraction * 100).rounded()))%")
                    .font(.caption.weight(.semibold))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tint)
            .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 2) {
                Text(formatBytes(storage.freeBytes))
                    .font(.title.weight(.bold))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(
                    "free of \(formatBytes(storage.totalBytes)) · \(formatBytes(storage.usedBytes)) used"
                )
                .font(.callout)
                .foregroundStyle(.secondary)

                if storage.level != .healthy {
                    Text(
                        "A nearly full disk slows the Mac. Clean removes caches, and Hotspots shows where space goes."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if storage.purgeableBytes > 0 {
                    Text("\(formatBytes(storage.purgeableBytes)) of it macOS frees when needed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 16)

            if showVerdict {
                Label {
                    Text(verdict.text)
                } icon: {
                    Image(systemName: verdict.symbol).foregroundStyle(tint)
                }
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(tint.opacity(0.15), in: Capsule())
            }
        }
    }
}
