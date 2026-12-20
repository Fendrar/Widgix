import AppIntents
import SwiftUI
import WidgetKit

struct PhotoWidgetView: View {
    let entry: PhotoEntry
    @Environment(\.widgetFamily) private var family

    private var compact: Bool { WidgetSize(family).isCompact }

    var body: some View {
        if let item = entry.item, let data = entry.imageData, let image = PhotoRenderer.decode(data) {
            photo(image, item: item)
        } else {
            emptyState
        }
    }

    private func photo(_ image: CGImage, item: PhotoItem) -> some View {
        Color.clear
            .overlay {
                Image(decorative: image, scale: 2)
                    .resizable()
                    // Follows the system widget style: in color on the desktop, in grey like the
                    // other widgets when macOS tints them (an app in front, or the Monochrome style).
                    .widgetAccentedRenderingMode(.desaturated)
                    .scaledToFill()
            }
            .clipped()
            .overlay {
                if entry.showCaption { PhotoCaption(item: item, compact: compact) }
            }
            .overlay(alignment: .topTrailing) {
                if entry.showNextButton { nextButton }
            }
            .widgetURL(WidgixLink.photo(item.id))
    }

    private var nextButton: some View {
        Button(intent: NextPhotoIntent()) {
            Image(systemName: "forward.fill")
                .font(.system(size: compact ? 9 : 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                .background(.black.opacity(0.35), in: .circle)
        }
        .buttonStyle(.plain)
        .padding(compact ? 8 : 10)
    }

    /// Lo que se ve hasta que Widgix prepara las primeras fotos.
    private var emptyState: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 1, green: 0.55, blue: 0.35), Color(red: 0.9, green: 0.25, blue: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 8) {
                Image(systemName: "photo.stack")
                    .font(.system(size: compact ? 28 : 38, weight: .light))
                if !entry.isPlaceholder {
                    Text(compact ? "Abre Widgix" : "Abre Widgix para empezar")
                        .font(.system(size: compact ? 12 : 14, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
        }
        .widgetURL(WidgixLink.open)
    }
}
