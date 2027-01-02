import SwiftUI
import WidgetKit

@main
struct WidgixWidgetBundle: WidgetBundle {
    init() {
        StaleProcess.rememberVersion()
    }

    var body: some Widget {
        WidgixWidget()
    }
}

/// El widget, en todos los tamaños del escritorio. Cada uno recorta las fotos a su forma.
struct WidgixWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WidgixWidget", provider: PhotoProvider()) { entry in
            PhotoWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Widgix")
        .description("Fotos al azar de tu biblioteca o de los álbumes que elijas.")
        .supportedFamilies(families)
        .contentMarginsDisabled()
    }

    private var families: [WidgetFamily] {
        let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        if #available(macOS 27, *) { return families + [.systemExtraLargePortrait] }
        return families
    }
}

extension WidgetSize {
    init(_ family: WidgetFamily) {
        if #available(macOS 27, *), family == .systemExtraLargePortrait {
            self = .extraLargePortrait
            return
        }
        switch family {
        case .systemSmall: self = .small
        case .systemMedium: self = .medium
        case .systemExtraLarge: self = .extraLarge
        default: self = .large
        }
    }
}
