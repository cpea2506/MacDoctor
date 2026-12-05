import SwiftUI

struct FullAccessBanner: View {
    let store: PrivacyStore

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Full Disk Access")
                    .font(.headline)
                Text("Grant access so the app can scan and clean the whole disk.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Open Settings") {
                store.requestFullDiskAccess()
            }
        }
        .padding(WindowLayout.cardPadding)
        .background(
            .orange.opacity(0.15),
            in: RoundedRectangle(cornerRadius: WindowLayout.cardRadius, style: .continuous))
    }
}
