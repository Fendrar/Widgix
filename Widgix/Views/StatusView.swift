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
                let isWorking = model.photoCount > 0 && model.config.isReady
                Label(model.statusLine, systemImage: isWorking ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(isWorking ? .green : .secondary)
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
