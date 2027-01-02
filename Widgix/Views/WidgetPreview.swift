import SwiftUI

/// La foto que hay ahora en un widget de ese tamaño, con la misma forma y el mismo recorte
/// que en el escritorio. Las flechas dejan ver las siguientes sin tocar el widget.
struct WidgetPreview: View {
    @EnvironmentObject private var model: AppModel
    let widget: WidgetSize
    @State private var browse = 0
    @State private var image: CGImage?

    private var size: CGSize { model.points(for: widget) }

    /// El pequeño se ve pequeño; los grandes, lo que quepa sin ocupar todo el panel de alto.
    private var maxWidth: CGFloat { min(size.width, 420 * size.width / size.height) }

    private var item: PhotoItem? {
        PhotoSchedule.item(in: model.items, intervalMinutes: model.config.intervalMinutes,
                           offset: model.offset + browse, widgetAspect: size.width / size.height)
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Color.black.opacity(0.08)
                if let image {
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                }
                if let item, model.config.showCaption {
                    PhotoCaption(item: item, compact: widget.isCompact)
                }
            }
            .aspectRatio(size.width / size.height, contentMode: .fit)
            .frame(maxWidth: maxWidth)
            .clipShape(.rect(cornerRadius: widget.isCompact ? 18 : 22))
            .overlay(alignment: .topTrailing) { arrows.padding(10) }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .task(id: "\(item?.id ?? "")@\(Int(size.width))x\(Int(size.height))") {
            guard let item else { image = nil; return }
            let size = size
            image = await Task.detached(priority: .userInitiated) {
                PhotoRenderer.image(for: item, size: size)
            }.value
        }
        .onChange(of: model.offset) { browse = 0 }
    }

    private var arrows: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                Button { browse -= 1 } label: {
                    Image(systemName: "chevron.left").frame(width: 14, height: 14)
                }
                .help("Foto anterior")
                Button { browse += 1 } label: {
                    Image(systemName: "chevron.right").frame(width: 14, height: 14)
                }
                .help("Foto siguiente")
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.small)
        }
        .disabled(model.items.isEmpty)
    }

    private var footnote: String {
        guard let item else { return String(localized: "Sin fotos") }
        let album = item.album.isEmpty ? String(localized: "sin álbum") : item.album
        return browse == 0 ? String(localized: "Ahora en el widget · \(album)") : album
    }
}
