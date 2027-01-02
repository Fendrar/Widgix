import CoreGraphics
import Foundation

/// De dónde salen las fotos del widget.
enum PhotoSource: String, Codable {
    case library   // toda la biblioteca
    case albums    // solo los álbumes elegidos
}

/// Ajustes que elige el usuario en la app. El widget los lee de `config.json`.
struct WidgetConfig: Codable, Equatable {
    var source = PhotoSource.library
    var selectedAlbumIDs: [String] = []
    var poolSize = 200          // fotos en memoria
    var intervalMinutes = 30    // cada cuánto cambia la foto del widget
    var refreshLaps = 1         // tras cuántas vueltas completas se eligen fotos nuevas; 0 = solo a mano
    var balanceAlbums = true
    var excludeScreenshots = true
    var showCaption = true
    var showNextButton = true

    init() {}

    // Si al archivo le falta algún ajuste (por ejemplo, uno que se añadió en una versión
    // posterior), ese toma su valor por defecto y los demás se conservan.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = WidgetConfig()
        source = try c.decodeIfPresent(PhotoSource.self, forKey: .source) ?? defaults.source
        selectedAlbumIDs = try c.decodeIfPresent([String].self, forKey: .selectedAlbumIDs) ?? defaults.selectedAlbumIDs
        poolSize = try c.decodeIfPresent(Int.self, forKey: .poolSize) ?? defaults.poolSize
        intervalMinutes = try c.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? defaults.intervalMinutes
        refreshLaps = try c.decodeIfPresent(Int.self, forKey: .refreshLaps) ?? defaults.refreshLaps
        if !c.contains(.refreshLaps) {
            // Hasta la 1.2 se guardaban horas sueltas. De ahí solo se conserva el «nunca».
            let old = try decoder.container(keyedBy: OldKeys.self)
            if try old.decodeIfPresent(Int.self, forKey: .refreshHours) == 0 { refreshLaps = 0 }
        }
        balanceAlbums = try c.decodeIfPresent(Bool.self, forKey: .balanceAlbums) ?? defaults.balanceAlbums
        excludeScreenshots = try c.decodeIfPresent(Bool.self, forKey: .excludeScreenshots) ?? defaults.excludeScreenshots
        showCaption = try c.decodeIfPresent(Bool.self, forKey: .showCaption) ?? defaults.showCaption
        showNextButton = try c.decodeIfPresent(Bool.self, forKey: .showNextButton) ?? defaults.showNextButton
    }

    private enum OldKeys: CodingKey { case refreshHours }

    /// Hay de dónde sacar fotos.
    var isReady: Bool { source == .library || !selectedAlbumIDs.isEmpty }

    /// Lo que se queda cada foto en el widget.
    var photoDuration: TimeInterval { TimeInterval(max(1, intervalMinutes) * 60) }

    /// Lo que tardan en salir todas las fotos en memoria, una detrás de otra: una vuelta.
    var lapDuration: TimeInterval { TimeInterval(max(1, poolSize)) * photoDuration }

    /// Cada cuánto se renuevan las fotos en memoria, o `nil` si solo se hace con «Mezclar».
    /// Va por vueltas y no por horas: así ninguna se cambia sin haber salido.
    var refreshInterval: TimeInterval? {
        refreshLaps > 0 ? TimeInterval(refreshLaps) * lapDuration : nil
    }

    /// Cambios que obligan a elegir fotos nuevas. Los demás solo recargan el widget.
    func needsNewPool(comparedTo old: WidgetConfig) -> Bool {
        !drawsFromSamePhotos(as: old) || poolSize != old.poolSize
            || (source == .albums && balanceAlbums != old.balanceAlbums)
    }

    /// Las fotos se eligen entre las mismas, aunque cambie cuántas o cómo se reparten.
    func drawsFromSamePhotos(as old: WidgetConfig) -> Bool {
        guard source == old.source, excludeScreenshots == old.excludeScreenshots else { return false }
        // La selección de álbumes solo cuenta en el modo «Álbumes que elija».
        return source == .library || Set(selectedAlbumIDs) == Set(old.selectedAlbumIDs)
    }
}

/// Lo único que cambia el propio widget: cuántas veces se pulsó «siguiente».
struct WidgetState: Codable {
    var offset = 0
}

/// Las fotos que hay ahora en rotación.
struct Manifest: Codable {
    var items: [PhotoItem]
    var generatedAt: Date
    var config: WidgetConfig?   // con qué ajustes se eligieron; las versiones antiguas no lo guardaban
}

/// Una foto ya exportada a la carpeta compartida, con lo necesario para encuadrarla.
struct PhotoItem: Codable, Hashable, Identifiable {
    var id: String          // localIdentifier del PHAsset
    var file: String        // nombre del JPEG dentro de Photos/
    var date: Date?
    var utcOffset: Int?     // diferencia con UTC, en segundos, del lugar donde se hizo (macOS 27.3)
    var album: String       // tus álbumes donde está la foto, o "" si no está en ninguno
    var width: Int
    var height: Int
    var focusX: Double      // punto que conviene centrar (0…1), por si no hay caras ni sujeto
    var focusY: Double
    var faces: NormRect?    // caras principales (o mascotas, si no hay personas)
    var subject: NormRect?  // todo lo importante: personas, mascotas u objeto principal

    var fileURL: URL { AppGroup.photosDir.appendingPathComponent(file) }

    /// Pie de foto: el álbum y debajo la fecha. Si no está en ningún álbum, solo la fecha.
    var caption: (title: String, subtitle: String?) {
        album.isEmpty ? (day ?? "", nil) : (album, day)
    }

    /// El día que era donde se hizo la foto o, si no se sabe el lugar, el día que era aquí.
    private var day: String? {
        var style = Date.FormatStyle.dateTime.day().month(.wide).year()
        if let utcOffset, let timeZone = TimeZone(secondsFromGMT: utcOffset) { style.timeZone = timeZone }
        return date?.formatted(style)
    }
}

/// Rectángulo en proporciones de la foto (0…1), con el origen arriba a la izquierda.
struct NormRect: Codable, Hashable {
    var x, y, w, h: Double
}

extension NormRect {
    init(_ rect: CGRect) {
        let r = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        self.init(x: r.minX, y: r.minY, w: r.width, h: r.height)
    }

    /// El mismo rectángulo en píxeles de una imagen de `width` × `height`.
    func scaled(width: Double, height: Double) -> CGRect {
        CGRect(x: x * width, y: y * height, width: w * width, height: h * height)
    }
}
