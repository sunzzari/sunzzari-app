import Foundation

nonisolated struct TravelSnapshot: Codable, Equatable, Sendable {
    struct Stop: Codable, Equatable, Sendable {
        let name: String
        let label: String?
        let minute: Int
        let exact: Bool
        let symbol: String
        /// Nil in a file written before 2026-12-27: the widget then draws no mark.
        var confirmed: Bool? = nil
        /// What it is, in a few words. Restaurants and activities only.
        var note: String? = nil
        /// Reservation Pending: on the day, a booking asked for and not made.
        var requested: Bool? = nil
        /// Reservation Made, for a confirmed item: true is Reserved, false is Confirmed (no booking).
        /// Nil in a file written before the four levels: those confirmed items count as Reserved.
        var reserved: Bool? = nil
    }

    struct Day: Codable, Equatable, Sendable {
        let date: String
        let number: Int
        let total: Int
        let city: String
        let hotel: String?
        let stops: [Stop]
        /// Shortlisted places in this day's city, the trip screen's Shortlisted list.
        var shortlisted: Int? = nil
    }

    struct TripSummary: Codable, Equatable, Sendable {
        let id: String
        let name: String
        let location: String
        let start: String
        let end: String
        let timeZoneID: String
    }

    var trips: [TripSummary] = []
    var days: [String: [Day]] = [:]
}

nonisolated enum TravelWidgetStore {
    static let widgetKind = "TravelWidget"
    static let openURL = URL(string: "sunzzari://travel")!
    static let shortlistedURL = URL(string: "sunzzari://travel/shortlisted")!

    private static var fileURL: URL? { WidgetDinoStore.container?.appendingPathComponent("widget-travel.json") }

    static func load() -> TravelSnapshot {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return TravelSnapshot() }
        return (try? JSONDecoder().decode(TravelSnapshot.self, from: data)) ?? TravelSnapshot()
    }

    static func save(_ snapshot: TravelSnapshot) -> Bool {
        guard let url = fileURL, snapshot != load(), let data = try? JSONEncoder().encode(snapshot) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
