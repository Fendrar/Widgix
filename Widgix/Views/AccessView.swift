import SwiftUI

/// Se muestra hasta que Widgix tiene permiso para ver la biblioteca de Fotos.
struct AccessView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.stack")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tint)
                .frame(width: 96, height: 96)
                .glassEffect(.regular, in: .circle)

            Text("Widgix necesita ver tus fotos")
                .font(.title2.weight(.semibold))
            Text("Así puede elegirlas al azar para el widget.\nLas fotos no salen de tu Mac.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if model.authStatus == .notDetermined {
                Button("Permitir acceso a Fotos") { model.requestAccess() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            } else {
                Text("El acceso está desactivado. Actívalo en Ajustes del Sistema › Privacidad y seguridad › Fotos.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 380)
                Button("Abrir Ajustes del Sistema") { model.openPrivacySettings() }
                    .buttonStyle(.glass)
                    .controlSize(.large)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
