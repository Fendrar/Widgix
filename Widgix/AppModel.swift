import AppKit
import Photos
import ServiceManagement
import WidgetKit

/// Estado de la app: permiso de Fotos, álbumes, ajustes y las fotos que hay en el widget.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // Biblioteca
    @Published var authStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published var albums: [AlbumInfo] = []
    @Published var loadingAlbums = false
    @Published var libraryCount = 0
    @Published var recentAssetIDs: [String] = []

    // Fotos en rotación
    @Published var items: [PhotoItem] = []
    @Published var lastRefresh: Date?
    @Published var offset = SharedStore.state.offset
    @Published var widgetSizes = SharedStore.widgetSizes
    @Published var storageBytes: Int64 = 0

    // Mientras se preparan fotos nuevas
    @Published var isBuilding = false
    @Published var progress = 0.0
    @Published var progressText = ""
    @Published var lastError: String?

    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    @Published var config: WidgetConfig {
        didSet {
            guard config != oldValue else { return }
            SharedStore.config = config
            if config.needsNewPool(comparedTo: oldValue) {
                scheduleRebuild()
            } else if config.refreshHours != oldValue.refreshHours {
                refreshIfStale()   // p. ej. de «cada día» a «cada hora» con fotos de hace tres horas
            } else {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    private var buildTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var refreshTimer: Timer?

    private init() {
        config = SharedStore.config
        if let manifest = SharedStore.manifest {
            items = manifest.items
            lastRefresh = manifest.generatedAt
        }
    }

    var photoCount: Int { items.count }
    var hasAccess: Bool { authStatus == .authorized || authStatus == .limited }
    var needsSetup: Bool { !hasAccess || !config.isReady }

    func start() {
        if hasAccess { loadAlbums() }
        WidgetCenter.shared.reloadAllTimelines()
        measureStorage()
        refreshIfStale()
        // Mientras siga abierta (aunque sea sin ventana), Widgix mira cada 10 minutos si toca renovar.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.refreshIfStale() }
        }
    }

    /// Cuándo toca elegir fotos nuevas, o `nil` si la renovación automática está apagada.
    var nextRefresh: Date? {
        guard let lastRefresh, let every = config.refreshInterval else { return nil }
        return lastRefresh.addingTimeInterval(every)
    }

    /// Elige fotos nuevas si ya toca, si no hay ninguna o si se eligieron con el otro modo.
    func refreshIfStale() {
        guard hasAccess, config.isReady, !isBuilding else { return }
        let isDue = nextRefresh.map { $0 <= .now } ?? false
        let otherSource = SharedStore.manifest?.source != config.source
        if isDue || items.isEmpty || otherSource { rebuild() }
    }

    /// Lo que ocupan en disco las fotos en memoria.
    func measureStorage() {
        Task.detached(priority: .utility) {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: AppGroup.photosDir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            let bytes = files.reduce(Int64(0)) { total, file in
                total + Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
            await MainActor.run { self.storageBytes = bytes }
        }
    }

    // MARK: - Permiso y álbumes

    func requestAccess() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            Task { @MainActor in
                self.authStatus = status
                if self.hasAccess {
                    self.loadAlbums()
                    self.refreshIfStale()
                }
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
            NSWorkspace.shared.open(url)
        }
    }

    func loadAlbums() {
        loadingAlbums = true
        Task.detached(priority: .userInitiated) {
            let albums = PhotoLibrary.fetchAlbums()
            let library = PhotoLibrary.librarySummary()
            await MainActor.run {
                self.albums = albums
                self.libraryCount = library.count
                self.recentAssetIDs = library.recent
                self.loadingAlbums = false
                // Olvida los álbumes elegidos que ya no existen.
                let existing = Set(albums.map(\.id))
                let kept = self.config.selectedAlbumIDs.filter(existing.contains)
                if kept.count != self.config.selectedAlbumIDs.count { self.config.selectedAlbumIDs = kept }
            }
        }
    }

    func isSelected(_ album: AlbumInfo) -> Bool { config.selectedAlbumIDs.contains(album.id) }

    func toggle(_ album: AlbumInfo) {
        if let index = config.selectedAlbumIDs.firstIndex(of: album.id) {
            config.selectedAlbumIDs.remove(at: index)
        } else {
            config.selectedAlbumIDs.append(album.id)
        }
    }

    func selectNone() { config.selectedAlbumIDs = [] }

    /// Fotos que suman los álbumes elegidos (puede contar dos veces las que están en varios).
    var selectedPhotoEstimate: Int {
        let selected = Set(config.selectedAlbumIDs)
        return albums.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.count }
    }

    // MARK: - Fotos del widget

    /// Espera un momento antes de rehacer la selección, por si se siguen marcando álbumes.
    private func scheduleRebuild() {
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            rebuild()
        }
    }

    /// Elige otras fotos al azar y actualiza el widget.
    func rebuild() {
        guard hasAccess else { return }
        buildTask?.cancel()
        let config = config

        guard config.isReady else {
            SharedStore.manifest = Manifest(items: [], generatedAt: .now, source: config.source)
            items = []
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        isBuilding = true
        lastError = nil
        progress = 0
        buildTask = Task {
            do {
                let manifest = try await PoolBuilder.build(config: config) { value, text in
                    self.progress = value
                    self.progressText = text
                }
                try Task.checkCancellation()
                SharedStore.manifest = manifest
                SharedStore.state = WidgetState()
                offset = 0
                items = manifest.items
                lastRefresh = manifest.generatedAt
                if manifest.items.isEmpty {
                    lastError = config.source == .library
                        ? "No se encontraron fotos en tu biblioteca."
                        : "No se encontraron fotos en esos álbumes."
                }
                WidgetCenter.shared.reloadAllTimelines()
                isBuilding = false
                measureStorage()
            } catch is CancellationError {
                // Ya hay otra selección en marcha; ella se encarga.
            } catch {
                lastError = error.localizedDescription
                isBuilding = false
            }
        }
    }

    func nextPhoto() {
        SharedStore.state.offset += 1
        offset = SharedStore.state.offset
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Recoge lo que hayan cambiado los widgets: el botón «siguiente» o sus medidas.
    func syncWithWidget() {
        offset = SharedStore.state.offset
        widgetSizes = SharedStore.widgetSizes
    }

    /// Medida real de un tamaño de widget, o la aproximada si no hay ninguno puesto.
    func points(for size: WidgetSize) -> CGSize {
        widgetSizes[size] ?? size.defaultSize
    }

    // MARK: - Otros

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastError = "No se pudo cambiar el inicio automático: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Abre la foto en la app Fotos. Si Fotos no deja, al menos abre la app.
    func showInPhotos(id: String) {
        let script = """
        tell application "Photos"
            activate
            spotlight media item id "\(id.replacingOccurrences(of: "\"", with: ""))"
        end tell
        """
        var error: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&error)
        if error != nil, let photos = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") {
            NSWorkspace.shared.openApplication(at: photos, configuration: .init())
        }
    }

    var statusLine: String {
        if isBuilding { return progressText.isEmpty ? "Preparando fotos…" : progressText }
        if !config.isReady { return "Elige al menos un álbum" }
        guard photoCount > 0 else { return "Sin fotos todavía" }
        var text = "\(photoCount) fotos en memoria"
        if let lastRefresh {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            text += " · renovadas \(formatter.localizedString(for: lastRefresh, relativeTo: .now))"
        }
        return text
    }
}
