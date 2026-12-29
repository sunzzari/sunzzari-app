import Foundation
import CoreLocation

/// Around Town, from the travel map's server.
///
/// The phone used to read the Restaurant Guide and Activities tables itself,
/// work out each place's region and colour, and geocode every row. The website
/// did all of that a second time in TypeScript, and the two drifted. Elisa,
/// 2026-09-30: "why are the travel map and sunzzari travel maps so diffuse? the
/// same data is used for both and the same features should be used for both".
///
/// So this app no longer decides where a place is. It asks the server for the
/// finished answer (`/api/around-town`), draws it, and keeps the last answer on
/// disk for offline. Looking a place up and saving its address and pin go
/// through the same server routes the website uses (`/api/places*`). Free
/// sources only on the server side: no Google call anywhere on this path.
final class AroundTownService: @unchecked Sendable {
    static let shared = AroundTownService()
    private init() {}

    private static let base = "https://elisa-travel-map.vercel.app"

    // MARK: - Places

    private struct Payload: Decodable {
        let places: [Place]
        /// Elisa's Map's area list. Missing from an answer cached by an older server.
        let areas: [AreaInfo]?
    }

    struct AreaInfo: Decodable {
        let id: String
        let label: String
        let lat: Double
        let lng: Double
        let radiusKm: Double
        let count: Int
    }

    struct Place: Decodable {
        struct Branch: Decodable {
            let address: String
            let lat: Double
            let lng: Double
            let fitArea: String?
            /// The wide area (LA includes Orange County). Missing from an
            /// answer cached by an older server.
            let region: String?
        }
        let id: String
        let name: String
        let kind: String
        let region: String?
        let neighborhood: String
        let location: String
        let preference: String?
        let goodFor: [String]
        let topDishes: String
        let comments: String
        let wantToTry: Bool
        let beenThere: Bool
        let address: String
        let baseColor: String
        let lat: Double?
        let lng: Double?
        let fitArea: String?
        let branches: [Branch]
    }

