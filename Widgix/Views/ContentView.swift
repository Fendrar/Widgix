import SwiftUI

/// Ventana principal: grupos de álbumes a la izquierda, contenido en el centro
/// y los ajustes del widget en el inspector de la derecha.
struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var filter: AlbumFilter? = .all
    @State private var search = ""
    @State private var showSettings = true
    @State private var columns = NavigationSplitViewVisibility.all

    private var usesWholeLibrary: Bool { model.config.source == .library }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(filter: $filter)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
                .toolbar(removing: usesWholeLibrary ? .sidebarToggle : nil)
        } detail: {
            Group {
                if !model.hasAccess {
                    AccessView()
                } else if usesWholeLibrary {
                    LibraryOverview()
                } else {
                    AlbumBrowser(filter: filter ?? .all, search: search)
                        .searchable(text: $search, placement: .toolbar, prompt: "Buscar álbumes")
                }
            }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
        }
        .inspector(isPresented: $showSettings) {
            SettingsPanel()
                .inspectorColumnWidth(min: 330, ideal: 340, max: 420)
        }
        .toolbar { toolbar }
        // La barra lateral solo filtra álbumes: con toda la biblioteca no pinta nada, así que
        // no sale, ni su botón, ni se puede abrir arrastrando el borde.
        .onChange(of: model.config.source, initial: true) {
            withAnimation { columns = usesWholeLibrary ? .detailOnly : .all }
        }
        .onChange(of: columns) {
            if usesWholeLibrary && columns != .detailOnly { columns = .detailOnly }
        }
        .onAppear {
            WindowOpener.shared.open = { openWindow(id: "main") }
            model.syncWithWidget()
            // Con la ventana abierta, Widgix sale en el Dock y tiene menú…
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        }
        .onDisappear {
            // …y al cerrarla sigue en segundo plano, sin icono.
            NSApp.setActivationPolicy(.accessory)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            model.syncWithWidget()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Fotos del widget", selection: $model.config.source) {
                Text("Toda la biblioteca").tag(PhotoSource.library)
                Text("Álbumes que elija").tag(PhotoSource.albums)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("De dónde salen las fotos del widget")
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button("Siguiente foto", systemImage: "forward.frame") { model.nextPhoto() }
                .help("Pasar a la siguiente foto en el widget")
                .disabled(model.photoCount == 0)

            Button("Mezclar fotos nuevas", systemImage: "shuffle") { model.rebuild() }
                .help("Elegir otras fotos al azar")
                .disabled(model.isBuilding || !model.config.isReady)

            Menu("Más", systemImage: "ellipsis") {
                Button("Quitar todos los álbumes", systemImage: "xmark.circle") { model.selectNone() }
                    .disabled(usesWholeLibrary || model.config.selectedAlbumIDs.isEmpty)
                Button("Volver a leer la biblioteca", systemImage: "arrow.clockwise") { model.loadAlbums() }
            }
        }

        ToolbarSpacer(.fixed, placement: .primaryAction)

        ToolbarItem(placement: .primaryAction) {
            Button("Ajustes del widget", systemImage: "sidebar.right") {
                withAnimation { showSettings.toggle() }
            }
            .help(showSettings ? "Ocultar ajustes del widget" : "Mostrar ajustes del widget")
        }
    }

    private var title: LocalizedStringResource {
        if usesWholeLibrary { return "Toda la biblioteca" }
        return (filter ?? .all).title
    }

    private var subtitle: String {
        if usesWholeLibrary { return String(localized: "\(model.libraryCount) fotos") }
        let count = model.config.selectedAlbumIDs.count
        guard count > 0 else { return String(localized: "Toca los álbumes que quieres ver en el widget") }
        let albums = String(localized: "\(count) álbumes en el widget")
        let photos = String(localized: "\(model.selectedPhotoEstimate) fotos")
        return "\(albums) · \(photos)"
    }
}
