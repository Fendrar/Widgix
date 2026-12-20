import Foundation

/// Enlaces `widgix://` con los que el widget le pide cosas a la app.
///
/// - `widgix://photo?id=…` abre esa foto en la app Fotos.
/// - `widgix://open` abre la ventana de Widgix.
enum WidgixLink {
    static let open = URL(string: "widgix://open")!

    static func photo(_ id: String) -> URL? {
        var components = URLComponents()
        components.scheme = "widgix"
        components.host = "photo"
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        return components.url
    }

    /// El identificador de la foto si el enlace es de tipo `photo`.
    static func photoID(in url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.host == "photo" else { return nil }
        return components.queryItems?.first { $0.name == "id" }?.value
    }
}
