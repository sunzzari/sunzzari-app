import Foundation

nonisolated enum TravelMoment: Equatable, Sendable {
    case trip(TravelSnapshot.TripSummary, day: TravelSnapshot.Day?, next: TravelSnapshot.Stop?, later: [TravelSnapshot.Stop])
    case upcoming(TravelSnapshot.TripSummary, days: Int)
    case empty
}

nonisolated enum TravelTimeline {
    private static let noTime = 100_000

    private static func calendar(_ trip: TravelSnapshot.TripSummary) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: trip.timeZoneID) ?? .current
        return calendar
    }

    private static func dayString(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func date(_ dayString: String, _ calendar: Calendar) -> Date? {
        let parts = dayString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func liveTrip(at now: Date, in snapshot: TravelSnapshot) -> TravelSnapshot.TripSummary? {
        snapshot.trips.first {
            let today = dayString(now, calendar($0))
            return $0.start <= today && $0.end >= today
        }
    }

    static func moment(at now: Date, in snapshot: TravelSnapshot) -> TravelMoment {
        if let trip = liveTrip(at: now, in: snapshot) {
            let calendar = calendar(trip)
            let today = dayString(now, calendar)
            guard let day = snapshot.days[trip.id]?.first(where: { $0.date == today }) else {
                return .trip(trip, day: nil, next: nil, later: [])
            }
            let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
            // Same rule as the trip screen's Up next: the first clock time still ahead.
            let ahead = day.stops.filter { $0.minute >= minute || $0.minute < 0 }
            let next = ahead.first { $0.exact } ?? ahead.first { $0.minute >= 0 && $0.minute < noTime }
            return .trip(trip, day: day, next: next, later: ahead.filter { $0 != next })
        }
        let coming = snapshot.trips
            .filter { $0.start > dayString(now, calendar($0)) }
            .min { $0.start < $1.start }
        guard let coming, let start = date(coming.start, calendar(coming)) else { return .empty }
        let calendar = calendar(coming)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: start).day ?? 0
        return .upcoming(coming, days: days)
    }

    /// When the widget's content can change: each stop passing, and each midnight in the trip's zone.
    static func changeDates(from now: Date, in snapshot: TravelSnapshot, days: Int = 3) -> [Date] {
        let trip = liveTrip(at: now, in: snapshot) ?? snapshot.trips.min { $0.start < $1.start }
        guard let trip else { return [now] }
        let calendar = calendar(trip)
        var dates: Set<Date> = [now]
        for offset in 0..<days {
            guard let midnight = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            dates.insert(midnight)
            let stops = snapshot.days[trip.id]?.first { $0.date == dayString(midnight, calendar) }?.stops ?? []
            for stop in stops where stop.minute >= 0 && stop.minute < noTime {
                if let passed = calendar.date(byAdding: .minute, value: stop.minute + 1, to: midnight) { dates.insert(passed) }
            }
        }
        if let end = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now)) { dates.insert(end) }
        return dates.filter { $0 >= now }.sorted()
    }

    static func dateRange(_ trip: TravelSnapshot.TripSummary) -> String {
        let calendar = calendar(trip)
        guard let start = date(trip.start, calendar), let end = date(trip.end, calendar) else { return "" }
        let short = Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day()
        return "\(start.formatted(short)) - \(end.formatted(short.year()))"
    }
}
