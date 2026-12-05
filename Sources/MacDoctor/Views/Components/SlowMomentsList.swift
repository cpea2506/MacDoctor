import MacDoctorCore
import SwiftUI

/// The times the Mac struggled in the last two weeks, newest first.
struct SlowMomentsList: View {
    let store: HealthStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.slowMoments.moments.isEmpty {
                Text("No slow moments recorded.")
                    .foregroundStyle(.secondary)
            }

            ForEach(store.slowMoments.moments) { moment in
                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(moment.date.formatted(date: .abbreviated, time: .shortened))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(moment.isCritical ? .red : .orange)
                    }
                    Text(moment.culprits.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .frame(minWidth: 280, alignment: .leading)
    }
}
