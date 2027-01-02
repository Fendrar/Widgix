import WidgetKit

struct PhotoEntry: TimelineEntry {
    var date: Date
    var item: PhotoItem?
    var imageData: Data?            // la foto ya recortada, en JPEG para que el timeline pese poco
    var showCaption = false
    var showNextButton = false
    var isPlaceholder = false
}

/// Le da al sistema las próximas fotos de cada widget, recortadas a su tamaño.
///
/// Cada tanda cubre unas dos horas (como mucho `PhotoRenderer.maxTimelineEntries` fotos)
/// y al acabar macOS pide la siguiente.
struct PhotoProvider: TimelineProvider {
    func placeholder(in context: Context) -> PhotoEntry {
        StaleProcess.exitIfUpdated()
        return PhotoEntry(date: .now, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (PhotoEntry) -> Void) {
        StaleProcess.exitIfUpdated()
        completion(entries(for: context, count: 1)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhotoEntry>) -> Void) {
        StaleProcess.exitIfUpdated()
        let list = entries(for: context, count: entryCount(intervalMinutes: SharedStore.config.intervalMinutes))
        // Si aún no hay fotos, vuelve a mirar en media hora.
        let policy: TimelineReloadPolicy = list[0].item == nil ? .after(.now.addingTimeInterval(30 * 60)) : .atEnd
        completion(Timeline(entries: list, policy: policy))
    }

    private func entryCount(intervalMinutes: Int) -> Int {
        let twoHours = Int((120 / Double(max(1, intervalMinutes))).rounded(.up))
        return min(PhotoRenderer.maxTimelineEntries, max(2, twoHours))
    }

    private func entries(for context: Context, count: Int) -> [PhotoEntry] {
        let items = SharedStore.manifest?.items ?? []
        guard !items.isEmpty else { return [PhotoEntry(date: .now)] }

        let config = SharedStore.config
        let offset = SharedStore.state.offset
        let widget = WidgetSize(context.family)
        var size = context.displaySize
        if size.width > 0, size.height > 0 {
            if !context.isPreview { SharedStore.setWidgetSize(size, for: widget) }
        } else {
            size = widget.defaultSize
        }
        let aspect = size.width / size.height

        let now = Date.now
        var rendered: [String: Data] = [:]   // en una tanda corta la misma foto puede salir dos veces
        return (0..<count).map { step in
            let date = step == 0 ? now
                : PhotoSchedule.slotStart(after: now, intervalMinutes: config.intervalMinutes, steps: step)
            var entry = PhotoEntry(date: date, showCaption: config.showCaption, showNextButton: config.showNextButton)
            if let item = PhotoSchedule.item(in: items, at: date, intervalMinutes: config.intervalMinutes,
                                             offset: offset, widgetAspect: aspect) {
                entry.item = item
                entry.imageData = rendered[item.id] ?? PhotoRenderer.jpegData(for: item, size: size)
                rendered[item.id] = entry.imageData
            }
            return entry
        }
    }
}
