import MacDoctorCore
import SwiftUI

/// Free space on the startup disk, pinned above the Disk page: the free amount in large type, a
/// capacity ring and bar built from the system's own Gauge, and a verdict. Click it for Disk.
///
/// Follows Apple's guidelines: it is content, so it sits on a standard fill, not Liquid Glass;
/// colours are the system's adaptive ones; the verdict is text and an icon as well as colour; and
/// text keeps the primary colour so its contrast never depends on the tint.
struct StorageBanner: View {
    let storage: StorageInfo
    let open: () -> Void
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
        Button(action: open) {
            ViewThatFits(in: .horizontal) {
                row(showBar: true, showVerdict: true)
                row(showBar: true, showVerdict: false)
                row(showBar: false, showVerdict: false)
            }
            .padding(16)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Open Disk")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Storage")
        .accessibilityValue(
            "\(formatBytes(storage.freeBytes)) free of \(formatBytes(storage.totalBytes)). \(verdict.text)"
        )
        .accessibilityAddTraits(.isButton)
        .animation(reduceMotion ? nil : .smooth, value: storage)
    }

    private func row(showBar: Bool, showVerdict: Bool) -> some View {
        HStack(spacing: 16) {
            Gauge(value: storage.usedFraction) {
                Text("Used")
            } currentValueLabel: {
                Text("\(Int((storage.usedFraction * 100).rounded()))%")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(tint)
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 2) {
                Text(formatBytes(storage.freeBytes))
                    .font(.title.weight(.bold))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("free of \(formatBytes(storage.totalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 16)

            if showBar {
                VStack(alignment: .trailing, spacing: 4) {
                    Gauge(value: storage.usedFraction) { EmptyView() }
                        .gaugeStyle(.linearCapacity)
                        .tint(tint)
                        .frame(width: 200)
                    Text("\(formatBytes(storage.usedBytes)) used")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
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
