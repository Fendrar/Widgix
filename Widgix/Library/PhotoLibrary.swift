import Photos

/// Grupos en los que se muestran los álbumes, en este orden.
enum AlbumSection: Int, CaseIterable, Identifiable {
    case mine, shared, smart

    var id: Int { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .mine: "Mis álbumes"
        case .shared: "Álbumes compartidos"
        case .smart: "Automáticos de Fotos"
        }
    }

    var icon: String {
        switch self {
        case .mine: "rectangle.stack"
        case .shared: "person.2"
        case .smart: "photo.on.rectangle.angled"
        }
    }
}

struct AlbumInfo: Identifiable, Hashable {
    let id: String
    let title: String
    let count: Int
    let section: AlbumSection
    let sortKey: Int            // orden dentro de su grupo (solo importa en los automáticos)
    let coverAssetID: String?
}

/// Consultas a la biblioteca de Fotos.
enum PhotoLibrary {
    /// Solo fotos: los vídeos no se pueden reproducir en un widget.
    static var imagesOnly: PHFetchOptions {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        return options
    }

    /// Álbumes automáticos que no aportan nada a un widget de fotos.
    private static let skippedSmartAlbums: Set<PHAssetCollectionSubtype> = [
        .smartAlbumAllHidden, .smartAlbumVideos, .smartAlbumSlomoVideos, .smartAlbumTimelapses,
    ]

    /// Orden de los álbumes automáticos; los que no están aquí van al final por nombre.
    private static let smartAlbumOrder: [PHAssetCollectionSubtype] = [
        .smartAlbumUserLibrary, .smartAlbumFavorites, .smartAlbumRecentlyAdded, .smartAlbumSelfPortraits,
        .smartAlbumDepthEffect, .smartAlbumPanoramas, .smartAlbumLivePhotos, .smartAlbumBursts,
        .smartAlbumLongExposures, .smartAlbumScreenshots,
    ]

    /// Cuántas fotos hay y unas pocas recientes para la portada del modo «Toda la biblioteca».
    static func librarySummary() -> (count: Int, recent: [String]) {
        let options = imagesOnly
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let all = PHAsset.fetchAssets(with: options)

        // Cinco repartidas entre las 40 más recientes, para que no sean todas de la misma tarde.
        let window = min(all.count, 40)
        var recent: [String] = []
        for i in stride(from: 0, to: window, by: max(1, window / 5)) where recent.count < 5 {
            recent.append(all.object(at: i).localIdentifier)
        }
        return (all.count, recent)
    }

    /// Nombres de tus álbumes que contienen la foto (dos como mucho), o `fallback` si no está en ninguno.
    static func albumNames(for asset: PHAsset, fallback: String = "") -> String {
        let collections = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        var names: [String] = []
        collections.enumerateObjects { collection, _, stop in
            if let title = collection.localizedTitle, !title.isEmpty, !names.contains(title) {
                names.append(title)
            }
            if names.count == 2 { stop.pointee = true }
        }
        return names.isEmpty ? fallback : names.joined(separator: " · ")
    }

    /// Diferencia con UTC, en segundos, del lugar donde se hizo la foto, o `nil` si no se sabe.
    static func captureOffset(of asset: PHAsset) -> Int? {
        guard #available(macOS 27.3, *), let date = asset.creationDate else { return nil }
        return asset.extendedMetadata.timeZone?.secondsFromGMT(for: date)
    }

    /// De esas fotos, las que ya no están en la biblioteca o están ocultas.
    static func goneIDs(among ids: [String]) -> Set<String> {
        guard isAvailable else { return [] }   // sin biblioteca no se puede saber
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary, .typeCloudShared, .typeiTunesSynced]
        var gone = Set(ids)
        // Al buscar por identificador, Fotos también devuelve las ocultas.
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: options).enumerateObjects { asset, _, _ in
            if !asset.isHidden { gone.remove(asset.localIdentifier) }
        }
        return gone
    }

    /// La biblioteca puede no estar disponible: por ejemplo, si está en un disco externo desconectado.
    static var isAvailable: Bool { PHPhotoLibrary.shared().unavailabilityReason == nil }

    static func fetchAlbums() -> [AlbumInfo] {
        var albums: [AlbumInfo] = []

        let smart = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil)
        smart.enumerateObjects { collection, _, _ in
            guard !skippedSmartAlbums.contains(collection.assetCollectionSubtype) else { return }
            let assets = PHAsset.fetchAssets(in: collection, options: imagesOnly)
            guard assets.count > 0 else { return }
            albums.append(AlbumInfo(
                id: collection.localIdentifier,
                title: collection.localizedTitle ?? String(localized: "Sin nombre"),
                count: assets.count,
                section: .smart,
                sortKey: smartAlbumOrder.firstIndex(of: collection.assetCollectionSubtype) ?? .max,
                coverAssetID: assets.lastObject?.localIdentifier))
        }

        let user = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        user.enumerateObjects { collection, _, _ in
            let assets = PHAsset.fetchAssets(in: collection, options: imagesOnly)
            guard assets.count > 0 else { return }
            let cover = PHAsset.fetchKeyAssets(in: collection, options: imagesOnly)?.firstObject ?? assets.lastObject
            albums.append(AlbumInfo(
                id: collection.localIdentifier,
                title: collection.localizedTitle ?? String(localized: "Sin nombre"),
                count: assets.count,
                section: collection.assetCollectionSubtype == .albumCloudShared ? .shared : .mine,
                sortKey: 0,
                coverAssetID: cover?.localIdentifier))
        }

        return albums.sorted {
            if $0.section != $1.section { return $0.section.rawValue < $1.section.rawValue }
            if $0.sortKey != $1.sortKey { return $0.sortKey < $1.sortKey }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
}

/// Avisa cada vez que cambia algo en la biblioteca de Fotos.
final class LibraryObserver: NSObject, PHPhotoLibraryChangeObserver {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    func photoLibraryDidChange(_ change: PHChange) { onChange() }
}
