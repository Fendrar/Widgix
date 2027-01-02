import SwiftUI

/// Qué álbumes se ven en el centro de la ventana.
enum AlbumFilter: Hashable {
    case all
    case selected
    case section(AlbumSection)

    var title: LocalizedStringResource {
        switch self {
        case .all: "Álbumes"
        case .selected: "En el widget"
        case .section(let section): section.title
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @Binding var filter: AlbumFilter?

    var body: some View {
        List(selection: $filter) {
            Section {
                Label("Todos los álbumes", systemImage: "square.grid.2x2")
                    .badge(model.albums.count)
                    .tag(AlbumFilter.all)
                Label("En el widget", systemImage: "checkmark.circle")
                    .badge(model.config.selectedAlbumIDs.count)
                    .tag(AlbumFilter.selected)
            }
            Section("Álbumes") {
                ForEach(AlbumSection.allCases) { section in
                    let count = model.albums.filter { $0.section == section }.count
                    if count > 0 {
                        Label(section.title, systemImage: section.icon)
                            .badge(count)
                            .tag(AlbumFilter.section(section))
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusView()
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
    }
}
