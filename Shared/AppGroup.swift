import CoreGraphics
import Foundation

/// Carpeta que comparten la app y el widget.
///
/// El widget no tiene acceso a la biblioteca de Fotos, así que la app le deja aquí las fotos
/// ya exportadas y unos JSON con los ajustes. El identificador viene del Info.plist
/// (`AppGroupIdentifier`), que lo toma de `Config/Base.xcconfig`.
enum AppGroup {
    static let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? ""

    static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("Widgix", isDirectory: true)
    }

    static var photosDir: URL { containerURL.appendingPathComponent("Photos", isDirectory: true) }
    static var manifestURL: URL { containerURL.appendingPathComponent("manifest.json") }
    static var configURL: URL { containerURL.appendingPathComponent("config.json") }
    static var stateURL: URL { containerURL.appendingPathComponent("state.json") }
    static var widgetSizesURL: URL { containerURL.appendingPathComponent("sizes.json") }
}

/// Lectura y escritura de los JSON compartidos.
enum SharedStore {
    static var config: WidgetConfig {
        get { load(WidgetConfig.self, from: AppGroup.configURL) ?? WidgetConfig() }
        set { save(newValue, to: AppGroup.configURL) }
    }

    static var state: WidgetState {
        get { load(WidgetState.self, from: AppGroup.stateURL) ?? WidgetState() }
        set { save(newValue, to: AppGroup.stateURL) }
    }

    static var manifest: Manifest? {
        get { load(Manifest.self, from: AppGroup.manifestURL) }
        set { if let newValue { save(newValue, to: AppGroup.manifestURL) } }
    }

    /// Medidas reales de los widgets que hay en el escritorio, por tamaño. Las apunta cada widget
    /// para que la vista previa de la app recorte las fotos exactamente igual.
    static var widgetSizes: [WidgetSize: CGSize] {
        let saved = load([String: [Double]].self, from: AppGroup.widgetSizesURL) ?? [:]
        var sizes: [WidgetSize: CGSize] = [:]
        for (key, wh) in saved {
            guard let size = WidgetSize(rawValue: key), wh.count == 2, wh[0] > 0, wh[1] > 0 else { continue }
            sizes[size] = CGSize(width: wh[0], height: wh[1])
        }
        return sizes
    }

    static func setWidgetSize(_ points: CGSize, for size: WidgetSize) {
        var saved = load([String: [Double]].self, from: AppGroup.widgetSizesURL) ?? [:]
        let wh = [Double(points.width), Double(points.height)]
        // Cada widget lo apunta en cada recarga; solo se escribe si cambió.
        guard saved[size.rawValue] != wh else { return }
        saved[size.rawValue] = wh
        save(saved, to: AppGroup.widgetSizesURL)
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
