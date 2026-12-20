import SwiftUI

@main
struct WidgixApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Widgix", id: "main") {
            ContentView()
                .environmentObject(AppModel.shared)
                .frame(minWidth: 1000, minHeight: 600)
        }
        .defaultSize(width: 1240, height: 760)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Divider()
                Button("Siguiente foto en el widget") { AppModel.shared.nextPhoto() }
                    .keyboardShortcut("n")
                Button("Mezclar fotos nuevas") { AppModel.shared.rebuild() }
                    .keyboardShortcut("r")
            }
        }
    }
}

/// Deja abrir la ventana de SwiftUI desde AppKit: al volver a abrir la app o al tocar el widget vacío.
@MainActor
final class WindowOpener {
    static let shared = WindowOpener()
    var open: (() -> Void)?
}
