import SwiftUI

/// Portada de un álbum con su nombre y número de fotos.
struct AlbumCard: View {
    let album: AlbumInfo
    let isSelected: Bool
    let toggle: () -> Void

    @State private var cover: NSImage?
    @State private var isHovering = false

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 8) {
                coverImage
                VStack(alignment: .leading, spacing: 1) {
                    Text(album.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text("\(album.count.formatted()) fotos")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .scaleEffect(isHovering ? 1.02 : 1)
        .animation(.snappy(duration: 0.18), value: isHovering)
        .task(id: album.coverAssetID) {
            guard let id = album.coverAssetID else { return }
            cover = await ThumbnailCache.shared.image(assetID: id, side: 380)
        }
    }

    private var coverImage: some View {
        Color.secondary.opacity(0.12)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let cover {
                    Image(nsImage: cover)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.title)
                        .foregroundStyle(.tertiary)
                }
            }
            .clipShape(.rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
            }
            .overlay(alignment: .topTrailing) {
                badge.padding(8)
            }
            .shadow(color: .black.opacity(isHovering ? 0.22 : 0.12), radius: isHovering ? 10 : 5, y: isHovering ? 5 : 2)
    }

    /// Marca de cristal: ✓ si el álbum está en el widget, + al pasar el ratón si no.
    @ViewBuilder
    private var badge: some View {
        if isSelected {
            badgeIcon("checkmark")
                .foregroundStyle(.white)
                .glassEffect(.regular.tint(.accentColor), in: .circle)
                .transition(.scale.combined(with: .opacity))
        } else if isHovering {
            badgeIcon("plus")
                .glassEffect(.regular, in: .circle)
                .transition(.scale.combined(with: .opacity))
        }
    }

    private func badgeIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .bold))
            .frame(width: 28, height: 28)
    }
}
