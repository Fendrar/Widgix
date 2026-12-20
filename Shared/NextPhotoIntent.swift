import AppIntents
import WidgetKit

/// Botón «siguiente foto» del widget. Va en Shared porque la app también tiene que conocerlo.
struct NextPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Siguiente foto"
    static let description = IntentDescription("Muestra la siguiente foto en el widget de Widgix.")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        SharedStore.state.offset += 1
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
