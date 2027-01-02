import AppKit
import ImageIO
import Photos
import UniformTypeIdentifiers

/// Elige las fotos que van a rotar en el widget y las deja en la carpeta compartida.
///
/// El widget no puede leer la biblioteca de Fotos, así que la app le exporta copias JPEG
/// de 1600 px junto con el análisis de encuadre de cada una.
enum PoolBuilder {
    /// Lado mayor de las copias. Suficiente para los widgets extragrandes (704 pt) en pantalla Retina.
    private static let exportSide: CGFloat = 1600

    /// Proporciones (ancho / alto) aceptadas. Fuera quedan las panorámicas y las tiras verticales,
    /// que no se verían bien en casi ningún tamaño de widget.
    private static let usableAspect = 0.45...2.2

    private struct Pick {
        let asset: PHAsset
        let album: String   // álbum del que salió, por si la foto no está en ninguno tuyo
    }

    enum BuildError: LocalizedError {
        case libraryUnavailable, nothingDownloaded

        var errorDescription: String? {
            switch self {
            case .libraryUnavailable: String(localized: "La biblioteca de Fotos no está disponible ahora mismo.")
            case .nothingDownloaded: String(localized: "No se pudieron descargar fotos nuevas de iCloud. Revisa la conexión a internet.")
            }
        }
    }

    /// Las copias viejas no se borran aquí, sino al poner en marcha la selección nueva
    /// (`removeUnusedFiles`). Así, si algo falla o se cancela, el widget no se queda sin fotos.
    static func build(config: WidgetConfig,
                      progress: @escaping @MainActor (Double, String) -> Void) async throws -> Manifest {
        guard PhotoLibrary.isAvailable else { throw BuildError.libraryUnavailable }
        await progress(0, String(localized: "Eligiendo fotos…"))
        let picks = config.source == .library ? pickFromLibrary(config) : pickFromAlbums(config)
        try Task.checkCancellation()

        let fm = FileManager.default
        try fm.createDirectory(at: AppGroup.photosDir, withIntermediateDirectories: true)
        let old = SharedStore.manifest
        let previous = Dictionary((old?.items ?? []).map { ($0.id, $0) }) { first, _ in first }

        var items = [PhotoItem?](repeating: nil, count: picks.count)
        var done = 0

        // De cuatro en cuatro: bastante rápido sin llenar la memoria de fotos grandes.
        try await withThrowingTaskGroup(of: (Int, PhotoItem?).self) { group in
            var next = 0
            func startNext() {
                let index = next
                let pick = picks[index]
                next += 1
                group.addTask {
                    try Task.checkCancellation()
                    if var item = previous[pick.asset.localIdentifier], fm.fileExists(atPath: item.fileURL.path) {
                        // Ya estaba exportada; solo se actualiza el pie de foto, por si cambió.
                        item.album = PhotoLibrary.albumNames(for: pick.asset, fallback: pick.album)
                        item.date = pick.asset.creationDate
                        item.utcOffset = PhotoLibrary.captureOffset(of: pick.asset)
                        return (index, item)
                    }
                    return (index, await export(pick))
                }
            }

            for _ in 0..<min(4, picks.count) { startNext() }
            while let (index, item) = try await group.next() {
                items[index] = item
                done += 1
                await progress(Double(done) / Double(picks.count),
                               String(localized: "Preparando fotos \(done) de \(picks.count)…"))
                if next < picks.count { startNext() }
            }
        }

        var exported = items.compactMap { $0 }
        // Sin conexión no se pueden descargar las fotos que solo están en iCloud.
        if exported.isEmpty && !picks.isEmpty { throw BuildError.nothingDownloaded }
        let missing = picks.count - exported.count
        if missing > 0, let old, let oldConfig = old.config, config.drawsFromSamePhotos(as: oldConfig) {
            // El hueco de las que faltan lo llenan otras de la selección anterior.
            exported += stillUsable(old.items, excluding: Set(exported.map(\.id))).prefix(missing)
            exported.shuffle()
        }
        return Manifest(items: exported, generatedAt: .now, config: config)
    }

    /// Fotos de la selección anterior que conservan su copia y siguen visibles en la biblioteca.
    private static func stillUsable(_ items: [PhotoItem], excluding used: Set<String>) -> [PhotoItem] {
        let candidates = items.filter {
            !used.contains($0.id) && FileManager.default.fileExists(atPath: $0.fileURL.path)
        }
        let gone = PhotoLibrary.goneIDs(among: candidates.map(\.id))
        return candidates.filter { !gone.contains($0.id) }.shuffled()
    }

    // MARK: - Elegir

    /// Fotos al azar de toda la biblioteca.
    private static func pickFromLibrary(_ config: WidgetConfig) -> [Pick] {
        let all = PHAsset.fetchAssets(with: PhotoLibrary.imagesOnly)
        var picks: [Pick] = []
        for index in randomIndices(count: all.count, needed: config.poolSize) {
            let asset = all.object(at: index)
            if fits(asset, config) { picks.append(Pick(asset: asset, album: "")) }
            if picks.count == config.poolSize { break }
        }
        return picks
    }

