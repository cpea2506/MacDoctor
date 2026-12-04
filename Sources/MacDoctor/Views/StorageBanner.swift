import MacDoctorCore
import SwiftUI

/// Free space on the startup disk, pinned above every page like the Full Disk Access banner: a
/// ring for how full the disk is, the free amount large, a bar and a verdict. Click it for Disk.
struct StorageBanner: View {
    let storage: StorageInfo
    let open: () -> Void

    private var colors: [Color] {
        switch storage.level {
        case .healthy:
            return [.mint, .cyan]
        case .filling:
            return [.yellow, .orange]
        case .critical:
            return [.orange, .red]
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

    private var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        Button(action: open) {
            ViewThatFits(in: .horizontal) {
                row(showBar: true, showVerdict: true)
                row(showBar: true, showVerdict: false)
                row(showBar: false, showVerdict: false)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect(
                .regular.tint(colors[1].opacity(0.16)),
                in: .rect(cornerRadius: 20)
            )
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .help("Open Disk")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Storage")
        .accessibilityValue(
            "\(formatBytes(storage.freeBytes)) free of \(formatBytes(storage.totalBytes)). \(verdict.text)"
        )
        .animation(.smooth, value: storage)
    }

    private func row(showBar: Bool, showVerdict: Bool) -> some View {
        HStack(spacing: 18) {
            ring
            VStack(alignment: .leading, spacing: 1) {
                Text(formatBytes(storage.freeBytes))
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("free of \(formatBytes(storage.totalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if showBar {
                bar
            }
            if showVerdict {
                Label(verdict.text, systemImage: verdict.symbol)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors[1])
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(colors[0].opacity(0.18), in: Capsule())
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 7)
            Circle()
                .trim(from: 0, to: storage.usedFraction)
                .stroke(gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((storage.usedFraction * 100).rounded()))%")
                .font(.caption.weight(.bold))
                .monospacedDigit()
        }
        .frame(width: 52, height: 52)
    }

    private var bar: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Capsule()
                .fill(.quaternary)
                .frame(width: 200, height: 8)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(gradient)
                        .frame(width: max(8, 200 * storage.usedFraction), height: 8)
                }
            Text("\(formatBytes(storage.usedBytes)) used")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
