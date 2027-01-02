import Foundation

/// Los tamaños de widget del escritorio de macOS.
enum WidgetSize: String, CaseIterable, Codable, Identifiable {
    case small, medium, large, extraLarge, extraLargePortrait

    /// Los que ofrece este Mac: el extragrande vertical llegó con macOS 27.
    static var available: [WidgetSize] {
        if #available(macOS 27, *) { return allCases }
        return allCases.filter { $0 != .extraLargePortrait }
    }

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .small: "Pequeño"
        case .medium: "Mediano"
        case .large: "Grande"
        case .extraLarge: "Extragrande"
        case .extraLargePortrait: "Extragrande vertical"
        }
    }

    /// Medida habitual en puntos, hasta que un widget de este tamaño diga la suya.
    var defaultSize: CGSize {
        switch self {
        case .small: CGSize(width: 164, height: 164)
        case .medium: CGSize(width: 344, height: 164)
        case .large: CGSize(width: 344, height: 344)
        case .extraLarge: CGSize(width: 704, height: 344)
        case .extraLargePortrait: CGSize(width: 344, height: 704)
        }
    }

    /// En el pequeño, el texto y los botones van más pequeños.
    var isCompact: Bool { self == .small }
}
