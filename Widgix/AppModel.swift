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
            } else {
                WidgetCenter.shared.reloadAllTimelines()
                // P. ej. al pasar de 30 minutos por foto a 5, puede que ya toque renovarlas.
                if config.refreshInterval != oldValue.refreshInterval { refreshIfStale() }
            }
        }
    }

    private var poolConfig: WidgetConfig?   // con qué ajustes se eligieron las fotos en memoria
    private var buildTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var cleanupTask: Task<Void, Never>?
    private var refreshTimer: Timer?
    private var libraryObserver: LibraryObserver?

    private init() {
        config = SharedStore.config
        if let manifest = SharedStore.manifest {
            items = manifest.items
            lastRefresh = manifest.generatedAt
            poolConfig = manifest.config
        }
    }

    var photoCount: Int { items.count }
    var hasAccess: Bool { authStatus == .authorized || authStatus == .limited }
    var needsSetup: Bool { !hasAccess || !config.isReady }

    func start() {
        WidgetCenter.shared.reloadAllTimelines()
        reloadAgainIfUpdated()
        PoolBuilder.removeUnusedFiles(keeping: Set(items.map(\.file)))   // de una selección a medias
        measureStorage()
        if hasAccess { startUsingLibrary() }
        // Mientras siga abierta (aunque sea sin ventana), Widgix mira cada 10 minutos si toca renovar.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { _ in
            Task { @MainActor in AppModel.shared.refreshIfStale() }
        }
    }

    /// Recién actualizada, puede que la primera recarga solo sirva para cerrar el proceso antiguo
    /// del widget (`StaleProcess`). Se pide otra para que no se quede esperando al próximo intento.
    private func reloadAgainIfUpdated() {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
        guard UserDefaults.standard.string(forKey: "lastVersion") != version else { return }
        UserDefaults.standard.set(version, forKey: "lastVersion")
        Task {
            try? await Task.sleep(for: .seconds(5))
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func startUsingLibrary() {
        loadAlbums()
        refreshIfStale()
        removeGonePhotos()   // pudieron borrarse u ocultarse con la app cerrada
        libraryObserver = LibraryObserver {
            Task { @MainActor in AppModel.shared.libraryDidChange() }
        }
    }

    /// Cuándo toca elegir fotos nuevas, o `nil` si la renovación automática está apagada.
    /// Cada «siguiente» adelanta una foto, así que la vuelta se completa antes.
    var nextRefresh: Date? {
        guard let lastRefresh, let every = config.refreshInterval else { return nil }
        return lastRefresh.addingTimeInterval(every - TimeInterval(offset) * config.photoDuration)
    }

    /// Elige fotos nuevas si ya toca o si las que hay no se eligieron con los ajustes de ahora.
    func refreshIfStale() {
        guard hasAccess, config.isReady, !isBuilding else { return }
        offset = SharedStore.state.offset   // pudo cambiar con el botón del widget
        let isDue = nextRefresh.map { $0 <= .now } ?? false
        if isDue || !poolMatchesConfig { rebuild() }
    }

    private var poolMatchesConfig: Bool {
        guard !items.isEmpty, let poolConfig else { return false }
        return !config.needsNewPool(comparedTo: poolConfig)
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
                if self.hasAccess { self.startUsingLibrary() }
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
            let isAvailable = PhotoLibrary.isAvailable
            await MainActor.run {
                self.albums = albums
                self.libraryCount = library.count
                self.recentAssetIDs = library.recent
                self.loadingAlbums = false
                // Olvida los álbumes elegidos que ya no existen (si la biblioteca responde).
                guard isAvailable else { return }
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
            // Si se volvió a como estaba, las fotos que hay siguen valiendo.
            if isBuilding || !poolMatchesConfig { rebuild() }
        }
    }

    /// Elige otras fotos al azar y actualiza el widget.
    func rebuild() {
        guard hasAccess else { return }
        // Sin álbumes marcados no hay de dónde elegir: el widget sigue con las fotos que tenía.
        guard config.isReady else { return stopBuilding() }

        buildTask?.cancel()
        let config = config
        isBuilding = true
        lastError = nil
        progress = 0
        progressText = ""
        buildTask = Task {
            do {
                let manifest = try await PoolBuilder.build(config: config) { value, text in
                    guard !Task.isCancelled else { return }
                    self.progress = value
                    self.progressText = text
                }
                try Task.checkCancellation()
                SharedStore.state = WidgetState()
                offset = 0
                isBuilding = false
                setPool(manifest)
                if manifest.items.isEmpty {
                    lastError = config.source == .library
                        ? String(localized: "No se encontraron fotos en tu biblioteca.")
                        : String(localized: "No se encontraron fotos en esos álbumes.")
                }
            } catch {
                // Cancelada: ya hay otra selección en marcha o dejó de hacer falta.
                guard !Task.isCancelled else { return }
                isBuilding = false
                lastError = error.localizedDescription
            }
            removeGonePhotos()   // por si se ocultó alguna mientras se preparaban
        }
    }

    private func stopBuilding() {
        buildTask?.cancel()
        isBuilding = false
        lastError = nil
    }

    /// Pone estas fotos en rotación y borra las copias que ya no hacen falta.
    private func setPool(_ manifest: Manifest) {
        SharedStore.manifest = manifest
        items = manifest.items
        lastRefresh = manifest.generatedAt
        poolConfig = manifest.config
        // Mientras se preparan fotos nuevas, sus copias todavía no están en ninguna lista.
        if !isBuilding { PoolBuilder.removeUnusedFiles(keeping: Set(manifest.items.map(\.file))) }
        WidgetCenter.shared.reloadAllTimelines()
        measureStorage()
    }

    /// Fotos avisa de cada cambio, a veces muchos seguidos: se mira como mucho cada dos segundos.
    private func libraryDidChange() {
        guard cleanupTask == nil else { return }
        cleanupTask = Task {
            try? await Task.sleep(for: .seconds(2))
            cleanupTask = nil
            removeGonePhotos()
        }
    }

    /// Quita del widget las fotos que se borraron o se ocultaron en Fotos.
    private func removeGonePhotos() {
        guard hasAccess, !items.isEmpty else { return }
        let ids = items.map(\.id)
        Task {
            let gone = await Task.detached(priority: .utility) { PhotoLibrary.goneIDs(among: ids) }.value
            let kept = items.filter { !gone.contains($0.id) }
            guard kept.count < items.count else { return }
            setPool(Manifest(items: kept, generatedAt: lastRefresh ?? .now, config: poolConfig))
            if kept.isEmpty { refreshIfStale() }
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
            lastError = String(localized: "No se pudo cambiar el inicio automático: \(error.localizedDescription)")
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
        if isBuilding { return progressText.isEmpty ? String(localized: "Preparando fotos…") : progressText }
        if !config.isReady {
            return photoCount > 0
                ? String(localized: "Elige al menos un álbum. Hasta entonces siguen las fotos de antes.")
                : String(localized: "Elige al menos un álbum")
        }
        guard photoCount > 0 else { return String(localized: "Sin fotos todavía") }
        let photos = String(localized: "\(photoCount) fotos en memoria")
        guard let lastRefresh else { return photos }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        let when = formatter.localizedString(for: lastRefresh, relativeTo: .now)
        return String(localized: "\(photos) · renovadas \(when)")
    }
}
