import Foundation
import SwiftUI
import CoreLocation

struct TripItem: Identifiable, Codable {
    let id: String
    let url: String
    var name: String
    var type: ItemType?
    var priority: ItemPriority?
    var status: ItemStatus?
    var legCity: String
    var venue: String
    var notes: String
    var date: String?
    var dateEnd: String?
    var assignedToDate: String?
    var assignedToDateEnd: String?
    /// Notion `Time`: free text, a clock time or a rough word. See TripTime.
    var timeText: String = ""
    var address: String = ""
    var confirmationNumber: String = ""
    var bookedVia: String = ""
    var reservationRequired: Bool
    var reservationMade: Bool = false
    var tripRelationID: String?
    var latitude: Double?
    var longitude: Double?
    /// A chain's other branches, from the travel map server. Each is drawn as
    /// its own pin that opens this item.
    var branches: [Branch]? = nil
    /// Notion `Visited On`, yyyy-MM-dd in the trip's time zone. Nil is not visited.
    var visitedOn: String? = nil

    var isVisited: Bool { visitedOn != nil }

    var canBeVisited: Bool {
        switch type {
        case .flight?, .train?, .ferry?, .carRental?: return false
        default: return status != nil && status != .cancelled
        }
    }

    struct Branch: Codable {
        let address: String
        let latitude: Double
        let longitude: Double
    }

    var hasCoordinates: Bool { latitude != nil && longitude != nil }

    // The map tells pins apart by id, so a branch pin carries its item's id plus
    // a suffix, and every tap is mapped back with `placeID(of:)`. Same scheme as
    // the website (`lib/saved-pins.ts`). Notion ids never contain "~".
    static func branchID(_ itemID: String, _ index: Int) -> String { "\(itemID)~\(index + 1)" }

    static func placeID(of id: String) -> String {
        id.split(separator: "~", maxSplits: 1).first.map(String.init) ?? id
    }

    /// This item again, standing at one of its branches, for the map only.
    func atBranch(_ index: Int) -> TripItem? {
        guard let branch = branches?[safe: index] else { return nil }
        return TripItem(
            id: Self.branchID(id, index), url: url, name: name, type: type, priority: priority,
            status: status, legCity: legCity, venue: venue, notes: notes, date: date, dateEnd: dateEnd,
            assignedToDate: assignedToDate, assignedToDateEnd: assignedToDateEnd, timeText: timeText,
            address: branch.address, confirmationNumber: confirmationNumber, bookedVia: bookedVia,
            reservationRequired: reservationRequired, reservationMade: reservationMade,
            tripRelationID: tripRelationID, latitude: branch.latitude, longitude: branch.longitude,
            visitedOn: visitedOn
        )
    }

