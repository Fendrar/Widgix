import SwiftUI

/// Cuántas fotos hay en rotación, el progreso mientras se preparan y el último error.
struct StatusView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.isBuilding {
                ProgressView(value: model.progress)
                    .controlSize(.small)
                Text(model.statusLine)
                    .foregroundStyle(.secondary)
            } else {
                Label(model.statusLine, systemImage: model.photoCount > 0 ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(model.photoCount > 0 ? .green : .secondary)
            }
            if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