    private var diskURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sunzzari_around_town.json")
    }

    private func decode(_ data: Data) -> [AroundTownItem]? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return nil }
        let areas = (payload.areas ?? []).map {
            AroundTownItem.Area(
                region: AroundTownItem.Region(id: $0.id),
                label: $0.label,
                center: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng),
                radiusMeters: $0.radiusKm * 1000,
                count: $0.count
            )
        }
        lastAreas = areas
        DispatchQueue.main.async {
            for area in areas { AroundTownItem.Region.labels[area.region.id] = area.label }
        }
        return payload.places.map(AroundTownItem.init(place:))
    }

    /// The area menu from the last answer decoded, LA first.
    private(set) var lastAreas: [AroundTownItem.Area] = []

    /// The last answer the server gave, for a first paint and for offline.
    func cachedPlaces() -> [AroundTownItem]? {
        (try? Data(contentsOf: diskURL)).flatMap(decode)
    }

    /// Fresh places from the server. Throws when it cannot be reached or the
    /// answer does not parse; the caller keeps whatever is on disk.
    ///
    /// Asks the live route, which reads Notion on every request. This app saves
    /// "Want to Try", "Been There" and reviews to Notion itself, and the cached
    /// route was seen handing back an answer over an hour old, so a saved
    /// review would have looked unsaved on the next open. The cached route is
    /// only the fallback, for when the live one cannot answer.
    func fetchPlaces() async throws -> [AroundTownItem] {
        // Elisa's Map: every area (`world=1`), the area menu included.
        if let live = try? await send(URLRequest(url: URL(string: "\(Self.base)/api/around-town/live?world=1")!)),
           let items = decode(live) {
            try? live.write(to: diskURL, options: .atomic)
            return items
        }
        // The cached world answer is behind the site password; the app's key opens it.
        let data = try await send(URLRequest(url: URL(string: "\(Self.base)/api/around-town/world")!))
        guard let items = decode(data) else { throw ServiceError.badAnswer }
        try? data.write(to: diskURL, options: .atomic)
        return items
    }

    // MARK: - Search

    /// The server's reading of a typed question. The matching is done there, by
    /// the same code the website's search box runs; there is no Swift copy.
    struct SearchAnswer: Decodable, Equatable {
        /// Been / want / rated words in the question. Applied here, to this
        /// app's own copy of those ticks, which is newer than the server's.
        struct Filters: Decodable, Equatable {
            let wantToTry: Bool
            let haventBeen: Bool
            let beenThere: Bool
            let topChoice: Bool
        }
        /// Matching places, best first.
        let ids: [String]
        /// She asked for "near me". Worked out on this phone: the question is
        /// sent, her location never is.
        let nearMe: Bool
        let filters: Filters
        /// How the question was read, to show under the bar. Empty for a name.
        let understood: String
        /// Pins not to draw: she asked for an area and these branches of a
        /// matching chain are elsewhere. A place's id, or `id~n` for a branch.
        let hiddenPins: [String]?
        /// Matches outside the area asked for: what "Search everywhere" adds.
        let elsewhere: Int?
    }

    /// Which saved places match a name or a question such as "jian bing in
    /// rowland heights". Free: a keyword search, no Claude call.
    func search(_ query: String, area: AroundTownItem.Region?) async throws -> SearchAnswer {
        var components = URLComponents(string: "\(Self.base)/api/around-town/search")!
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "world", value: "1")]
        if let area { components.queryItems?.append(URLQueryItem(name: "area", value: area.id)) }
        // Every area is behind the site password, so the app's key goes along.
        guard let data = try? await send(URLRequest(url: components.url!)),
              let answer = try? JSONDecoder().decode(SearchAnswer.self, from: data)
        else { throw ServiceError.badAnswer }
        return answer
    }

    // MARK: - Lookup and save (same routes as the website)

    struct Match: Identifiable, Hashable, Decodable {
        let name: String
        let address: String
        let lat: Double
        let lng: Double
        var id: String { "\(lat),\(lng)" }
    }

    private struct LookupAnswer: Decodable {
        let matches: [Match]
        let note: String?
    }

    private struct SaveAnswer: Decodable {
        struct Location: Decodable { let placed: Bool }
        let location: Location?
    }

    private struct ErrorAnswer: Decodable { let error: String }

    enum ServiceError: LocalizedError {
        case badAnswer
        case offline
        case server(String)
        var errorDescription: String? {
            switch self {
            case .badAnswer, .offline: return "Could not reach the map server. Try again."
            case .server(let message): return message
            }
        }
    }

    /// Only the codes where the request never left the phone: a timed-out save may still have landed.
    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .cannotFindHost, .cannotConnectToHost
    ]

    private func send(_ request: URLRequest) async throws -> Data {
        var request = request
        // The app proves itself with the Notion key it already carries; the
        // server accepts it only if Notion says that key can open the
        // Restaurant Guide, then forgets it. No extra secret to set up anywhere.
        request.setValue(Constants.Notion.token, forHTTPHeaderField: "x-notion-token")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 20
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw ServiceError.offline
        } catch {
            throw ServiceError.badAnswer
        }
        guard let http = response as? HTTPURLResponse else { throw ServiceError.badAnswer }
        guard http.statusCode == 200 else {
            let message = (try? JSONDecoder().decode(ErrorAnswer.self, from: data))?.error
            throw message.map(ServiceError.server) ?? ServiceError.badAnswer
        }
        return data
    }

    /// Up to five candidate places for a name (or a typed street address),
    /// fenced to the place's own area by the server. Nothing is saved from here.
    func lookup(
        query: String, isRestaurant: Bool, neighborhood: String, location: String
    ) async throws -> (matches: [Match], note: String?) {
        var components = URLComponents(string: "\(Self.base)/api/places/lookup")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "kind", value: isRestaurant ? "restaurant" : "activity"),
            URLQueryItem(name: "neighborhood", value: neighborhood),
            URLQueryItem(name: "location", value: location)
        ]
        let data = try await send(URLRequest(url: components.url!))
        guard let answer = try? JSONDecoder().decode(LookupAnswer.self, from: data) else { throw ServiceError.badAnswer }
        return (answer.matches, answer.note)
    }

    // MARK: - A place that is not on the trip (same routes as the website)

    /// Places for a name or a pasted map link, near the trip's own pins. Nothing is saved from here.
    func lookupOffTrip(
        query: String, area: String, pins: [CLLocationCoordinate2D]
    ) async throws -> (matches: [Match], note: String?) {
        var components = URLComponents(string: "\(Self.base)/api/trip-items/lookup")!
        var items = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "area", value: area)]
        let lats = pins.map(\.latitude), lngs = pins.map(\.longitude)
        if let s = lats.min(), let n = lats.max(), let w = lngs.min(), let e = lngs.max() {
            items += [("s", s), ("w", w), ("n", n), ("e", e)].map { URLQueryItem(name: $0.0, value: "\($0.1)") }
        }
        components.queryItems = items
        // URLComponents leaves "+" as is and the server reads it as a space, which breaks a pasted link.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let data = try await send(URLRequest(url: components.url!))
        guard let answer = try? JSONDecoder().decode(LookupAnswer.self, from: data) else { throw ServiceError.badAnswer }
        return (answer.matches, answer.note)
    }

    private struct TripSaveAnswer: Decodable {
        struct Item: Decodable {
            let id: String
            let status: String?
            let assignedToDate: String?
        }
        let item: Item
    }

    /// Saves a looked-up place to a trip with its pin. `day` nil is Shortlisted.
    /// `onDay` is false when a day was asked for and the row did not land on it.
    func addToTrip(
        tripId: String, place: Match, name: String, type: TripItem.ItemType, legCity: String, day: String?, timeText: String
    ) async throws -> (id: String, onDay: Bool) {
        var request = URLRequest(url: URL(string: "\(Self.base)/api/trip-items")!)
        request.httpMethod = "POST"
        var body: [String: Any] = [
            "tripId": tripId, "name": name.trimmingCharacters(in: .whitespacesAndNewlines), "type": type.rawValue,
            "address": place.address, "lat": place.lat, "lng": place.lng, "legCity": legCity
        ]
        if let day {
            body["date"] = day
            body["time"] = timeText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        do {
            data = try await send(request)
        } catch ServiceError.offline {
            throw TravelService.TripItemWriteError.offline
        }
        guard let item = (try? JSONDecoder().decode(TripSaveAnswer.self, from: data))?.item else {
            throw TravelService.TripItemWriteError.readBackFailed("the server's answer could not be read")
        }
        TravelService.shared.invalidateItems(tripId: tripId)
        let landed = day == nil
            || (item.status == TripItem.ItemStatus.assigned.rawValue && item.assignedToDate?.prefix(10) == day?.prefix(10))
        return (item.id, landed)
    }

    /// Adds a restaurant through the server's one add gate (`POST /api/places`),
    /// the same route the website and Claude's and Gemini's add skills use. The
    /// server refuses a restaurant with no Location or Address (Elisa,
    /// 2026-10-08: "Block the add") and pins the address inside its area.
    /// `pin` is a tapped lookup match; `mapLink` a pasted Google or Apple Maps
    /// link, used only when there is no tapped match. Returns the new page ID
    /// and whether it landed on the map.
    func createRestaurant(_ r: Restaurant, pin: CLLocationCoordinate2D?, mapLink: String) async throws -> (id: String, placed: Bool) {
        var request = URLRequest(url: URL(string: "\(Self.base)/api/places")!)
        request.httpMethod = "POST"
        var body: [String: Any] = [
            "kind": "restaurant", "name": r.name, "location": r.location, "address": r.address,
            "neighborhood": r.neighborhood, "beenThere": r.beenThere, "thinkingAbout": r.thinkingAbout,
            "goodFor": r.goodFor, "topDishes": r.topDishes, "comments": r.comments
        ]
        if let preference = r.preference { body["preference"] = preference.rawValue }
        if let pin {
            body["lat"] = pin.latitude
            body["lng"] = pin.longitude
        } else if !mapLink.isEmpty {
            body["mapLink"] = mapLink
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        guard let answer = try? JSONDecoder().decode(CreateAnswer.self, from: data) else { throw ServiceError.badAnswer }
        return (answer.id, answer.location?.placed ?? false)
    }

    private struct CreateAnswer: Decodable {
        let id: String
        let location: SaveAnswer.Location?
    }

    /// How many Restaurant Guide rows are missing an address or pin, and how
    /// many wait on her review, from the server's one definition
    /// (`/api/places/incomplete`, the same count the address sweeper uses).
    func incompleteCounts() async throws -> (missing: Int, toVerify: Int) {
        let data = try await send(URLRequest(url: URL(string: "\(Self.base)/api/places/incomplete")!))
        struct Counts: Decodable { let missing: Int; let toVerify: Int }
        guard let c = try? JSONDecoder().decode(Counts.self, from: data) else { throw ServiceError.badAnswer }
        return (c.missing, c.toVerify)
    }

    /// Saves a place's address and pin. `pin` is the tapped match's spot; with
    /// none, the server pins the typed address itself or saves it unpinned.
    /// Returns whether the place ended up on the map.
    @discardableResult
    func saveLocation(pageID: String, address: String, pin: CLLocationCoordinate2D?) async throws -> Bool {
        let id = pageID.replacingOccurrences(of: "-", with: "")
        var request = URLRequest(url: URL(string: "\(Self.base)/api/places/\(id)")!)
        request.httpMethod = "PATCH"
        var body: [String: Any] = ["address": address]
        if let pin {
            body["lat"] = pin.latitude
            body["lng"] = pin.longitude
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        return (try? JSONDecoder().decode(SaveAnswer.self, from: data))?.location?.placed ?? false
    }
}