    /// Reparte el total entre los álbumes elegidos y toma fotos al azar de cada uno.
    private static func pickFromAlbums(_ config: WidgetConfig) -> [Pick] {
        let collections = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: config.selectedAlbumIDs, options: nil)
        var albums: [(title: String, assets: PHFetchResult<PHAsset>)] = []
        collections.enumerateObjects { collection, _, _ in
            let assets = PHAsset.fetchAssets(in: collection, options: PhotoLibrary.imagesOnly)
            if assets.count > 0 { albums.append((collection.localizedTitle ?? String(localized: "Álbum"), assets)) }
        }
        guard !albums.isEmpty else { return [] }

        let quotas = quotas(sizes: albums.map(\.assets.count), total: config.poolSize, evenly: config.balanceAlbums)
        var seen = Set<String>()   // una foto puede estar en varios álbumes
        var picks: [Pick] = []
        for (album, quota) in zip(albums, quotas) {
            var taken = 0
            for index in randomIndices(count: album.assets.count, needed: quota) where taken < quota {
                let asset = album.assets.object(at: index)
                guard fits(asset, config), seen.insert(asset.localIdentifier).inserted else { continue }
                picks.append(Pick(asset: asset, album: album.title))
                taken += 1
            }
        }
        return picks.shuffled()
    }

    /// Cuántas fotos saca cada álbum. Repartiendo por igual, los álbumes pequeños ceden
    /// lo que no pueden llenar; si no, cada uno aporta en proporción a su tamaño.
    private static func quotas(sizes: [Int], total: Int, evenly: Bool) -> [Int] {
        guard evenly else {
            let sum = Double(sizes.reduce(0, +))
            return sizes.map { max(1, Int((Double(total) * Double($0) / sum).rounded())) }
        }
        var quotas = [Int](repeating: 0, count: sizes.count)
        var remaining = total
        let smallestFirst = sizes.indices.sorted { sizes[$0] < sizes[$1] }
        for (n, index) in smallestFirst.enumerated() {
            let share = remaining / (smallestFirst.count - n)
            quotas[index] = min(share, sizes[index])
            remaining -= quotas[index]
        }
        return quotas
    }

    /// Posiciones al azar de una lista de `count` fotos. Con listas enormes no se baraja todo:
    /// se toman de sobra (el triple) por si se descartan algunas.
    private static func randomIndices(count: Int, needed: Int) -> [Int] {
        guard count > 4000 else { return Array(0..<count).shuffled() }
        var indices = Set<Int>()
        let target = min(count, needed * 3 + 20)
        while indices.count < target { indices.insert(Int.random(in: 0..<count)) }
        return Array(indices).shuffled()
    }

    /// Descarta capturas de pantalla (si así se eligió) y fotos con proporciones extremas.
    private static func fits(_ asset: PHAsset, _ config: WidgetConfig) -> Bool {
        if config.excludeScreenshots && asset.mediaSubtypes.contains(.photoScreenshot) { return false }
        guard asset.pixelHeight > 0 else { return true }
        return usableAspect.contains(Double(asset.pixelWidth) / Double(asset.pixelHeight))
    }

    // MARK: - Exportar

    private static func export(_ pick: Pick) async -> PhotoItem? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true   // por si el original está solo en iCloud
        options.version = .current              // con las ediciones que hayas hecho en Fotos

        let image: NSImage? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: pick.asset, targetSize: CGSize(width: exportSide, height: exportSide),
                contentMode: .aspectFit, options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
        guard let cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }

        let file = fileName(for: pick.asset.localIdentifier)
        let url = AppGroup.photosDir.appendingPathComponent(file)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }

        let framing = PhotoAnalyzer.framing(of: cgImage)
        return PhotoItem(
            id: pick.asset.localIdentifier,
            file: file,
            date: pick.asset.creationDate,
            utcOffset: PhotoLibrary.captureOffset(of: pick.asset),
            album: PhotoLibrary.albumNames(for: pick.asset, fallback: pick.album),
            width: cgImage.width,
            height: cgImage.height,
            focusX: framing.focus.x,
            focusY: framing.focus.y,
            faces: framing.faces.map(NormRect.init),
            subject: framing.subject.map(NormRect.init))
    }

    /// El identificador de Fotos lleva barras y otros símbolos; para el archivo, solo letras y números.
    private static func fileName(for id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber ? $0 : "_" }) + ".jpg"
    }

    static func removeUnusedFiles(keeping files: Set<String>) {
        let fm = FileManager.default
        guard let existing = try? fm.contentsOfDirectory(atPath: AppGroup.photosDir.path) else { return }
        for file in existing where !files.contains(file) {
            try? fm.removeItem(at: AppGroup.photosDir.appendingPathComponent(file))
        }
    }
}
