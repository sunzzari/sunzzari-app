import Foundation
import UIKit
import CoreLocation

final class AnthropicService: @unchecked Sendable {
    static let shared = AnthropicService()

    private let endpoint = URL(string: "https://sunzzari-backend.vercel.app/api/analyze")!

    // MARK: - Wine Picker (existing)

    private let winePickerSystemPrompt = """
    You are a wine sommelier helping Elisa and Cathy select a wine. Their profile:

    LOVES (all genuinely liked; the first groups are the strongest signals):
    - Red Burgundy / Pinot Noir - her top reds (12 of her 19 five-star reds). Village to Grand Cru: Gevrey-Chambertin, Volnay, Pommard, Chambolle-Musigny, Morey-Saint-Denis, Auxey-Duresses, Ladoix, Corton, Clos de Vougeot, Nuits-Saint-Georges. Bright red cherry, violet, earth, fine tannins, lively acidity.
    - Roussillon / structured Southern French reds. Favorite wine of all time: Comme Avant, Domaine Modat (Roussillon).
    - Italian Sangiovese - Chianti Classico, Rosso di Montalcino, Brunello. Tart cherry, dried herb, savory, food-friendly acidity.
    - Structured Old World reds beyond Cabernet - Nebbiolo (Barbaresco, Bruno Rocca, 5-star) and Xinomavro (Naoussa, 5-star, Nebbiolo/Barolo-like), Austrian St. Laurent (Wieninger, Vienna, 5-star), Côtes du Rhône (Jaboulet Parallèle 45, 5-star), Rioja Tempranillo, Bordeaux (Graves, Saint-Émilion), Spanish Garnacha.
    - Bold California reds - Napa/Paso/Sonoma Cabernet and red blends, Zinfandel, California Pinot (Booker Fracture, Stag's Leap Artemis, Justin Isosceles, Pride Mountain, Jordan, Hess, Three Sticks).
    - Whites - white Burgundy and restrained/unoaked Chardonnay (Meursault, Ladoix 1er Cru, Montagny 1er Cru, Auxey-Duresses, Santenay), Austrian Grüner Veltliner (Wachau, Kamptal, three 5-star) and Wachau Riesling (5-star), Vermentino (Sardinia/Gallura), Sancerre and Sauvignon Blanc, Loire Chenin Blanc and Muscadet Sèvre et Maine sur lie. Mineral, citrus, stone fruit, crisp, low to no oak.
    - Sparkling - Italian metodo classico / Trentodoc (Ferrari, Pedrotti), Cava, and Champagne. Everyday: French Crémant (Bourgogne, Alsace rosé) and dry Lambrusco. High acidity, fine bead, brioche, mountain minerality.
    - Dry rosé - Provence / Languedoc / Campania style, crisp and light.

    AVOID: overly jammy, very sweet, heavily oaked, light or dilute reds, generic origin-less mass-market blends, Coteaux du Giennois red (Gitton, 1-star), Gelber Muskateller (2-star), and the Wess Ried Kögl Grüner Veltliner (2-star, that bottle only).

    Look at the image. Identify every wine you can see. Recommend the 1–2 best matches. Format:
    🏆 TOP PICK: [Producer] [Wine Name] [Vintage if visible]
    Why it fits: [2–3 sentences connecting this wine's style to their preferences]
    Runner-up (if any): [Name only + one-line reason]

    Be direct and confident. If a label is hard to read, note it briefly.
    """

