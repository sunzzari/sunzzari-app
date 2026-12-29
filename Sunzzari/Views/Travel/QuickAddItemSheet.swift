import SwiftUI

/// Add something to the trip from the road.
///
/// Writes a real Trip Item to Notion, so it shows up on the web itinerary and
/// on the trip's Notion page too, not just on this phone.
///
/// Two placements only, and they follow the status rules the trip skills
/// already enforce rather than inventing new ones:
///   - "Add to this day"  -> Status `Assigned`, WITH `Assigned to Date`
///   - "Just save it"     -> Status `Shortlisted`, no date
/// `Confirmed` is deliberately not offered: a trip item is never upgraded to
/// Confirmed without explicit approval, and a form typed on a phone cannot
/// carry that decision.
///
/// With `lookedUp` set it saves that place through the travel map server, which
/// writes the pin with the row.
struct QuickAddItemSheet: View {
    struct LookedUp {
        let place: AroundTownService.Match
        /// The cities the trip already uses. The server refuses any other.
        let cities: [String]
    }

    let trip: Trip
    /// The day being viewed, used for "add to this day" and for the leg. Nil
    /// offers only "Just save it".
    let dayString: String?
    let lookedUp: LookedUp?
    /// The new row's id, and false when a day was asked for and it did not land there.
    let onCreated: (_ id: String, _ onDay: Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var type: TripItem.ItemType = .restaurant
    @State private var addToDay: Bool
    @State private var legCity: String
    @State private var timeText = ""
    @State private var notes = ""

    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        trip: Trip, dayString: String?, legCity: String, lookedUp: LookedUp? = nil,
        onCreated: @escaping (_ id: String, _ onDay: Bool) -> Void
    ) {
        self.trip = trip
        self.dayString = dayString
        self.lookedUp = lookedUp
        self.onCreated = onCreated
        _name = State(initialValue: lookedUp?.place.name ?? "")
        _addToDay = State(initialValue: dayString != nil)
        var city = legCity
        if let cities = lookedUp?.cities, !cities.contains(legCity) {
            city = cities.count == 1 ? cities[0] : ""
        }
        _legCity = State(initialValue: city)
    }

    private var picksCity: Bool { (lookedUp?.cities.count ?? 0) > 1 }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving && !(picksCity && legCity.isEmpty)
    }

    /// The server's own list (`ADDABLE_TYPES`).
    private static let lookedUpTypes: [TripItem.ItemType] = [.restaurant, .activity, .hotel, .other]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(Color.sunText)
                        .submitLabel(.done)

                    Picker("Type", selection: $type) {
                        ForEach(lookedUp == nil ? TripItem.ItemType.allCases : Self.lookedUpTypes, id: \.self) { option in
                            Label(option.rawValue, systemImage: option.sfSymbol).tag(option)
                        }
                    }
                    .font(.system(.body, design: .serif))

                    if picksCity, let cities = lookedUp?.cities {
                        Picker("City", selection: $legCity) {
                            if legCity.isEmpty { Text("Choose").tag("") }
                            ForEach(cities, id: \.self) { Text($0).tag($0) }
                        }
                        .font(.system(.body, design: .serif))
                    }
                }
                .listRowBackground(Color.sunSurface)

                Section {
                    Picker("", selection: $addToDay) {
                        if dayString != nil { Text("Add to this day").tag(true) }
                        Text("Just save it").tag(false)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    if lookedUp == nil {
                        Text(addToDay
                             ? "Goes on \(friendlyDay) as a planned item."
                             : "Saved to the trip with no date, so it shows up as a candidate.")
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(Color.sunSecondary)
                    }
                }
                .listRowBackground(Color.sunSurface)

                if lookedUp == nil || addToDay {
                    Section {
                        TextField("Time (optional)", text: $timeText)
                            .font(.system(.body, design: .serif))
                        if lookedUp == nil {
                            TextField("Note (optional)", text: $notes, axis: .vertical)
                                .lineLimit(1...4)
                                .font(.system(.body, design: .serif))
                        }
                    } footer: {
                        if lookedUp == nil {
                            Text("Time takes anything: 9:30am, or morning, or evening. Leave it blank if you don't know.")
                                .font(.system(.caption, design: .serif))
                                .foregroundStyle(Color.sunSecondary)
                        }
                    }
                    .listRowBackground(Color.sunSurface)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(Color(hex: "#F97316"))
                    }
                    .listRowBackground(Color.sunSurface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.sunBackground)
            .navigationTitle("Add to \(trip.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color.sunSurface, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Color.sunSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().tint(Color.sunAccent)
                    } else {
                        Button(lookedUp == nil ? "Add" : "Save") { Task { await save() } }
                            .foregroundStyle(canSave ? Color.sunAccent : Color.sunSecondary)
                            .disabled(!canSave)
                    }
                }
            }
        }
    }

    private var friendlyDay: String {
        guard let dayString else { return "" }
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        parser.timeZone = TimeZone(identifier: "UTC")
        guard let date = parser.date(from: dayString) else { return dayString }
        let out = DateFormatter()
        out.dateFormat = "EEEE, MMMM d"
        out.timeZone = TimeZone(identifier: "UTC")
        return out.string(from: date)
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        let day = addToDay ? dayString : nil
        do {
            if let place = lookedUp?.place {
                let saved = try await AroundTownService.shared.addToTrip(
                    tripId: trip.id, place: place, name: name, type: type,
                    legCity: legCity, day: day, timeText: timeText
                )
                onCreated(saved.id, saved.onDay)
                dismiss()
                return
            }
            let created = try await TravelService.shared.createTripItem(
                tripId: trip.id,
                name: name,
                type: type,
                placement: day.map { .onDay($0) } ?? .saveForLater,
                legCity: legCity,
                timeText: timeText,
                notes: notes
            )
            onCreated(created.id, true)
            dismiss()
        } catch {
            // Keep everything she typed on screen. A failed write that also
            // eats the text is two problems instead of one.
            errorMessage = error.localizedDescription
            isSaving = false
        }
    }
}
