import SwiftUI

/// Cuadrícula de álbumes para el modo «Álbumes que elija». Tocar un álbum lo añade o lo quita del widget.
struct AlbumBrowser: View {
    @EnvironmentObject private var model: AppModel
    let filter: AlbumFilter
    let search: String

    var body: some View {
        if model.loadingAlbums && model.albums.isEmpty {
            ProgressView("Leyendo tus álbumes…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleAlbums.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if filter == .all {
                        ForEach(AlbumSection.allCases) { section in
                            let albums = visibleAlbums.filter { $0.section == section }
                            if !albums.isEmpty { grid(albums, section: section) }
                        }
                    } else {
                        grid(visibleAlbums, section: nil)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
    }

    private var visibleAlbums: [AlbumInfo] {
        model.albums.filter { album in
            guard search.isEmpty || album.title.localizedCaseInsensitiveContains(search) else { return false }
            switch filter {
            case .all: return true
            case .selected: return model.isSelected(album)
            case .section(let section): return album.section == section
            }
        }
    }

    private func grid(_ albums: [AlbumInfo], section: AlbumSection?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let section {
                VStack(alignment: .leading, spacing: 3) {
                    Text(section.title)
                        .font(.title3.weight(.semibold))
                    if section == .smart {
                        Text("Los crea la app Fotos: «Recientes» son todas tus fotos; los demás las agrupan por tipo (selfies, retratos, panorámicas…).")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 18)],
                      alignment: .leading, spacing: 20) {
                ForEach(albums) { album in
                    AlbumCard(album: album, isSelected: model.isSelected(album)) {
                        withAnimation(.snappy) { model.toggle(album) }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(filter == .selected ? "Ningún álbum en el widget" : "No hay álbumes",
                  systemImage: "rectangle.stack.badge.minus")
        } description: {
            if !search.isEmpty {
                Text("Nada coincide con «\(search)».")
            } else if filter == .selected {
                Text("Elige álbumes en «Todos los álbumes» para que salgan en el widget.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