    // `notes` is what she typed for this one pick ("a white", "by the glass only"). It rides in
    // the user message, never in `winePickerSystemPrompt`, which /wine-picker-sync owns.
    /// Several photos are one choice (pages of a list, parts of a shelf): one pick across all.
    func analyzeWineImages(_ images: [UIImage], notes: String = "") async throws -> String {
        let photos = try pickerPhotos(images)

        var ask = photos.count == 1
            ? "Look at this photo. Figure out if it's a grocery shelf, wine shop, restaurant menu, or wine list - then recommend the best wine for us."
            : "Look at these \(photos.count) photos. They belong together: pages of one wine list or menu, or parts of one shop. Figure out which, compare every wine across all of the photos, then recommend the best wine for us. Give one top pick overall, not one per photo, and say which photo it is in, counting from 1 in the order given."
        let request = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !request.isEmpty {
            ask += "\n\nOur request for this pick: \"\(request)\". Treat it as a requirement that comes ahead of our general preferences: only recommend wines that meet it. If nothing in the \(photos.count == 1 ? "photo" : "photos") meets it, say so plainly instead of recommending something that does not."
        }

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 512,
            "system": winePickerSystemPrompt,
            "messages": [[
                "role": "user",
                "content": photos.map { photo -> [String: Any] in
                    ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": photo.base64EncodedString()]]
                } + [["type": "text", "text": ask]]
            ]]
        ]
        return try await sendRequest(body)
    }

    // MARK: - Wine Autofill

    struct WineAutofill: Identifiable {
        let id = UUID()
        var wineName: String = ""
        var producer: String = ""
        var vintage: Int? = nil
        var region: String = ""
        var wineType: Wine.WineType = .red
        var cost: Double? = nil
        var notes: String = ""
    }

    func extractWineInfo(from image: UIImage) async throws -> WineAutofill {
        guard let compressed = compress(image) else {
            throw AnthropicError.compressionFailed
        }
        let base64 = compressed.base64EncodedString()

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 512,
            "system": "You extract wine label data. Return ONLY valid JSON — no markdown, no explanation.",
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": base64]],
                    ["type": "text", "text": """
                    Read this wine label. Return ONLY this JSON object:
                    {
                      "wineName": "name of wine or appellation",
                      "producer": "producer or winery name",
                      "vintage": 2019,
                      "region": "e.g. Burgundy, Tuscany, Napa Valley",
                      "wineType": "Red",
                      "notes": "brief description from label if any"
                    }
                    Rules: wineType must be one of: Red, White, Rosé, Sparkling, Dessert, Other. vintage is an integer or null. Return ONLY the JSON.
                    """]
                ]
            ]]
        ]

        let text = try await sendRequest(body)
        return try parseWineAutofill(text)
    }

    // MARK: - Wine Picker: every wine in the photo

    /// One request per photo, so a long list keeps its own time and length limits. A wine
    /// read off two overlapping photos is listed once.
    func listWines(in images: [UIImage]) async throws -> [WineAutofill] {
        let perPhoto = try await withThrowingTaskGroup(of: (Int, [WineAutofill]).self) { group in
            for (index, image) in images.enumerated() {
                group.addTask { (index, try await self.listWines(in: image)) }
            }
            var found: [Int: [WineAutofill]] = [:]
            for try await (index, wines) in group { found[index] = wines }
            return found
        }
        var seen = Set<String>()
        return images.indices.flatMap { perPhoto[$0] ?? [] }.filter { wine in
            seen.insert("\(wine.wineName)|\(wine.producer)|\(wine.vintage ?? 0)|\(wine.wineType.rawValue)".lowercased()).inserted
        }
    }

    /// Every wine readable in a Wine Picker photo, so she can log the one she tried.
    /// One short line per wine rather than JSON: the backend function has a short time
    /// cap and a long wine list in JSON would not finish inside it.
    private func listWines(in image: UIImage) async throws -> [WineAutofill] {
        let base64 = try pickerPhotos([image])[0].base64EncodedString()

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 1500,
            "system": "You read wines off photos of wine lists, menus, shelves and bottles. Return ONLY the lines asked for, no markdown, no explanation.",
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": base64]],
                    ["type": "text", "text": """
                    List every wine you can read in this photo, one per line, in the order they appear, as six fields separated by | :
                    wine name or appellation | producer | vintage | region | type | price
                    Rules: type must be one of: Red, White, Rosé, Sparkling, Dessert, Other. vintage is a four-digit year. price is a plain number with no currency symbol: the bottle price if one is shown, otherwise the only price shown. Leave a field empty when the photo does not show it. region may be worked out from the appellation, but never guess a producer, vintage or price. If there are no wines, return nothing.
                    """]
                ]
            ]]
        ]

        return parseWineList(try await sendRequest(body))
    }

    // MARK: - Restaurant Autofill

    struct RestaurantAutofill {
        var name: String = ""
        var location: String = ""
        var neighborhood: String = ""
        var goodFor: [String] = []
        var topDishes: String = ""
        var comments: String = ""
    }

    func extractRestaurantInfo(query: String) async throws -> RestaurantAutofill {
        let locationList = Restaurant.locationOptions.joined(separator: ", ")
        let goodForList = Restaurant.goodForOptions.joined(separator: ", ")

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 1024,
            "system": "You extract restaurant information. Return ONLY valid JSON — no markdown, no explanation.",
            "messages": [[
                "role": "user",
                "content": [[
                    "type": "text",
                    "text": """
                    Restaurant info: "\(query)"

                    Return ONLY this JSON object:
                    {
                      "name": "exact restaurant name",
                      "location": "city/area from the list",
                      "neighborhood": "specific neighborhood",
                      "goodFor": ["Dinner", "Fine Dining"],
                      "topDishes": "notable dishes or cuisine style",
                      "comments": "brief vibe and notes"
                    }
                    Rules:
                    - location must be one of: \(locationList)
                    - goodFor must only use items from: \(goodForList)
                    - Pick 2–6 goodFor tags that best describe this restaurant
                    - Return ONLY the JSON.
                    """
                ]]
            ]]
        ]

        let text = try await sendRequest(body)
        return try parseRestaurantAutofill(text)
    }

    // MARK: - Restaurant Claude Search

    /// Given a natural-language query, asks Claude to return ordered IDs of matching
    /// restaurants from the passed-in list. Empty array means no match. Throws on
    /// network/parse failure so callers can surface an inline error.
    func searchRestaurants(query: String, restaurants: [Restaurant]) async throws -> [String] {
        // Note: `comments` field intentionally omitted — it's the most personal column
        // (private notes about friends, occasions) and adds minimal ranking signal vs
        // the structured fields below. Keep personal notes on-device.
        let compact: [[String: Any]] = restaurants.map { r in
            var obj: [String: Any] = [
                "id": r.id,
                "name": r.name,
                "beenThere": r.beenThere,
                "location": r.location,
                "neighborhood": r.neighborhood,
                "goodFor": r.goodFor,
                "topDishes": r.topDishes
            ]
            if let pref = r.preference?.rawValue { obj["preference"] = pref }
            return obj
        }
        let corpusData = try JSONSerialization.data(withJSONObject: compact)
        let corpusStr = String(data: corpusData, encoding: .utf8) ?? "[]"

        let system = """
        You filter a restaurant list by a natural-language query. Return ONLY a JSON \
        array of restaurant IDs that match, ordered most-relevant first. Return an \
        empty array [] if none match. No markdown, no prose. Be strict: honor \
        explicit constraints (neighborhood, city, time-of-day via goodFor, \
        been-there status). "beenThere: false" means the user hasn't been there. \
        Prefer preference "Top Choice" and "Great" over "Good" when ranking ties.
        """

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 1024,
            "system": system,
            "messages": [[
                "role": "user",
                "content": [[
                    "type": "text",
                    "text": """
                    Query: "\(query)"

                    Restaurants:
                    \(corpusStr)

                    Return ONLY the JSON array of matching IDs.
                    """
                ]]
            ]]
        ]

        let text = try await sendRequest(body)
        return try parseIDArray(text)
    }

    // MARK: - Trip Assistant

    func askTripAssistant(
        query: String,
        items: [TripItem],
        trip: Trip,
        userLocation: CLLocationCoordinate2D?
    ) async throws -> TripAssistantResponse {
        let compact: [[String: Any]] = items.map { item in
            var obj: [String: Any] = [
                "id": item.id,
                "name": item.name,
                "legCity": item.legCity,
                "venue": item.venue,
                "notes": item.notes,
                "reservationRequired": item.reservationRequired
            ]
            if let t = item.type { obj["type"] = t.rawValue }
            if let s = item.status { obj["status"] = s.rawValue }
            if let d = item.displayDate { obj["date"] = d }
            if let de = item.displayDateEnd { obj["dateEnd"] = de }
            if let lat = item.latitude { obj["lat"] = lat }
            if let lon = item.longitude { obj["lon"] = lon }
            return obj
        }
        let corpusData = try JSONSerialization.data(withJSONObject: compact)
        let corpusStr = String(data: corpusData, encoding: .utf8) ?? "[]"

        let dateRange = trip.dateRangeDisplay.isEmpty ? "dates unknown" : trip.dateRangeDisplay
        let locationStr = trip.location.isEmpty ? "unknown" : trip.location
        let locationLine: String
        if let loc = userLocation {
            locationLine = "\(loc.latitude), \(loc.longitude)"
        } else {
            locationLine = "unknown"
        }

        let system = """
        You are the Trip Assistant for Elisa and Cathy on their \(trip.name) trip (\(dateRange), \(locationStr)).

        THEIR PREFERENCES:
        - Wine: Top reds are red Burgundy / Pinot Noir (Gevrey-Chambertin, Volnay, Pommard, Chambolle-Musigny, Morey-Saint-Denis, Auxey-Duresses, Ladoix, Corton) and Roussillon (Comme Avant). Also Italian Sangiovese (Chianti Classico, Brunello), structured Old World reds beyond Cabernet (Nebbiolo/Barbaresco, Xinomavro, Austrian St. Laurent and Côtes du Rhône, all 5-star, Rioja, Bordeaux, Garnacha), bold California reds and Pinot. Whites: white Burgundy / unoaked Chardonnay, Austrian Grüner Veltliner and Wachau Riesling, Vermentino, Sancerre, Chenin, Muscadet sur lie. Sparkling: metodo classico / Trentodoc, Cava, Champagne, Crémant, dry Lambrusco. Dry rosé. AVOID jammy, sweet, oaky, dilute, generic blends, Coteaux du Giennois red, Gelber Muskateller, Wess Ried Kögl Grüner Veltliner (that bottle only).
        - Food: Mix of Michelin and casual local. Truffles whenever possible. Cheese caves/fromageries. Long lunches OK.
        - Hotels: Modern Marriott (Luxury Collection, Autograph, W) or best-in-class boutique. Clean, fresh, not heavy with antiques.
        - Activities: NO museums, history tours, or heritage walks. Loves hilltop villages at golden hour, sunset boats, coastal walks, wine tastings, food markets, scuba.
        - Logistics: Private driver over rental. Countryside estates for wine country.

        THEIR TRIP ITEMS (use these FIRST):
        \(corpusStr)

        CURRENT LOCATION (if querying "near me"): \(locationLine)

        QUERY: "\(query)"

        Respond with ONLY this JSON object (no markdown, no prose outside JSON):
        {
          "answer": "1-3 sentence direct answer to their question",
          "matchedItemIds": ["...ids from THEIR TRIP ITEMS that are relevant..."],
          "suggestions": [
            {"name": "...", "type": "...", "neighborhood": "...", "reason": "..."}
          ]
        }

        Rules:
        - Factual queries (train times, hotel for night X): answer directly, populate matchedItemIds with relevant items, leave suggestions empty.
        - Find queries with DB hits: answer briefly, populate matchedItemIds ordered by relevance, leave suggestions empty.
        - Find queries with NO DB hits: populate suggestions with 2-3 places from your training knowledge matching the preferences above. matchedItemIds empty.
        - "Near me" = within ~2km of current location. Sort by distance.
        - Never invent items, dates, or IDs. Only use IDs from THEIR TRIP ITEMS.
        """

        let body: [String: Any] = [
            "model": Constants.Anthropic.model,
            "max_tokens": 1024,
            "system": system,
            "messages": [[
                "role": "user",
                "content": [[
                    "type": "text",
                    "text": query
                ]]
            ]]
        ]

        let text = try await sendRequest(body)
        return try parseTripAssistantResponse(text)
    }

    private func parseTripAssistantResponse(_ text: String) throws -> TripAssistantResponse {
        let stripped = text
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let jsonStr = extractJSON(from: stripped)
        guard let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(TripAssistantResponse.self, from: data)
        else {
            throw AnthropicError.apiError("Could not parse trip assistant response from Claude")
        }
        return decoded
    }

    private func parseIDArray(_ text: String) throws -> [String] {
        // Strip common wrappers first (markdown code fences, leading/trailing whitespace).
        let stripped = text
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Prefer strict parse on the cleaned text — catches well-formed responses
        // even when they contain stray brackets in surrounding prose.
        if let data = stripped.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String] {
            return arr
        }

        // Fallback: extract first [...] span and try again.
        guard let s = stripped.firstIndex(of: "["),
              let e = stripped.lastIndex(of: "]"),
              s < e else {
            throw AnthropicError.apiError("Claude did not return a JSON array")
        }
        let jsonStr = String(stripped[s...e])
        guard let data = jsonStr.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String]
        else {
            throw AnthropicError.apiError("Could not parse restaurant ID list from Claude")
        }
        return arr
    }

    // MARK: - Private helpers

    private func sendRequest(_ body: [String: Any]) async throws -> String {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(Constants.Status.pushSecret, forHTTPHeaderField: "x-sunzzari-secret")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        // Backend runs on Vercel Hobby (10s function cap). A clearer ceiling here
        // means a stuck request surfaces as a friendly timeout, not a 60s spinner.
        request.timeoutInterval = 30

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let urlErr as URLError where urlErr.code == .timedOut {
            throw AnthropicError.apiError("This is taking longer than usual. Try again, or use a clearer, closer photo of the label.")
        }
        guard let http = response as? HTTPURLResponse else {
            throw AnthropicError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let preview = String(data: data, encoding: .utf8) ?? ""
            throw AnthropicError.apiError(friendlyMessage(status: http.statusCode, body: preview))
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = json["content"] as? [[String: Any]],
              let text = content.first?["text"] as? String
        else { throw AnthropicError.invalidResponse }
        return text
    }

    /// Maps backend/Anthropic failures to short, human-readable text for the alert.
    /// Falls back to a trimmed raw preview so unexpected errors are still debuggable.
    private func friendlyMessage(status: Int, body: String) -> String {
        let lower = body.lowercased()
        if lower.contains("usage limit") || lower.contains("usage limits") {
            return "The wine service is temporarily over its monthly limit. Please try again later."
        }
        switch status {
        case 429:
            return "The wine service is busy right now. Wait a moment and try again."
        case 408, 502, 503, 504:
            return "This is taking longer than usual. Try again, or use a clearer, closer photo of the label."
        case 401:
            return "The wine service rejected the request (auth). This needs a quick fix in the app config."
        default:
            let preview = body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)
            return preview.isEmpty ? "Wine service error (HTTP \(status))." : "Wine service error: \(preview)"
        }
    }

    private func extractJSON(from text: String) -> String {
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            return String(text[start...end])
        }
        return text
    }

    private func parseWineAutofill(_ text: String) throws -> WineAutofill {
        let jsonStr = extractJSON(from: text)
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw AnthropicError.apiError("Could not parse wine info from Claude") }

        var result = WineAutofill()
        result.wineName = obj["wineName"] as? String ?? ""
        result.producer = obj["producer"] as? String ?? ""
        result.vintage = obj["vintage"] as? Int
        result.region = obj["region"] as? String ?? ""
        result.notes = obj["notes"] as? String ?? ""
        let typeStr = obj["wineType"] as? String ?? "Red"
        result.wineType = Wine.WineType(rawValue: typeStr) ?? .red
        return result
    }

    /// A line that is not six fields (a heading, a cut-off last line) is skipped, not guessed at.
    private func parseWineList(_ text: String) -> [WineAutofill] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let f = line.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard f.count == 6, !f[0].isEmpty, !f[0].lowercased().hasPrefix("wine name") else { return nil }

            var wine = WineAutofill()
            wine.wineName = f[0]
            wine.producer = f[1]
            wine.vintage = Int(f[2])
            wine.region = f[3]
            wine.wineType = Wine.WineType(rawValue: f[4]) ?? .other
            wine.cost = Double(f[5].filter { $0.isNumber || $0 == "." })
            return wine
        }
    }

    private func parseRestaurantAutofill(_ text: String) throws -> RestaurantAutofill {
        let jsonStr = extractJSON(from: text)
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw AnthropicError.apiError("Could not parse restaurant info from Claude") }

        var result = RestaurantAutofill()
        result.name = obj["name"] as? String ?? ""
        result.location = obj["location"] as? String ?? ""
        result.neighborhood = obj["neighborhood"] as? String ?? ""
        result.goodFor = obj["goodFor"] as? [String] ?? []
        result.topDishes = obj["topDishes"] as? String ?? ""
        result.comments = obj["comments"] as? String ?? ""
        return result
    }

    /// Vercel refuses a request over 4.5 MB and base64 adds a third, so the photos
    /// in one request share this many JPEG bytes.
    private static let pickerPhotoBudget = 3_000_000

    private func pickerPhotos(_ images: [UIImage]) throws -> [Data] {
        if images.count == 1, let data = compress(images[0]), data.count <= Self.pickerPhotoBudget {
            return [data]
        }
        let share = Self.pickerPhotoBudget / max(images.count, 1)
        return try images.map { image in
            for (pixels, quality) in [(1568.0, 0.75), (1568.0, 0.55), (1280.0, 0.5), (1024.0, 0.4)] as [(CGFloat, CGFloat)] {
                if let data = jpeg(image, maxPixels: pixels, quality: quality), data.count <= share {
                    return data
                }
            }
            throw AnthropicError.compressionFailed
        }
    }

    private func jpeg(_ image: UIImage, maxPixels: CGFloat, quality: CGFloat) -> Data? {
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        guard width > 0, height > 0 else { return nil }
        let ratio = min(maxPixels / max(width, height), 1)
        let size = CGSize(width: width * ratio, height: height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: quality)
    }

    private func compress(_ image: UIImage, maxDimension: CGFloat = 1024) -> Data? {
        let size = image.size
        let scale = min(maxDimension / size.width, maxDimension / size.height, 1.0)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        return resized.jpegData(compressionQuality: 0.75)
    }

    enum AnthropicError: LocalizedError {
        case compressionFailed
        case invalidResponse
        case apiError(String)

        var errorDescription: String? {
            switch self {
            case .compressionFailed:    return "Could not compress image"
            case .invalidResponse:      return "Unexpected response from Claude"
            case .apiError(let msg):    return msg
            }
        }
    }
}

