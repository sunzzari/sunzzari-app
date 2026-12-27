import Foundation

/// Remembers the trip screen Elisa had open, so launching the app during a trip
/// puts her back on it instead of on Home.
///
/// Elisa, 2026-09-06: *"make sure to always allow me to open the app directly to
/// the travel page if thats what i had open before. before it was always taking
/// me to the home page. but when im traveling i want to go directly to the
/// travel page i was on."*
///
/// Deliberately narrow. It stores an id and a timestamp, not a navigation
/// graph, because a serialized nav path that no longer matches the app is a
/// launch crash and this is a screen she opens five times a day.
enum TravelResume {
    private static let tripKey = "sunzzari_resume_trip_id"
    private static let seenKey = "sunzzari_resume_seen_at"

    /// How long a trip screen stays resumable after she last looked at it.
    /// Covers "put the phone down at dinner, pick it up at breakfast" without
    /// resurrecting a trip she finished months ago.
    private static let window: TimeInterval = 36 * 60 * 60

    /// Called when the trip day screen appears.
    static func remember(tripID: String) {
        UserDefaults.standard.set(tripID, forKey: tripKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: seenKey)
        UserDefaults.standard.set(Screen.trip.rawValue, forKey: screenKey)
    }

    /// Called when she deliberately leaves travel, so the app stops resuming it.
    static func forget() {
        UserDefaults.standard.removeObject(forKey: tripKey)
        UserDefaults.standard.removeObject(forKey: seenKey)
        UserDefaults.standard.set(Screen.list.rawValue, forKey: screenKey)
    }

    /// The trip to reopen on launch, or nil.
    ///
    /// Resumes when the trip is LIVE today regardless of age, because during a
    /// trip that is exactly what she asked for. Otherwise it needs to have been
    /// seen recently, so a finished trip does not keep hijacking the launch.
    static func tripToResume(from trips: [Trip]) -> Trip? {
        guard let id = UserDefaults.standard.string(forKey: tripKey),
              let trip = trips.first(where: {
                  $0.id.replacingOccurrences(of: "-", with: "") == id.replacingOccurrences(of: "-", with: "")
              })
        else { return nil }

        if trip.isLiveToday { return trip }

        let seen = UserDefaults.standard.double(forKey: seenKey)
        guard seen > 0, Date().timeIntervalSince1970 - seen < window else { return nil }
        // Never resume something already over.
        guard trip.status != .completed, trip.status != .cancelled else { return nil }
        return trip
    }

    /// Trips read from the on-disk cache, so a resume works with no signal.
    /// Returns an empty array rather than throwing: failing to resume must
    /// never stop the app from launching.
    static func cachedTrips() -> [Trip] {
        TravelService.shared.tripsDiskCache() ?? []
    }

    // MARK: - Travel widget

    /// Elisa, 2026-12-27: "make a travel only widget for sunzzari app and make it
    /// openable to the last state it was used at".
    /// Elisa, 2026-12-27: "make sure when i clicke the widget it takes me to the
    /// travel map for today". On a trip, that wins over the last screen.
    static let widgetURL = TravelWidgetStore.openURL

    enum Screen: String { case list, trip }
    enum LastState { case list, trip(Trip) }

    private static let screenKey = "sunzzari_travel_last_screen"
    private static let dayKey = "sunzzari_travel_last_day"
    static let listID = "list"

    /// The travel screen in front right now, by the screen's own token: the
    /// same trip can be open under Home and under Hub at once. A tab switch
    /// clears it; going to the background does not.
    private static var visible: (token: UUID, id: String)?
    static var visibleID: String? { visible?.id }

    static func appeared(_ token: UUID, id: String) { visible = (token, id) }
    static func disappeared(_ token: UUID) {
        if visible?.token == token { visible = nil }
    }
    static func isVisible(_ token: UUID) -> Bool { visible?.token == token }
    private static var widgetOpenedAt: Date?
    private static var todayTripID: String?
    private static var shortlistedOnly = false

    static func rememberList() {
        UserDefaults.standard.set(Screen.list.rawValue, forKey: screenKey)
    }

    static func remember(day: String?, tripID: String) {
        UserDefaults.standard.set("\(tripID)|\(day ?? "")", forKey: dayKey)
    }

    static func widgetOpened(onTrip trip: Trip?, shortlisted: Bool = false) {
        widgetOpenedAt = Date()
        todayTripID = trip?.id
        shortlistedOnly = shortlisted && trip != nil
        NotificationCenter.default.post(name: .travelWidgetOpened, object: nil)
    }

    /// True once, for the trip screen that should jump to today's map.
    static func takeToday(tripID: String) -> Bool {
        // No time limit: on a slow connection the trip can take a while to load.
        guard todayTripID == tripID else { return false }
        todayTripID = nil
        widgetOpenedAt = nil
        return true
    }

    /// True once, after a tap on the widget's shortlisted line.
    static func takeShortlisted() -> Bool {
        defer { shortlistedOnly = false }
        return shortlistedOnly
    }

    /// The day to reopen, once, for a trip screen built right after a widget tap.
    /// Any other way into a trip keeps opening on All.
    static func dayToRestore(tripID: String) -> String? {
        guard let opened = widgetOpenedAt, Date().timeIntervalSince(opened) < 300 else { return nil }
        widgetOpenedAt = nil
        let parts = (UserDefaults.standard.string(forKey: dayKey) ?? "").split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == tripID, !parts[1].isEmpty else { return nil }
        return parts[1]
    }

    /// Where a widget tap lands: the trip she last had open, whatever its age,
    /// or the trip list.
    static func lastState(from trips: [Trip]) -> LastState {
        guard UserDefaults.standard.string(forKey: screenKey) == Screen.trip.rawValue,
              let id = UserDefaults.standard.string(forKey: tripKey),
              let trip = trips.first(where: {
                  $0.id.replacingOccurrences(of: "-", with: "") == id.replacingOccurrences(of: "-", with: "")
              })
        else { return .list }
        return .trip(trip)
    }
}

extension Notification.Name {
    static let travelWidgetOpened = Notification.Name("sunzzari.travelWidgetOpened")
}
