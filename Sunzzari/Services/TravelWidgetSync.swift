import Foundation
import WidgetKit

enum TravelWidgetSync {
    private static func key(_ id: String) -> String { id.replacingOccurrences(of: "-", with: "") }

    static func update(trips: [Trip]) {
        var snapshot = TravelWidgetStore.load()
        snapshot.trips = trips.compactMap { trip -> TravelSnapshot.TripSummary? in
            guard trip.status != .completed, trip.status != .cancelled, let start = trip.departureDate else { return nil }
            let end = trip.returnDate ?? start
            guard end >= TripDayPlanner.today(in: trip.timeZoneID) else { return nil }
            return .init(id: key(trip.id), name: trip.name, location: trip.location,
                         start: String(start.prefix(10)), end: String(end.prefix(10)), timeZoneID: trip.timeZoneID)
        }
        .sorted { $0.start < $1.start }
        let kept = Set(snapshot.trips.map(\.id))
        snapshot.days = snapshot.days.filter { kept.contains($0.key) }
        commit(snapshot)
    }

    static func update(items: [TripItem], tripID: String) {
        var snapshot = TravelWidgetStore.load()
        guard snapshot.trips.contains(where: { $0.id == key(tripID) }) else { return }
        snapshot.days[key(tripID)] = TripDayPlanner.plans(for: items).map { plan in
            let stops = widgetOrder(plan.timeline + plan.anytime).filter { $0.item.type != .hotel }.map {
                TravelSnapshot.Stop(name: $0.item.name, label: $0.time.label, minute: $0.time.sortKey,
                                    exact: $0.time.exact, symbol: ($0.item.type ?? .other).sfSymbol,
                                    confirmed: $0.item.status == .confirmed,
                                    note: $0.item.type == .restaurant || $0.item.type == .activity ? $0.item.terseNote : nil,
                                    requested: $0.item.status == .reservationPending,
                                    reserved: $0.item.status == .confirmed ? $0.item.reservationMade : nil)
            }
            return .init(date: plan.dateString, number: plan.dayNumber, total: plan.totalDays,
                         city: plan.legCity, hotel: plan.hotel?.name, stops: stops, shortlisted: plan.options.count)
        }
        commit(snapshot)
    }

    /// Elisa, 2026-12-27: "i want you if you put "daytime" to go above the 6:30pm". An item whose
    /// time word says daytime sits after the afternoon and before the evening (5pm on); every
    /// other item keeps the planner's order, and items with no time at all stay at the end.
    /// Widget only: the planner and the map's lib/time.ts twin are unchanged.
    static func widgetOrder(_ items: [TripDayPlanner.PlannedItem]) -> [TripDayPlanner.PlannedItem] {
        let beforeEvening = 17 * 60 - 1
        func key(_ planned: TripDayPlanner.PlannedItem) -> Int {
            let word = (planned.time.label ?? "").lowercased()
            let daytime = planned.time.anytime && (word.contains("daytime") || word.contains("day time")
                || word.contains("during the day"))
            return daytime ? beforeEvening : planned.time.sortKey
        }
        return items.enumerated()
            .sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }
            .map(\.element)
    }

    /// The trip she is on, or the next one, so the widget has its days before she opens the trip.
    static func refresh() async {
        guard let trips = try? await TravelService.shared.fetchTrips().trips else { return }
        let current = trips.first(where: \.isLiveToday)
            ?? trips.filter(\.hasNotStarted).min { ($0.departureDate ?? "") < ($1.departureDate ?? "") }
        guard let current else { return }
        _ = try? await TravelService.shared.fetchTripItems(tripId: current.id)
    }

    private static func commit(_ snapshot: TravelSnapshot) {
        if TravelWidgetStore.save(snapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: TravelWidgetStore.widgetKind)
        }
    }
}
