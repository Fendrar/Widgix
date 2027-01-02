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
                        Text($0, format: .number).tag($0)
                    }
                }
                .help("Cuántas fotos elegidas al azar tiene Widgix listas para el widget")

                Picker("Cambiar de foto cada", selection: $model.config.intervalMinutes) {
                    ForEach(WidgetConfig.intervalChoices, id: \.self) { Text(WidgetConfig.intervalLabel(minutes: $0)).tag($0) }
                }

                Picker(selection: $model.config.refreshLaps) {
                    ForEach(WidgetConfig.refreshChoices, id: \.self) { Text(model.config.refreshChoice(laps: $0)).tag($0) }
                } label: {
                    Text("Renovar las fotos")
                } currentValueLabel: {
                    Text(model.config.refreshLabel(laps: model.config.refreshLaps))
                }
                .help("Cuándo Widgix cambia las fotos en memoria por otras elegidas al azar. El tiempo sale de los otros dos ajustes")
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

    /// Explica cómo van de la mano los tres parámetros.
    private var parametersFootnote: String {
        let config = model.config
        let count = config.poolSize
        let laps = config.refreshLaps
        var sentences = [String(localized: "Con \(count) fotos, \(config.onePerInterval), salen todas en \(config.lapDuration.roughly).")]
        // Frases enteras y no trozos sueltos: en otros idiomas el orden puede ser distinto.
        switch (laps, config.source) {
        case (0, _):
            sentences.append(String(localized: "Después vuelven a empezar, hasta que pulses «Mezclar fotos nuevas»."))
        case (1, .library):
            sentences.append(String(localized: "Después, Widgix elige otras \(count) al azar de toda tu biblioteca."))
        case (1, .albums):
            sentences.append(String(localized: "Después, Widgix elige otras \(count) al azar de los álbumes que marcaste."))
        case (_, .library):
            sentences.append(String(localized: "Tras \(laps) vueltas, Widgix elige otras \(count) al azar de toda tu biblioteca."))
        case (_, .albums):
            sentences.append(String(localized: "Tras \(laps) vueltas, Widgix elige otras \(count) al azar de los álbumes que marcaste."))
        }
        if model.isBuilding {
            sentences.append(String(localized: "Renovándolas ahora…"))
        } else if let next = model.nextRefresh {
            sentences.append(next <= .now
                ? String(localized: "Se renuevan enseguida.")
                : String(localized: "Próxima renovación: \(next.formatted(.relative(presentation: .named)))."))
        }
        if model.storageBytes > 0 {
            let size = ByteCountFormatter.string(fromByteCount: model.storageBytes, countStyle: .file)
            sentences.append(String(localized: "Ocupan \(size)."))
        }
        return sentences.joined(separator: " ")
    }
}

// MARK: - Opciones de los parámetros

extension WidgetConfig {
    /// Minutos que puede quedarse cada foto.
    static let intervalChoices = [5, 10, 15, 30, 60, 120, 240, 720, 1440]

    /// «5 minutos», «1 hora», «1 día»… en el idioma de la app.
    static func intervalLabel(minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.days, .hours, .minutes], width: .wide))
    }

    /// Vueltas completas antes de renovar las fotos; 0 = nunca.
    static let refreshChoices = [1, 2, 3, 0]

    /// Las cantidades de siempre, más la guardada si es otra (de una versión anterior).
    static func poolSizeChoices(including current: Int) -> [Int] {
        Array(Set([50, 100, 200, 400, 800, current])).sorted()
    }

    /// «Cada 8 horas», «Cada día»… según los otros dos ajustes.
    func refreshLabel(laps: Int) -> String {
        laps == 0 ? String(localized: "Nunca") : (TimeInterval(laps) * lapDuration).everyRoughly
    }

    /// Lo mismo, con el porqué: «Cada 8 horas · al verlas todas», «Cada 17 horas · tras 2 vueltas»…
    func refreshChoice(laps: Int) -> String {
        switch laps {
        case 0: refreshLabel(laps: 0)
        case 1: String(localized: "\(refreshLabel(laps: 1)) · al verlas todas")
        default: String(localized: "\(refreshLabel(laps: laps)) · tras \(laps) vueltas")
        }
    }

    /// «una cada 5 minutos», «una cada hora», «una cada día»…
    var onePerInterval: String {
        switch intervalMinutes {
        case let m where m >= 1440 && m % 1440 == 0: String(localized: "una cada \(m / 1440) días")
        case let m where m >= 60 && m % 60 == 0: String(localized: "una cada \(m / 60) horas")
        default: String(localized: "una cada \(intervalMinutes) minutos")
        }
    }
}

// MARK: - Tiempos redondeados

// Aquí solo están los plurales; los singulares («una hora», «Cada día») van en Localizable.xcstrings.
extension TimeInterval {
    /// «unas 8 horas», «un día», «unos 4 días»…
    var roughly: String {
        let (count, unit) = rounded
        return switch unit {
        case .hour: String(localized: "unas \(count) horas")
        case .day: String(localized: "unos \(count) días")
        case .week: String(localized: "unas \(count) semanas")
        case .month: String(localized: "unos \(count) meses")
        case .year: String(localized: "unos \(count) años")
        }
    }

    /// «Cada 8 horas», «Cada día», «Cada 4 días»…
    var everyRoughly: String {
        let (count, unit) = rounded
        return switch unit {
        case .hour: String(localized: "Cada \(count) horas")
        case .day: String(localized: "Cada \(count) días")
        case .week: String(localized: "Cada \(count) semanas")
        case .month: String(localized: "Cada \(count) meses")
        case .year: String(localized: "Cada \(count) años")
        }
    }

    private enum Unit { case hour, day, week, month, year }

    /// En la unidad más cómoda de leer: horas hasta casi un día, días hasta dos semanas…
    private var rounded: (count: Int, unit: Unit) {
        let days = self / 86_400
        func count(_ value: Double) -> Int { max(1, Int(value.rounded())) }
        return switch days {
        case ..<0.9: (count(days * 24), .hour)
        case ..<13.5: (count(days), .day)
        case ..<59: (count(days / 7), .week)
        case ..<540: (count(days / 30.44), .month)
        default: (count(days / 365.25), .year)
        }
    }
}
