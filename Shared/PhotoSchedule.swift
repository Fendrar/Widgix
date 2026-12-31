import Foundation

/// Decide qué foto toca en cada momento.
///
/// No guarda nada: la foto depende solo de la hora, del intervalo, de cuántas veces se pulsó
/// «siguiente» y de la forma del widget. Por eso el widget y la vista previa de la app
/// siempre muestran la misma.
enum PhotoSchedule {
    static func item(in items: [PhotoItem], at date: Date = .now, intervalMinutes: Int, offset: Int,
                     widgetAspect: Double) -> PhotoItem? {
        let list = candidates(items, widgetAspect: widgetAspect)
        guard !list.isEmpty else { return nil }
        let slot = Int((date.timeIntervalSince1970 / interval(intervalMinutes)).rounded(.down))
        let index = (slot + offset) % list.count
        return list[index < 0 ? index + list.count : index]
    }

    /// En los widgets anchos (mediano y extragrande) una foto vertical se quedaría en una franja,
    /// así que ahí solo salen las horizontales, si hay bastantes. En los altos, al revés.
    static func candidates(_ items: [PhotoItem], widgetAspect: Double) -> [PhotoItem] {
        let fitting: [PhotoItem]
        if widgetAspect > 1.4 {
            fitting = items.filter { Double($0.width) >= Double($0.height) * 1.2 }
        } else if widgetAspect < 0.7 {
            fitting = items.filter { Double($0.height) >= Double($0.width) * 1.2 }
        } else {
            return items
        }
        return fitting.count >= max(10, items.count / 10) ? fitting : items
    }

    /// Cuándo empieza el turno que va `steps` posiciones después del actual.
    static func slotStart(after date: Date, intervalMinutes: Int, steps: Int) -> Date {
        let length = interval(intervalMinutes)
        let slot = (date.timeIntervalSince1970 / length).rounded(.down)
        return Date(timeIntervalSince1970: (slot + Double(steps)) * length)
    }

    private static func interval(_ minutes: Int) -> TimeInterval {
        TimeInterval(max(1, minutes) * 60)
    }
}
