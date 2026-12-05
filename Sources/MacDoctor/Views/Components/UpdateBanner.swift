import MacDoctorCore
import SwiftUI

/// The banner that announces a newer release, hidden by Later until an even newer one appears.
struct UpdateBanner: View {
    let release: AppRelease
    let currentVersion: String
    let download: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.title2)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 2) {
                Text("MacDoctor \(release.version) is available")
                    .font(.headline)
                Text("You have \(currentVersion).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Later", action: dismiss)
            Button("Download", action: download)
        }
        .padding(WindowLayout.cardPadding)
        .glassEffect(
            .regular.tint(.blue.opacity(0.25)),
            in: RoundedRectangle(
                cornerRadius: WindowLayout.cardRadius,
                style: .continuous
            )
        )
    }
}
