import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel.shared

    func applicationWillFinishLaunching(_ notification: Notification) {
        registerURLHandler()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI pone su propio manejador de URLs al arrancar; volvemos a poner el nuestro.
        registerURLHandler()

        let launchedAtLogin: Bool = {
            guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
            return event.eventID == kAEOpenApplication
                && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        }()

        model.start()

        // Al iniciar sesión, Widgix arranca en segundo plano sin abrir la ventana
        // (salvo que todavía falte darle permiso o elegir álbumes).
        if launchedAtLogin && !model.needsSetup {
            DispatchQueue.main.async {
                for window in NSApp.windows where window.isVisible && window.canBecomeMain {
                    window.close()
                }
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    /// Abrir Widgix otra vez (desde Aplicaciones, Spotlight…) vuelve a mostrar la ventana.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag, let open = WindowOpener.shared.open {
            open()
            return false
        }
        return true
    }

    /// Sin ventana, la app sigue en segundo plano renovando las fotos.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func registerURLHandler() {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    /// Clic en el widget: abre la foto en Fotos o, si el widget estaba vacío, la ventana de Widgix.
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: string) else { return }
        if let id = WidgixLink.photoID(in: url) {
            model.showInPhotos(id: id)
        } else {
            WindowOpener.shared.open?()
            NSApp.activate()
        }
    }
}
