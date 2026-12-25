import Foundation

nonisolated enum DaySlot: String, Codable, CaseIterable, Sendable {
    case morning = "Morning"
    case midday = "Midday"
    case afternoon = "Afternoon"
    case comingHome = "Coming Home"
    case dinner = "Dinner"
    case evening = "Evening"
    case night = "Night"

    var startMinute: Int {
        switch self {
        case .morning:    return 360
        case .midday:     return 600
        case .afternoon:  return 840
        case .comingHome: return 1050
        case .dinner:     return 1110
        case .evening:    return 1230
        case .night:      return 1350
        }
    }

    var greeting: String {
        switch self {
        case .morning:    return "Good morning"
        case .midday:     return "Have a good day"
        case .afternoon:  return "Good afternoon"
        case .comingHome: return "Welcome home"
        case .dinner:     return "Dinner time"
        case .evening:    return "Cozy time"
        case .night:      return "Good night"
        }
    }
}

nonisolated struct WidgetDino: Codable, Equatable, Sendable {
    enum Days: String, Codable, Sendable {
        case any = "Any Day"
        case weekdays = "Weekdays"
        case weekends = "Weekends"
    }

    let id: String
    let url: String
    let slot: DaySlot?
    let days: Days
    let motion: String
}

nonisolated enum WidgetDinoStore {
    static let groupID = "group.com.sunzzari.Sunzzari"
    static let widgetKind = "DinoWidget"
    static let leftOut = "Left Out"

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    private static var listURL: URL? { container?.appendingPathComponent("widget-dinos.json") }

    static func load() -> [WidgetDino] {
        guard let url = listURL, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([WidgetDino].self, from: data)) ?? []
    }

    static func save(_ dinos: [WidgetDino]) -> Bool {
        let sorted = dinos.sorted { $0.id < $1.id }
        guard let url = listURL, !sorted.isEmpty, sorted != load(),
              let data = try? JSONEncoder().encode(sorted) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
