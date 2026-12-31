import SwiftUI

/// Ajustes del widget, en el inspector de la derecha.
struct SettingsPanel: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("previewSize") private var previewSize = WidgetSize.large

    var body: some View {
        Form {
            Section {
                Picker("Tamaño del widget", selection: $previewSize) {
                    ForEach(WidgetSize.available) { Text($0.label).tag($0) }
                }
                WidgetPreview(widget: previewSize)
                    .frame(maxWidth: .infinity)
            } header: {
                Text("Vista previa")
            } footer: {
                Text("Así se ve en tu widget. Cada foto se recorta a la forma del widget buscando caras, personas, mascotas y lo que más destaca. En los anchos salen sobre todo fotos horizontales; en los altos, verticales.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Fotos en memoria", selection: $model.config.poolSize) {
                    ForEach(WidgetConfig.poolSizeChoices(including: model.config.poolSize), id: \.self) {
                        Text("\($0)").tag($0)
                    }
                }
                .help("Cuántas fotos elegidas al azar tiene Widgix listas para el widget")

                Picker("Cambiar de foto cada", selection: $model.config.intervalMinutes) {
                    ForEach(WidgetConfig.intervalChoices, id: \.minutes) { Text($0.label).tag($0.minutes) }
                }

                Picker("Renovar las fotos", selection: $model.config.refreshHours) {
                    ForEach(WidgetConfig.refreshChoices, id: \.hours) { Text($0.label).tag($0.hours) }
                }
                .help("Cada cuánto Widgix cambia las fotos en memoria por otras elegidas al azar")
            } header: {
                Text("Parámetros")
            } footer: {
                Text(parametersFootnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Opciones") {
                Toggle("Mostrar álbum y fecha", isOn: $model.config.showCaption)
                    .help("En qué álbum tuyo está la foto (si está en alguno) y cuándo se hizo")
                Toggle("Botón «siguiente foto»", isOn: $model.config.showNextButton)
                Toggle("Excluir capturas de pantalla", isOn: $model.config.excludeScreenshots)
                if model.config.source == .albums {
                    Toggle("Repartir por igual entre álbumes", isOn: $model.config.balanceAlbums)
                }
            }

            Section {
                Toggle("Abrir al iniciar sesión", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }))
            } header: {
                Text("General")
            } footer: {
                Text("Al cerrar la ventana, Widgix sigue en segundo plano (sin icono) para renovar las fotos. Para volver aquí, abre Widgix otra vez; para cerrarlo del todo, pulsa ⌘Q.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Cómo añadir el widget") {
                Text("Clic derecho en el escritorio › **Editar widgets…** › busca **Widgix** y arrastra el tamaño que quieras. Puedes poner varios.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var parametersFootnote: String {
        let from = model.config.source == .library ? "de toda tu biblioteca" : "de los álbumes que marcaste"
        var text = "Las fotos en memoria se eligen al azar \(from)"
        if model.storageBytes > 0 {
            text += " y ocupan \(ByteCountFormatter.string(fromByteCount: model.storageBytes, countStyle: .file))"
        }
        text += ". "
        if model.isBuilding {
            text += "Renovándolas ahora…"
        } else if let next = model.nextRefresh {
            text += next <= .now ? "Se renuevan enseguida." : "Próxima renovación: \(next.formatted(.relative(presentation: .named)))."
        } else {
            text += "No cambian hasta que pulses «Mezclar fotos nuevas»."
        }
        return text
    }
}

// MARK: - Opciones de los parámetros

extension WidgetConfig {
    static let intervalChoices: [(minutes: Int, label: String)] = [
        (5, "5 minutos"), (10, "10 minutos"), (15, "15 minutos"), (30, "30 minutos"),
        (60, "1 hora"), (120, "2 horas"), (240, "4 horas"), (720, "12 horas"), (1440, "1 día"),
    ]

    static let refreshChoices: [(hours: Int, label: String, phrase: String?)] = [
        (1, "Cada hora", "cada hora"),
        (6, "Cada 6 horas", "cada 6 horas"),
        (12, "Cada 12 horas", "cada 12 horas"),
        (24, "Cada día", "cada día"),
        (72, "Cada 3 días", "cada 3 días"),
        (168, "Cada semana", "cada semana"),
        (0, "Nunca", nil),
    ]

    /// Las cantidades de siempre, más la guardada si es otra (de una versión anterior).
    static func poolSizeChoices(including current: Int) -> [Int] {
        Array(Set([50, 100, 200, 400, 800, current])).sorted()
    }

    /// «cada día», «cada hora»… o `nil` si la renovación automática está apagada.
    var refreshPhrase: String? {
        Self.refreshChoices.first { $0.hours == refreshHours }?.phrase
            ?? (refreshHours > 0 ? "cada \(refreshHours) horas" : nil)
    }
}
