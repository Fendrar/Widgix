import Foundation

/// Cierra este proceso si Widgix se actualizó mientras seguía abierto.
///
/// El widget vive en su propio proceso y macOS no siempre lo cierra al sustituir la app. Entonces ve
/// que su versión no es la instalada, rechaza todo lo que prepara y el widget se queda congelado.
/// Al salir, macOS abre otro proceso, ya con la versión nueva, y repite la petición.
enum StaleProcess {
    /// La versión con la que arrancó el proceso. Hay que leerla al empezar: `Bundle` no abre el
    /// archivo hasta que se le pregunta, y tras actualizar ya daría la versión nueva.
    private static let running = version(in: Bundle.main.infoDictionary)

    static func rememberVersion() {
        _ = running
    }

    static func exitIfUpdated() {
        // Si no se puede leer la instalada (a mitad de la copia, por ejemplo), sigue como si nada.
        guard let running, let installed = version(in: installedInfo), installed != running else { return }
        exit(0)
    }

    private static var installedInfo: [String: Any]? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    private static func version(in info: [String: Any]?) -> String? {
        guard let name = info?["CFBundleShortVersionString"] as? String,
              let build = info?["CFBundleVersion"] as? String else { return nil }
        return "\(name) (\(build))"
    }
}
