import Foundation
import WidgetKit

enum DinoWidgetSync {
    static func update(_ photos: [DinosaurPhoto]) {
        let dinos = photos.compactMap { photo -> WidgetDino? in
            guard let url = photo.cloudinaryURL, photo.timeOfDay != WidgetDinoStore.leftOut else { return nil }
            return WidgetDino(
                id: photo.id,
                url: url,
                slot: photo.timeOfDay.flatMap(DaySlot.init),
                days: photo.widgetDays.flatMap(WidgetDino.Days.init) ?? .any,
                motion: photo.widgetMotion ?? ""
            )
        }
        if WidgetDinoStore.save(dinos) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetDinoStore.widgetKind)
        }
    }
}
