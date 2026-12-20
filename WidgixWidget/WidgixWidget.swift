import SwiftUI
import WidgetKit

@main
struct WidgixWidgetBundle: WidgetBundle {
    var body: some Widget {
        WidgixWidget()
    }
}

/// El widget, en los cuatro tamaños del escritorio. Cada uno recorta las fotos a su forma.
struct WidgixWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WidgixWidget", provider: PhotoProvider()) { entry in
            PhotoWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Widgix")
        .description("Fotos al azar de tu biblioteca o de los álbumes que elijas.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

extension WidgetSize {
    init(_ family: WidgetFamily) {
        switch family {
        case .systemSmall: self = .small
        case .systemMedium: self = .medium
        case .systemExtraLarge: self = .extraLarge
        default: self = .large
        }
    }
}