    /// Every pin this item puts on the map: its own, then one per branch.
    var mapAnnotations: [TripItemAnnotation] {
        guard let latitude, let longitude else { return [] }
        let main = TripItemAnnotation(item: self, coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
        let extra = (branches ?? []).indices.compactMap { index -> TripItemAnnotation? in
            guard let copy = atBranch(index), let lat = copy.latitude, let lon = copy.longitude else { return nil }
            return TripItemAnnotation(item: copy, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
        return [main] + extra
    }

    /// What to show under the name once you are standing there.
    var confirmationLine: String? {
        let parts = [confirmationNumber, bookedVia].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " - ")
    }

    var displayDate: String? { assignedToDate ?? date }
    var displayDateEnd: String? { assignedToDateEnd ?? dateEnd }

    var displayDateParsed: Date? {
        guard let str = displayDate else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.date(from: str)
    }


    // MARK: - Enums

    enum ItemType: String, Codable, CaseIterable {
        case hotel     = "Hotel"
        case restaurant = "Restaurant"
        case activity  = "Activity"
        case flight    = "Flight"
        case train     = "Train"
        case ferry     = "Ferry"
        case carRental = "Car Rental"
        case other     = "Other"

        var colorHex: String {
            switch self {
            case .hotel:      return "#3B82F6"
            case .restaurant: return "#EF4444"
            case .activity:   return "#10B981"
            case .flight:     return "#8B5CF6"
            case .train:      return "#F59E0B"
            case .ferry:      return "#06B6D4"
            case .carRental:  return "#F97316"
            case .other:      return "#6B7280"
            }
        }

        var sfSymbol: String {
            switch self {
            case .hotel:      return "bed.double.fill"
            case .restaurant: return "fork.knife"
            case .activity:   return "figure.hiking"
            case .flight:     return "airplane"
            case .train:      return "tram.fill"
            case .ferry:      return "ferry.fill"
            case .carRental:  return "car.fill"
            case .other:      return "mappin"
            }
        }

        var color: Color { Color(hex: colorHex) }

        var sortOrder: Int {
            switch self {
            case .hotel:      return 0
            case .restaurant: return 1
            case .activity:   return 2
            case .flight:     return 3
            case .train:      return 4
            case .ferry:      return 5
            case .carRental:  return 6
            case .other:      return 7
            }
        }
    }

    enum ItemPriority: String, Codable, CaseIterable {
        case must     = "Must"
        case high     = "High"
        case optional = "Optional"

        var colorHex: String {
            switch self {
            case .must:     return "#EF4444"
            case .high:     return "#F97316"
            case .optional: return "#D1D5DB"
            }
        }

        var color: Color { Color(hex: colorHex) }

        var sortOrder: Int {
            switch self {
            case .must:     return 0
            case .high:     return 1
            case .optional: return 2
            }
        }
    }

    enum ItemStatus: String, Codable, CaseIterable {
        case confirmed         = "Confirmed"
        case assigned          = "Assigned"
        case reservationPending = "Reservation Pending"
        case shortlisted       = "Shortlisted"
        case researching       = "Researching"
        case cancelled         = "Cancelled"

        var colorHex: String {
            switch self {
            case .researching:       return "#9CA3AF"
            case .shortlisted:       return "#EAB308"
            case .assigned:          return "#3B82F6"
            case .reservationPending: return "#F97316"
            case .confirmed:         return "#22C55E"
            case .cancelled:         return "#EF4444"
            }
        }

        var color: Color { Color(hex: colorHex) }
    }
}

extension TripItem {
    /// Same text as `copyText` in elisa-travel-map `lib/geo.ts`. Never the
    /// venue: Notion's Provider / Venue holds booking companies too.
    var copyText: String {
        var place = name
        if type != .flight && type != .train {
            let bare = name.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !bare.isEmpty { place = bare }
        }
        return [place, address.isEmpty ? legCity : address].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The first clause of a note, capped hard. Cuts at the first sentence end
    /// or the first separator, so it reads as a fragment rather than a
    /// truncated sentence.
    var terseNote: String? {
        let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else {
            // No note: fall back to the venue, which is often the useful bit.
            let venue = venue.trimmingCharacters(in: .whitespacesAndNewlines)
            return venue.isEmpty || venue == name ? nil : venue
        }
        var fragment = note
        if let cut = Self.fragmentEnd(in: fragment) {
            fragment = String(fragment[fragment.startIndex..<cut])
        }
        fragment = fragment.trimmingCharacters(in: .whitespaces)
        if fragment.count > 62 {
            fragment = String(fragment.prefix(62)).trimmingCharacters(in: .whitespaces) + "..."
        }
        return fragment.isEmpty ? nil : fragment
    }

    /// Words whose period is part of the word, not a sentence end ("St. Peter", "Mt. Fuji").
    private static let abbreviations: Set<String> = ["st", "ste", "mt", "dr", "mr", "mrs", "ms", "no", "approx", "ca", "vs"]

    /// Where the first sentence or clause ends: a ";", a line break, or a "." that does not
    /// close an abbreviation.
    static func fragmentEnd(in text: String) -> String.Index? {
        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]
            if ch == ";" || ch == "\n" { return index }
            if ch == "." {
                let word = text[text.startIndex..<index].split(whereSeparator: { !$0.isLetter }).last.map { $0.lowercased() } ?? ""
                if !abbreviations.contains(word) { return index }
            }
            index = text.index(after: index)
        }
        return nil
    }
}

/// Elisa's three lists, 2026-12-27: "keep track of things that are reserved, keep
/// track of things that would most likely make sense on a given day but are not
/// reserved (assigned) and keep track of all things not assigned but i want to
/// keep as options throughout the trip (shortlisted)".
/// Elisa, 2026-12-27: "the levels musts be reserved (reservation made and confirmed) confirmed
/// (have to go that day, slotted in for that day) (assigned, could work for that day) and
/// shortlisted which is just not assigned at all to a day".
enum TripList: String, CaseIterable, Hashable {
    case reserved = "Reserved"
    case confirmed = "Confirmed"
    case assigned = "Assigned"
    case shortlisted = "Shortlisted"

    var color: Color {
        switch self {
        case .reserved:    return Color(hex: TripItem.ItemStatus.confirmed.colorHex)
        case .confirmed:   return Color(hex: "#14B8A6")
        case .assigned:    return Color(hex: TripItem.ItemStatus.assigned.colorHex)
        case .shortlisted: return Color(hex: TripItem.ItemStatus.shortlisted.colorHex)
        }
    }
}

extension TripItem.ItemStatus {
    /// Status Confirmed splits on Reservation Made: ticked is Reserved, unticked is Confirmed
    /// (going that day, nothing to book: the markets). Reservation Pending sits with Assigned:
    /// a booking was asked for, none exists yet.
    func list(reservationMade: Bool) -> TripList? {
        switch self {
        case .confirmed:                     return reservationMade ? .reserved : .confirmed
        case .assigned, .reservationPending: return .assigned
        case .shortlisted, .researching:     return .shortlisted
        case .cancelled:                     return nil
        }
    }
}

extension TripItem {
    var list: TripList? { status?.list(reservationMade: reservationMade) }

    /// The level name shown on the trip screen and the map.
    var listLabel: String? {
        guard let status else { return nil }
        switch status {
        case .reservationPending: return "Assigned, requested"
        case .cancelled:          return status.rawValue
        default:                  return list?.rawValue ?? status.rawValue
        }
    }

    var listColor: Color { list?.color ?? status?.color ?? .gray }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
