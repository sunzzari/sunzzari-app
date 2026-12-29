import SwiftUI
import CoreLocation
import MapKit

/// The during-the-trip screen: one day at a time, opening on today.
///
/// This exists because the map and the trip list answer "what is this trip",
/// and on a Thursday morning in Park City the question is "what is happening
/// today". Everything here is ordered for a ten-second skim, and everything it
/// needs is on disk, so it works with no signal.
/// What the day strip is filtering to.
///
/// `.all` is the default. The map is the screen; a day is something she opts
/// into. Elisa, 2026-09-08: "open the app to a very functional map 100% of the
/// time... and then ALSO to toggle today view which filters the map".
enum DaySelection: Equatable {
    case all
    case day(Int)
}

struct TripTodayView: View {
    let trip: Trip

    @State private var items: [TripItem] = []
    @State private var plans: [TripDayPlanner.DayPlan] = []
    @State private var selection: DaySelection = .all
    @State private var didFirstLoad = false
    @State private var builtAt = Date()
    @State private var screenToken = UUID()
    @State private var isLoading = true
    @State private var isRefreshing = false
    @State private var isOffline = false
    @State private var loadErrorMessage: String?
    @State private var detailItem: TripItem?
    @State private var userLocation: CLLocation?
    @State private var activeTypes: Set<TripItem.ItemType> = []
    /// Which of her three lists the map and the day show. Replaces "Confirmed
    /// only" (2026-09-06): Reserved alone is that view. Elisa, 2026-12-27, "Build
    /// all five", row 3: one filter with three switches.
    /// Elisa, 2026-12-27: "only make the reserved confirmed assigned shortlisted visible by toggle.
    /// otherwise default to only show reserved confirmed and assigned". Shortlisted shows only when
    /// she turns it on (or taps the widget's shortlisted line).
    static let defaultLists: Set<TripList> = [.reserved, .confirmed, .assigned]
    @State private var shownLists: Set<TripList> = TripTodayView.defaultLists
    /// Elisa, 2026-12-27: "like unless i try to filter i dont see all these but if i click a button
    /// like "filterE" i can check mark". The switches stay hidden until she taps Filter.
    @State private var showFilters = false
    @State private var showsVisited = true
    @State private var movingID: String?
    @State private var moveError: String?
    @State private var visitingID: String?
    @State private var visitError: String?
    /// Ticks not yet in a fresh load, by item id. A load that began before the
    /// tick must not undo it on screen.
    @State private var visitedEdits: [String: String?] = [:]
    @State private var loadSeq = 0

    // Ported from TripDetailView before it was retired: this is the one map
    // now, so everything that lived only there has to live here.
    @State private var searchQuery = ""
    @FocusState private var searchFocused: Bool
    @State private var lookup: Lookup?
    /// A looked-up place drawn on the map and saved nowhere.
    @State private var preview: AroundTownService.Match?
    @State private var savingPlace: AroundTownService.Match?
    @State private var saveNote: String?
    /// Pins of places saved from here, by item id: the server's pin list is
    /// cached for five minutes and would leave a new place off the map.
    @State private var savedPins: [String: CLLocationCoordinate2D] = [:]
    @State private var activeLegs: Set<String> = []
    @State private var nearMe = false
    @State private var isFullscreen = false
    @State private var mapSelectedID: String?
    @State private var mapBridge = TripMapBridge()
    @State private var showQuickAdd = false
    @State private var clusterItems: ClusterSelection?

    // Ask-about-this-trip. Reuses TripAssistantSheet rather than building a
    // second one: it already answers "where should I eat near here" against the
    // trip's own items, which is exactly what she asked for on this screen.
    @State private var showAssistant = false
    @State private var assistantQuery = ""
    @State private var assistantResponse: TripAssistantResponse?
    @State private var assistantError: String?
    @State private var assistantSelectedItemID: String?

    private struct Lookup {
        let text: String
        var isBusy = true
        var matches: [AroundTownService.Match] = []
        var message: String?
    }

    private var searchText: String { searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The look-up on screen: only while the search field still says what was looked up.
    private var currentLookup: Lookup? { lookup.flatMap { $0.text == searchText ? $0 : nil } }

    /// The day she has opened, or nil while the strip is on All.
    private var day: TripDayPlanner.DayPlan? {
        guard let index = selectedDayIndex, plans.indices.contains(index) else { return nil }
        return plans[index]
    }

    private var selectedDayIndex: Int? {
        if case .day(let index) = selection { return index }
        return nil
    }

    /// Every item still in play, dated or not. This is the map's pool on All,
    /// and it is what makes a trip with nothing scheduled show its places
    /// instead of an empty screen.
    private var liveItems: [TripItem] {
        items.filter { $0.status != nil && $0.status != .cancelled }
    }

    private var mapPool: [TripItem] {
        day.map { $0.scheduled.map(\.item) + $0.options } ?? liveItems
    }

    /// Quick add has to attach to a day. On All that is the day the trip would
    /// have opened on, so the + never goes dead just because no day is picked.
    private var quickAddDay: TripDayPlanner.DayPlan? {
        if let day { return day }
        let index = TripDayPlanner.openingIndex(in: plans, timeZoneID: trip.timeZoneID)
        return plans.indices.contains(index) ? plans[index] : nil
    }

    /// Resolved in the TRIP's timezone, never the phone's.
    private var tripToday: String { TripDayPlanner.today(in: trip.timeZoneID) }
    private var isToday: Bool { day?.dateString == tripToday }

    private var legs: [String] {
        Array(Set(items.map(\.legCity).filter { !$0.isEmpty })).sorted()
    }

    /// A tap on an event points at the map. Elisa, 2026-09-08: "instead of the
    /// event details coming up when you click on an event, i want it to be
    /// highlighted on the map. if i want to see the details i can click see
    /// more details off of the tile on the map."
    ///
    /// The details are still one tap away, on the (i) in the pin's callout.
    /// An item with no coordinate has no pin to point at, so for that one case
    /// the sheet is still the only way in - otherwise the tap would do nothing.
    private func select(_ item: TripItem) {
        guard let lat = item.latitude, let lon = item.longitude else {
            detailItem = item
            return
        }
        mapSelectedID = item.id
        mapBridge.focus(on: CLLocationCoordinate2D(latitude: lat, longitude: lon))
        mapBridge.selectPin(id: item.id)
    }

    private var anyVisited: Bool { liveItems.contains(where: \.isVisited) }

    private func isHiddenVisited(_ item: TripItem) -> Bool { !showsVisited && item.isVisited }

    /// One predicate for the map and the lists, so a toggle can never filter
    /// one and not the other.
    private func matches(_ item: TripItem) -> Bool {
        if isHiddenVisited(item) { return false }
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        if !activeTypes.isEmpty, !(item.type.map { activeTypes.contains($0) } ?? false) { return false }
        if !activeLegs.isEmpty, !activeLegs.contains(item.legCity) { return false }
        if let list = item.list, !shownLists.contains(list) { return false }
        if !q.isEmpty,
           !item.name.lowercased().contains(q),
           !item.venue.lowercased().contains(q),
           !item.notes.lowercased().contains(q) { return false }
        if nearMe {
            guard let loc = userLocation, let lat = item.latitude, let lon = item.longitude,
                  loc.distance(from: CLLocation(latitude: lat, longitude: lon)) <= 5000 else { return false }
        }
        return true
    }


    // MARK: - Body

    var body: some View {
        ZStack {
            Color.sunBackground.ignoresSafeArea()

            if isLoading && items.isEmpty {
                ProgressView().tint(Color.sunAccent)
            } else if items.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .navigationTitle(trip.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(Color.sunSurface, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAssistant = true } label: {
                    Image(systemName: "sparkles").foregroundStyle(Color.sunAccent)
                }
                .disabled(items.isEmpty)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showQuickAdd = true } label: {
                    Image(systemName: "plus").foregroundStyle(Color.sunAccent)
                }
                .disabled(quickAddDay == nil)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard !isRefreshing else { return }
                    Task {
                        isRefreshing = true
                        await load(force: true)
                        isRefreshing = false
                    }
                } label: {
                    if isRefreshing {
                        ProgressView().tint(Color.sunAccent)
                    } else {
                        Image(systemName: "arrow.clockwise").foregroundStyle(Color.sunAccent)
                    }
                }
            }
        }
        .sheet(item: $detailItem) { shown in
            let current = items.first { $0.id == TripItem.placeID(of: shown.id) } ?? shown
            ItemDetailSheet(
                item: shown,
                userLocation: userLocation,
                isVisited: current.isVisited,
                onToggleVisited: current.canBeVisited ? { toggleVisited(current) } : nil
            )
        }
        .sheet(isPresented: $showAssistant) {
            TripAssistantSheet(
                items: items,
                trip: trip,
                userLocation: userLocation,
                onSelectItem: { item in
                    showAssistant = false
                    detailItem = item
                },
                query: $assistantQuery,
                response: $assistantResponse,
                errorMessage: $assistantError,
                selectedItemID: $assistantSelectedItemID
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $clusterItems) { selection in
            ClusterPickerSheet(items: selection.items) { item in
                clusterItems = nil
                detailItem = item
            }
        }
        .sheet(isPresented: $showQuickAdd) {
            if let day = quickAddDay {
                QuickAddItemSheet(
                    trip: trip,
                    dayString: day.dateString,
                    legCity: day.legCity,
                    onCreated: { _, _ in
                        // Re-read from Notion rather than splicing the returned
                        // item in: the day it lands on depends on the planner,
                        // not on what the form thinks it sent.
                        Task { await load(force: true) }
                    }
                )
            }
        }
        .sheet(item: $savingPlace) { place in
            QuickAddItemSheet(
                trip: trip,
                dayString: day?.dateString,
                legCity: day?.legCity ?? "",
                lookedUp: .init(place: place, cities: legs),
                onCreated: { id, onDay in showSaved(id: id, place: place, onDay: onDay) }
            )
        }
        .task { await load() }
        .onAppear {
            // Remember this screen so the next launch comes straight back here.
            TravelResume.remember(tripID: trip.id)
            TravelResume.appeared(screenToken, id: trip.id)
            openTodayMap()
            userLocation = LocationService.shared.lastKnownCoordinate.map {
                CLLocation(latitude: $0.latitude, longitude: $0.longitude)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ownLocationDidUpdate)) { _ in
            guard let coord = LocationService.shared.lastKnownCoordinate else { return }
            userLocation = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
        }
        .onDisappear { TravelResume.disappeared(screenToken) }
        .onReceive(NotificationCenter.default.publisher(for: .travelWidgetOpened)) { _ in
            openTodayMap()
            // The saved day is only for a screen this launch just built.
            if Date().timeIntervalSince(builtAt) < 3 { restoreWidgetDay() }
        }
        .onChange(of: selection) { _, _ in
            TravelResume.remember(day: day?.dateString, tripID: trip.id)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            filterBar
            if !searchText.isEmpty { lookupSection }
            if !plans.isEmpty { dayStrip }

            // Outside the ScrollView: the map stays put while the lists scroll.
            mapSection(
                pool: mapPool,
                scopeKey: day?.dateString ?? "all",
                title: day == nil ? "Everywhere on this trip" : "Around you",
                // On All the list right below names them.
                countsUnmapped: day != nil,
                // The open Filter panel, or the look-up and the keyboard, need the room.
                height: showFilters || !searchText.isEmpty ? 200 : (day == nil ? 340 : 260)
            )
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)

            if let preview { previewBar(preview) }

            // Above the list, not in it: the row she tapped can be far down.
            ForEach([visitError, moveError, saveNote].compactMap { $0 }, id: \.self) { message in
                Text(message)
                    .font(.system(size: 12, design: .serif))
                    .foregroundStyle(Color(hex: "#EF4444"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isOffline { offlineBanner }

                    if let day {
                        dayHeader(day)
                        if isToday, let next = upNext(in: day) { upNextCard(next) }
                        let pending = day.needsBooking.filter { !isHiddenVisited($0) }
                        if !pending.isEmpty { needsBookingCard(pending) }
                        if let hotel = day.hotel, !isHiddenVisited(hotel) { sleepingCard(hotel) }

                        dayList(day)
                        shortlistedSection(day)
                        tomorrowSection()
                    } else {
                        unmappedSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 40)
            }
            .refreshable { await load(force: true) }
        }
    }


    /// Search and Near me. Both came from the trip map, which no longer exists.
    private var filterBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.sunSecondary)
                TextField("Search this trip", text: $searchQuery)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(Color.sunText)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .onSubmit { if isMapLink(searchText) { lookUp() } }
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.sunSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.sunSurface)
            .clipShape(Capsule())

            Button {
                nearMe.toggle()
                if nearMe && userLocation == nil { LocationService.shared.requestLocationForNearMe() }
                mapSelectedID = nil
            } label: {
                Text(nearMe ? "Near me" : "Near me")
                    .font(.system(size: 12, weight: .semibold, design: .serif))
                    .foregroundStyle(nearMe ? Color.sunBackground : Color.sunSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(nearMe ? Color(hex: "#3B82F6") : Color.sunSurface)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - Look up a place off this trip

    /// Same test as the server's look-up route, which decides how the text is read.
    private func isMapLink(_ text: String) -> Bool {
        text.range(
            of: #"^https?://|\b(maps\.app\.goo\.gl|goo\.gl/maps|google\.[a-z.]+/maps|maps\.google\.|maps\.apple\.com)"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    private func lookUp() {
        let text = searchText
        guard !text.isEmpty, currentLookup?.isBusy != true else { return }
        searchFocused = false
        lookup = Lookup(text: text)
        let pins = liveItems.filter { $0.type != .flight }.compactMap { item -> CLLocationCoordinate2D? in
            guard let lat = item.latitude, let lon = item.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        Task {
            var result = Lookup(text: text, isBusy: false)
            do {
                let answer = try await AroundTownService.shared.lookupOffTrip(query: text, area: trip.location, pins: pins)
                result.matches = answer.matches
                result.message = answer.note ?? (answer.matches.isEmpty ? "No match" : nil)
            } catch AroundTownService.ServiceError.offline {
                result.message = "No connection. Look-up needs signal."
            } catch {
                result.message = error.localizedDescription
            }
            guard lookup?.text == text else { return }
            if isMapLink(text), result.matches.count == 1, searchText == text {
                showPreview(result.matches[0])
            } else {
                lookup = result
            }
        }
    }

    private func showPreview(_ place: AroundTownService.Match) {
        searchFocused = false
        preview = place
        lookup = nil
        searchQuery = ""
        saveNote = nil
        mapSelectedID = nil
    }

    private func clearPreview() {
        preview = nil
        mapSelectedID = nil
    }

    private func showSaved(id: String, place: AroundTownService.Match, onDay: Bool) {
        clearPreview()
        savedPins[id] = CLLocationCoordinate2D(latitude: place.lat, longitude: place.lng)
        saveNote = onDay ? nil : "Saved as Shortlisted, not on the day"
        Task {
            await load(force: true)
            guard let saved = items.first(where: { $0.id == id }) else { return }
            if let list = saved.list { shownLists.insert(list) }
            // The map refits when the pins change; selecting before that would lose the new pin.
            try? await Task.sleep(for: .milliseconds(600))
            if saved.hasCoordinates, mapPool.contains(where: { $0.id == id }), matches(saved) { select(saved) }
        }
    }

    private static let previewIDPrefix = "lookup-preview:"

    private func previewPin(_ place: AroundTownService.Match) -> TripItemAnnotation {
        TripItemAnnotation(
            item: TripItem(
                // The spot is in the id because the map keeps a pin it already has by id.
                id: Self.previewIDPrefix + place.id, url: "", name: Self.previewName(place),
                legCity: "", venue: "", notes: "", reservationRequired: false,
                latitude: place.lat, longitude: place.lng
            ),
            coordinate: CLLocationCoordinate2D(latitude: place.lat, longitude: place.lng),
            subtitleOverride: "Not saved"
        )
    }

    private static func previewName(_ place: AroundTownService.Match) -> String {
        place.name.isEmpty ? "Looked-up place" : place.name
    }

    private var lookupSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let found = currentLookup, found.isBusy {
                ProgressView().tint(Color.sunAccent)
            } else {
                if let message = currentLookup?.message {
                    Text(message)
                        .font(.system(size: 12, design: .serif))
                        .foregroundStyle(Color.sunSecondary)
                }
                if let found = currentLookup, !found.matches.isEmpty {
                    Text("Off this trip")
                        .font(.system(size: 10, weight: .semibold, design: .serif))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.sunSecondary)
                    ForEach(found.matches) { place in
                        Button { showPreview(place) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(Self.previewName(place))
                                    .font(.system(size: 14, weight: .semibold, design: .serif))
                                    .foregroundStyle(Color.sunText)
                                if !place.address.isEmpty {
                                    Text(place.address)
                                        .font(.system(size: 11, design: .serif))
                                        .foregroundStyle(Color.sunSecondary)
                                }
                            }
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Button("Look up off this trip") { lookUp() }
                        .font(.system(size: 13, weight: .medium, design: .serif))
                        .foregroundStyle(Color.sunAccent)
                        .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func previewBar(_ place: AroundTownService.Match) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.previewName(place))
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.sunText)
                    .lineLimit(1)
                Text("Not saved")
                    .font(.system(size: 11, design: .serif))
                    .foregroundStyle(Color.sunAccent)
            }
            Spacer(minLength: 0)
            Button("Save") { savingPlace = place }
                .font(.system(size: 13, weight: .semibold, design: .serif))
                .foregroundStyle(Color.sunAccent)
                .buttonStyle(.plain)
            Button("Remove") { clearPreview() }
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(Color.sunSecondary)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.sunSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Day strip

    private var dayStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { selection = .all }
                    } label: {
                        Text("All")
                            .font(.system(size: 13, weight: .semibold, design: .serif))
                            .foregroundStyle(selection == .all ? Color.sunBackground : Color.sunText.opacity(0.7))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(selection == .all ? Color.sunAccent : Color.sunSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    if let todayIndex = plans.firstIndex(where: { $0.dateString == tripToday }) {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { selection = .day(todayIndex) }
                        } label: {
                            Text("Today")
                                .font(.system(size: 13, weight: .semibold, design: .serif))
                                .foregroundStyle(selectedDayIndex == todayIndex ? Color.sunBackground : Color.sunAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(selectedDayIndex == todayIndex ? Color.sunAccent : Color.sunAccent.opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        let selected = index == selectedDayIndex
                        let today = plan.dateString == tripToday
                        let past = plan.dateString < tripToday
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { selection = .day(index) }
                        } label: {
                            VStack(spacing: 1) {
                                Text(weekday(plan.dateString))
                                    .font(.system(size: 10, weight: .semibold, design: .serif))
                                    .textCase(.uppercase)
                                    .opacity(0.7)
                                Text(shortDate(plan.dateString))
                                    .font(.system(size: 14, weight: .semibold, design: .serif))
                            }
                            .foregroundStyle(selected ? Color.sunBackground : Color.sunText.opacity(past ? 0.35 : 0.7))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? Color.sunAccent : Color.sunSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(today && !selected ? Color.sunAccent.opacity(0.5) : .clear, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .id(index)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(Color.sunSurface.opacity(0.5))
            .onChange(of: plans.count) { _, _ in
                guard let index = selectedDayIndex else { return }
                proxy.scrollTo(index, anchor: .center)
            }
        }
    }

    // MARK: - Sections

    private func dayHeader(_ day: TripDayPlanner.DayPlan) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(longDate(day.dateString))
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(Color.sunAccent)
            Text([
                "Day \(day.dayNumber) of \(day.totalDays)",
                day.legCity.isEmpty ? nil : day.legCity,
            ].compactMap { $0 }.joined(separator: " - "))
                .font(.system(.caption, design: .serif))
                .foregroundStyle(Color.sunSecondary)
        }
    }

    /// The next thing with a real clock time still ahead of us. Only shown on
    /// today, and only when an exact time exists - a rough "afternoon" is not
    /// precise enough to promise something is next.
    private func upNext(in day: TripDayPlanner.DayPlan) -> TripDayPlanner.PlannedItem? {
        let now = Calendar.current.component(.hour, from: Date()) * 60
            + Calendar.current.component(.minute, from: Date())
        return day.timeline.first { !isHiddenVisited($0.item) && $0.time.exact && $0.time.sortKey >= now }
    }

    private func upNextCard(_ planned: TripDayPlanner.PlannedItem) -> some View {
        Button { select(planned.item) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Up next")
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.sunAccent)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let label = planned.time.label {
                        Text(label)
                            .font(.system(size: 16, weight: .bold, design: .serif))
                            .foregroundStyle(Color.sunText)
                            .monospacedDigit()
                    }
                    Text(planned.item.name)
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .foregroundStyle(Color.sunText)
                        .multilineTextAlignment(.leading)
                }
                if let line = locationLine(planned.item) {
                    Text(line)
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(Color.sunSecondary)
                }
                directionsButton(planned.item)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.sunAccent.opacity(0.12))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.sunAccent.opacity(0.3), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func needsBookingCard(_ pending: [TripItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Still needs booking")
                .font(.system(size: 10, weight: .semibold, design: .serif))
                .textCase(.uppercase)
                .foregroundStyle(Color(hex: "#F97316"))
            ForEach(pending) { item in
                Button { select(item) } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Text("-").foregroundStyle(Color.sunSecondary)
                        Text(item.name)
                            .font(.system(.subheadline, design: .serif))
                            .foregroundStyle(Color.sunText)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(hex: "#F97316").opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "#F97316").opacity(0.3), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var isPastDay: Bool { (day?.dateString ?? "") < tripToday }

    private func sleepingCard(_ hotel: TripItem) -> some View {
        Button { select(hotel) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(isPastDay ? "Stayed here" : "Sleeping tonight")
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .textCase(.uppercase)
                    .foregroundStyle(Color(hex: "#3B82F6"))
                Text(hotel.name)
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(Color.sunText)
                    .multilineTextAlignment(.leading)
                if !hotel.address.isEmpty {
                    Text(hotel.address)
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(Color.sunSecondary)
                        .multilineTextAlignment(.leading)
                }
                if let line = hotel.confirmationLine {
                    Text(line)
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(Color(hex: "#34C759"))
                        .monospacedDigit()
                }
                directionsButton(hotel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(hex: "#3B82F6").opacity(0.10))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "#3B82F6").opacity(0.3), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(isPastDay ? 0.5 : 1)
        }
        .buttonStyle(.plain)
    }

    private struct DayRow: Identifiable {
        let planned: TripDayPlanner.PlannedItem
        /// False where the row above already carries the same time word.
        let writesTime: Bool
        /// Under the time word of the first of several assigned places that share it.
        let note: String?
        var id: String { planned.id }
    }

    /// The day as the Travel widget lists it: one list in time order, a time word
    /// written once for the assigned places that share it.
    private func dayRows(_ day: TripDayPlanner.DayPlan) -> [DayRow] {
        let stops = TravelWidgetSync.widgetOrder(day.scheduled).filter { matches($0.item) }
        func slot(_ planned: TripDayPlanner.PlannedItem) -> String? {
            planned.item.status == .confirmed ? nil : (planned.time.label ?? "").lowercased()
        }
        return stops.indices.map { index in
            let planned = stops[index]
            guard let key = slot(planned) else { return DayRow(planned: planned, writesTime: true, note: nil) }
            let follows = index > 0 && slot(stops[index - 1]) == key
            let leads = !follows && index + 1 < stops.count && slot(stops[index + 1]) == key
            return DayRow(planned: planned, writesTime: !follows, note: leads ? "possibilities" : nil)
        }
    }

    @ViewBuilder
    private func dayList(_ day: TripDayPlanner.DayPlan) -> some View {
        let rows = dayRows(day)
        let showsTime = rows.contains { $0.planned.time.label != nil }
        let dayDone = day.dateString < tripToday

        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                legend.padding(.bottom, 4)
                ForEach(rows) { row in
                    let settled = row.planned.item.status == .confirmed
                    if settled {
                        itemRow(row.planned, showsTime: showsTime, dayDone: dayDone)
                    } else {
                        movable(row.planned.item, day: day) {
                            itemRow(row.planned, showsTime: showsTime, dayDone: false, writesTime: row.writesTime, timeNote: row.note)
                        }
                    }
                }
            }
        }
    }

    /// The level names, each written the way its rows are drawn.
    private var legend: some View {
        HStack(spacing: 14) {
            ForEach([TripList.reserved, .confirmed, .assigned], id: \.self) { list in
                HStack(spacing: 5) {
                    Circle().fill(list.color).frame(width: 7, height: 7)
                    Text(list.rawValue)
                        .font(.system(size: 10, weight: list == .reserved ? .bold : .regular, design: .serif))
                        .textCase(.uppercase)
                        .kerning(0.9)
                        .foregroundStyle(Color.sunText.opacity(list == .assigned ? 0.6 : 1))
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityHidden(true)
    }

    /// Shortlisted (no day, kept for the whole trip), after the day's list.
    @ViewBuilder
    private func shortlistedSection(_ day: TripDayPlanner.DayPlan) -> some View {
        let walks = walkTimes(day)
        let others = day.options.filter(matches).sorted { a, b in
            switch (walks[a.id], walks[b.id]) {
            case let (x?, y?): return x.meters != y.meters ? x.meters < y.meters : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil):
                if a.hasCoordinates != b.hasCoordinates { return a.hasCoordinates }
                return false
            }
        }
        let measured = !walks.isEmpty

        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                listHeading(.shortlisted)
                ForEach(others) { item in
                    movable(item, day: day) {
                        itemRow(
                            TripDayPlanner.PlannedItem(item: item, time: TripTime.empty),
                            showsTime: false,
                            dayDone: false,
                            extra: walks[item.id].map { "about \($0.minutes) min walk from \($0.from)" }
                                ?? (measured && !item.hasCoordinates ? "no pin" : nil)
                        )
                    }
                }
            }
        }
    }

    private func listHeading(_ list: TripList) -> some View {
        Text(list.rawValue)
            .font(.system(size: 10, weight: .semibold, design: .serif))
            .textCase(.uppercase)
            .foregroundStyle(list.color)
            .padding(.bottom, 2)
    }

    /// Elisa, 2026-12-27, "Build all five", row 3. Each switch says its state in a
    /// tick and in words for VoiceOver, never by colour alone.
    /// True when anything differs from the default view.
    private var filtersChanged: Bool {
        // Show shortlisted has its own button, so it does not count as a filter.
        shownLists.subtracting([.shortlisted]) != Self.defaultLists || !activeTypes.isEmpty || !activeLegs.isEmpty
            || (!showsVisited && anyVisited)
    }

    private var filterButton: some View {
        HStack(spacing: 12) {
            if showFilters && filtersChanged {
                Button("Reset") {
                    shownLists = Self.defaultLists
                    activeTypes.removeAll()
                    activeLegs.removeAll()
                    showsVisited = true
                    mapSelectedID = nil
                }
                .font(.system(size: 12, design: .serif))
                .foregroundStyle(Color.sunSecondary)
            }
            Button {
                showFilters.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: filtersChanged ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 13, weight: .semibold))
                    Text(showFilters ? "Done" : (filtersChanged ? "Filter on" : "Filter"))
                        .font(.system(size: 12, weight: .medium, design: .serif))
                }
                .foregroundStyle(Color.sunAccent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showFilters ? "Hide filters" : (filtersChanged ? "Filters, some on" : "Filters"))
        }
    }

    /// Elisa, 2026-12-27: "this is still too much. it should only be toggleable by check boxes if i
    /// try to filter. uotherwise it should default to showing all except shortlisted. there could be
    /// a button that says show shortlisted". Plain check boxes, no coloured chips.
    private func checkbox(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15))
                    .foregroundStyle(on ? Color.sunAccent : Color.sunSecondary)
                Text(label)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(on ? Color.sunText : Color.sunSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "on" : "off")
    }

    private static let checkboxColumns = [GridItem(.adaptive(minimum: 104), spacing: 8, alignment: .leading)]

    private func checkboxGroup<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .serif))
                .textCase(.uppercase)
                .foregroundStyle(Color.sunSecondary.opacity(0.8))
            LazyVGrid(columns: Self.checkboxColumns, alignment: .leading, spacing: 8) { content() }
        }
    }

    private var listSwitches: some View {
        checkboxGroup("Show") {
            ForEach(TripList.allCases, id: \.self) { list in
                let on = shownLists.contains(list)
                checkbox(list.rawValue, on: on) {
                    if on { shownLists.remove(list) } else { shownLists.insert(list) }
                    mapSelectedID = nil
                }
            }
            if anyVisited {
                checkbox("Visited", on: showsVisited) {
                    showsVisited.toggle()
                    mapSelectedID = nil
                }
            }
        }
    }

    /// Outside the filter: the one switch she reaches for, in words.
    private var shortlistedButton: some View {
        let on = shownLists.contains(.shortlisted)
        return Button {
            if on { shownLists.remove(.shortlisted) } else { shownLists.insert(.shortlisted) }
            mapSelectedID = nil
        } label: {
            Text(on ? "Hide shortlisted" : "Show shortlisted")
                .font(.system(size: 12, weight: .medium, design: .serif))
                .foregroundStyle(Color.sunAccent)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Walk from the reserved stops (row 4)

    private struct Walk {
        let meters: Double
        let from: String
        var minutes: Int { max(1, Int((meters / Self.metersPerMinute).rounded(.up))) }
        /// 4.8 km/h. Same rule as the travel map; see the twin table in CLAUDE.md.
        static let metersPerMinute = 80.0
    }

    /// Elisa, 2026-12-27, "Build all five", row 4: on a picked day, shortlisted
    /// places nearest first from that day's Reserved stops. Straight line from
    /// pins, so it is an estimate, never a routed time. With no Reserved stop on
    /// the map that day, measured from that night's hotel.
    private func walkTimes(_ day: TripDayPlanner.DayPlan) -> [String: Walk] {
        // A place she will be standing at: a train or flight pin sits at its station, not on the day.
        let places: Set<TripItem.ItemType> = [.restaurant, .activity, .other]
        let stops = day.scheduled.map(\.item).filter { $0.status == .confirmed && $0.hasCoordinates && places.contains($0.type ?? .other) }
        let anchors = stops.isEmpty ? [day.hotel].compactMap { $0 }.filter(\.hasCoordinates) : stops
        guard !anchors.isEmpty else { return [:] }
        var result: [String: Walk] = [:]
        for item in day.options {
            guard let lat = item.latitude, let lon = item.longitude else { continue }
            let here = CLLocation(latitude: lat, longitude: lon)
            let nearest = anchors.map { anchor in
                (anchor, here.distance(from: CLLocation(latitude: anchor.latitude ?? 0, longitude: anchor.longitude ?? 0)))
            }.min { $0.1 < $1.1 }
            if let nearest { result[item.id] = Walk(meters: nearest.1, from: nearest.0.name) }
        }
        return result
    }

    // MARK: - One tap between Shortlisted and Assigned (row 5)

    @ViewBuilder
    private func movable<Row: View>(_ item: TripItem, day: TripDayPlanner.DayPlan, @ViewBuilder row: () -> Row) -> some View {
        HStack(alignment: .center, spacing: 2) {
            row()
            if TravelService.canMove(item) {
                let toAssigned = item.list == .shortlisted
                Button { move(item, toAssigned ? .toAssigned(day: day.dateString) : .toShortlisted) } label: {
                    VStack(spacing: 1) {
                        if movingID == item.id {
                            ProgressView().tint(Color.sunAccent).frame(height: 18)
                        } else {
                            Image(systemName: toAssigned ? "arrow.up" : "arrow.down")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(height: 18)
                        }
                        Text(toAssigned ? "Assign" : "Shortlist")
                            .font(.system(size: 9, weight: .medium, design: .serif))
                    }
                    .foregroundStyle(toAssigned ? TripList.assigned.color : TripList.shortlisted.color)
                    .frame(width: 48, height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(movingID != nil)
                .accessibilityLabel("\(toAssigned ? "Assign" : "Shortlist"), \(item.name)")
            }
        }
    }

    private func move(_ item: TripItem, _ move: TravelService.Move) {
        movingID = item.id
        moveError = nil
        Task {
            do {
                _ = try await TravelService.shared.move(item, tripId: trip.id, move)
                await load(force: true)
            } catch {
                if case TravelService.TripItemWriteError.offline = error {
                    moveError = "Not saved, no connection: \(item.name)"
                } else {
                    moveError = "\(item.name): \(error.localizedDescription)"
                }
            }
            movingID = nil
        }
    }

    private func itemRow(
        _ planned: TripDayPlanner.PlannedItem,
        showsTime: Bool,
        dayDone: Bool,
        extra: String? = nil,
        writesTime: Bool = true,
        timeNote: String? = nil
    ) -> some View {
        let item = planned.item
        let settled = item.status == .confirmed
        let done = dayDone && settled
        let visited = item.isVisited
        return HStack(alignment: .center, spacing: 4) {
          Button { select(item) } label: {
            HStack(alignment: .top, spacing: 8) {
                if showsTime {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(writesTime ? planned.time.label ?? (settled ? "" : "Any time") : "")
                            .font(.system(size: settled ? 13 : 11, weight: .regular, design: .serif))
                            .foregroundStyle(settled ? Color.sunText.opacity(0.85) : Color.sunSecondary)
                            .monospacedDigit()
                        if let timeNote {
                            Text(timeNote)
                                .font(.system(size: 9, design: .serif))
                                .foregroundStyle(Color.sunSecondary.opacity(0.8))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .frame(width: 62, alignment: .leading)
                }

                Circle()
                    .fill(item.status == nil || visited ? Color.sunSecondary : item.listColor)
                    .frame(width: 8, height: 8)
                    .padding(.top, settled ? 7 : 5)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.system(size: settled ? 17 : 14, weight: item.list == .reserved ? .bold : .regular, design: .serif))
                        .foregroundStyle(Color.sunText.opacity(settled ? 1 : 0.75))
                        .strikethrough(done, color: Color.sunSecondary)
                        .multilineTextAlignment(.leading)
                    if let visitedOn = item.visitedOn {
                        Text("visited \(shortDate(visitedOn))")
                            .font(.system(size: 11, weight: .semibold, design: .serif))
                            .foregroundStyle(Color.sunSecondary)
                    }
                    if item.status == .reservationPending {
                        Text("requested")
                            .font(.system(size: 11, weight: .semibold, design: .serif))
                            .foregroundStyle(item.status?.color ?? Color.sunSecondary)
                    }
                    // One short fragment, never the whole note. Elisa,
                    // 2026-09-06: "try to keep each item description to 1 short
                    // sentence fragment or less." The full note is one tap away
                    // in the detail sheet, so nothing is lost, it is just not
                    // in the way when she is scanning the day.
                    if let fragment = item.terseNote {
                        Text(fragment)
                            .font(.system(size: 12, design: .serif))
                            .foregroundStyle(Color.sunText.opacity(0.6))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    if let line = item.confirmationLine {
                        Text(line)
                            .font(.system(size: 12, weight: .semibold, design: .serif))
                            .foregroundStyle(Color(hex: "#34C759"))
                            .monospacedDigit()
                    }
                    if let extra {
                        Text(extra)
                            .font(.system(size: 11, design: .serif))
                            .foregroundStyle(Color.sunSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, settled ? 8 : 4)
            .contentShape(Rectangle())
            .opacity(done || visited ? 0.4 : 1)
          }
          .buttonStyle(.plain)

          visitedBox(item)
        }
    }

    @ViewBuilder
    private func visitedBox(_ item: TripItem) -> some View {
        if item.canBeVisited {
            Button { toggleVisited(item) } label: {
                VStack(spacing: 1) {
                    if visitingID == item.id {
                        ProgressView().tint(Color.sunAccent).frame(height: 18)
                    } else {
                        Image(systemName: item.isVisited ? "checkmark.square.fill" : "square")
                            .font(.system(size: 17))
                            .frame(height: 18)
                    }
                    Text("Visited")
                        .font(.system(size: 9, weight: .medium, design: .serif))
                }
                .foregroundStyle(item.isVisited ? Color.sunSecondary : Color.sunAccent)
                .frame(width: 46, height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(visitingID != nil)
            .accessibilityLabel("Visited, \(item.name)")
            .accessibilityValue(item.isVisited ? "on" : "off")
        }
    }

    // MARK: - Visited

    /// The day a tick is recorded against: the open day if it has already
    /// come, otherwise today. Both in the trip's time zone.
    private var visitDay: String {
        if let day, day.dateString <= tripToday { return day.dateString }
        return tripToday
    }

    /// Shown at once, then written to Notion. A write that does not land is
    /// taken back and named, so the recap never misses a tick she believes in.
    private func toggleVisited(_ item: TripItem) {
        let id = TripItem.placeID(of: item.id)
        guard visitingID == nil, let current = items.first(where: { $0.id == id }) else { return }
        let before = current.visitedOn
        let after: String? = before == nil ? visitDay : nil
        visitingID = id
        visitError = nil
        visitedEdits[id] = .some(after)
        apply(items, offline: isOffline)
        Task {
            do {
                _ = try await TravelService.shared.setVisited(current, tripId: trip.id, on: after)
                visitingID = nil
                await load(force: true)
                if visitedEdits[id] == .some(after) { visitedEdits[id] = nil }
            } catch {
                visitedEdits[id] = .some(before)
                apply(items, offline: isOffline)
                visitedEdits[id] = nil
                visitingID = nil
                if case TravelService.TripItemWriteError.offline = error {
                    visitError = "Not saved, no connection: Visited on \(current.name)"
                } else {
                    visitError = "\(current.name): \(error.localizedDescription)"
                }
            }
        }
    }


    /// The trip on a map, filterable by type, leg, status, search and Near me.
    ///
    /// This is the screen, not a section of the day. It renders on All, on a
    /// day, and on a day with nothing on it. Elisa, 2026-09-08: "the whole map
    /// should be visible no matter if things are or not assigned."
    ///
    /// Undated candidates already fan out across every day of their leg in
    /// TripDayPlanner, so a day's pins are effectively the leg's pins - which
    /// is what "around the areas where I'll be going" means.
    @ViewBuilder
    private func mapSection(pool: [TripItem], scopeKey: String, title: String, countsUnmapped: Bool = true, height: CGFloat = 260) -> some View {
        let shown = pool.filter(matches)
        // A pin keeps the item it was made with, so the tick is looked up live.
        let visitedIDs = Set(items.filter(\.isVisited).map(\.id))
        // One pin per item, plus one per chain branch (the server decides both).
        let saved = shown.flatMap(\.mapAnnotations)
        let previewed = preview.map(previewPin)
        let annotations = saved + [previewed].compactMap { $0 }
        // The map frames Reserved, Confirmed and Assigned. Shortlisted pins are drawn on
        // that view and never move it, unless they are the only pins. A flight's pin
        // sits an ocean away, so it is left out of the frame when anything else is on it.
        let settledPins = saved.filter { $0.item.list != .shortlisted }
        let groundPins = settledPins.filter { $0.item.type != .flight }
        let settledIDs = Set((groundPins.isEmpty ? settledPins : groundPins).map(\.item.id))
        let framedLists = settledIDs.isEmpty ? shownLists : shownLists.subtracting([.shortlisted])
        let fitIDs = settledIDs.isEmpty ? settledIDs : settledIDs.union([previewed?.item.id].compactMap { $0 })
        let unmapped = shown.filter { !$0.hasCoordinates }.count

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.sunSecondary)
                Spacer()
                if assistantResponse != nil {
                    Button("Clear ask") { assistantResponse = nil }
                        .font(.system(size: 11, design: .serif))
                        .foregroundStyle(Color.sunAccent)
                }
                if !showFilters { shortlistedButton }
                filterButton
            }

            if showFilters {
                VStack(alignment: .leading, spacing: 12) {
                    listSwitches
                    typeToggles(in: pool)
                }
                .padding(12)
                .background(Color.sunSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            ZStack(alignment: .topTrailing) {
                TripMKMap(
                    annotations: annotations,
                    filterKey: "\(scopeKey)|\(activeTypes.map(\.rawValue).sorted().joined(separator: ","))|\(activeLegs.sorted().joined(separator: ","))|\(framedLists.map(\.rawValue).sorted().joined(separator: ","))|\(showsVisited)|\(previewed?.item.id ?? "")|\(nearMe)|\(searchQuery)|\((assistantResponse?.matchedItemIds ?? []).joined(separator: ","))",
                    selectedID: $mapSelectedID,
                    bridge: mapBridge,
                    // A branch pin opens its own item, not a copy of it.
                    onOpenDetail: { tapped in
                        detailItem = items.first { $0.id == TripItem.placeID(of: tapped.id) } ?? tapped
                    },
                    onOpenCluster: { tapped in
                        var seen = Set<String>()
                        let members = tapped
                            .map { t in items.first { $0.id == TripItem.placeID(of: t.id) } ?? t }
                            .filter { seen.insert($0.id).inserted }
                        clusterItems = ClusterSelection(items: members)
                    },
                    // The assistant's matches used to light up on the trip
                    // map. That map is gone; the capability lives in
                    // TripMKMap and just needed wiring here.
                    highlightedItemIds: Set(assistantResponse?.matchedItemIds ?? []),
                    styleFor: { pin in
                        if pin.id.hasPrefix(Self.previewIDPrefix) {
                            return MapPinStyle(color: .white, glyph: "questionmark", outline: Color(hex: "#F59E0B"))
                        }
                        let settled = pin.list != .shortlisted
                        if visitedIDs.contains(TripItem.placeID(of: pin.id)) {
                            return MapPinStyle(color: Color(uiColor: .systemGray), glyph: "checkmark", alpha: 0.6, raised: settled)
                        }
                        return MapPinStyle(
                            color: pin.status == nil ? Color(hex: TripItem.ItemStatus.researching.colorHex) : pin.listColor,
                            glyph: (pin.type ?? .other).sfSymbol,
                            raised: settled
                        )
                    },
                    fitScopeIDs: fitIDs.isEmpty ? nil : fitIDs,
                    bottomCover: 20,
                    sideInset: 16
                )
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                Button { mapBridge.fitToIDs(fitIDs, in: annotations.map(\.item)) } label: {
                    Image(systemName: "scope")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.sunAccent)
                        .frame(width: 32, height: 32)
                        .background(Color.sunSurface.opacity(0.9))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
            }

            // Never silently drop pins. An item with no coordinate is not on
            // the map, and she should know how many rather than wonder.
            if unmapped > 0, countsUnmapped {
                Text("\(unmapped) not on the map yet (no location found)")
                    .font(.system(size: 11, design: .serif))
                    .foregroundStyle(Color.sunSecondary)
            }
        }
    }

    /// On All, the items the map cannot place. Without this a place with no
    /// geocode is counted and then unreachable.
    @ViewBuilder
    private var unmappedSection: some View {
        let missing = liveItems.filter(matches).filter { $0.latitude == nil || $0.longitude == nil }
        if !missing.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Not on the map")
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.sunSecondary)
                    .padding(.bottom, 2)
                ForEach(missing) { item in
                    itemRow(
                        TripDayPlanner.PlannedItem(item: item, time: TripTime.empty),
                        showsTime: false,
                        dayDone: false
                    )
                }
            }
        }
    }

    /// Only the types actually present on this day get a chip - a Ferry toggle
    /// on a Utah ski weekend is noise.
    /// A tick per choice; an empty set means every choice is on. Unticking the first one turns
    /// the rest on explicitly; ticking the last one back returns to "all".
    static func toggled<T: Hashable>(_ value: T, in active: Set<T>, of all: Set<T>) -> Set<T> {
        var next = active.isEmpty ? all : active
        if next.contains(value) { next.remove(value) } else { next.insert(value) }
        return next == all ? [] : next
    }

    private func typeToggles(in pool: [TripItem]) -> some View {
        let present = TripItem.ItemType.allCases.filter { type in
            pool.contains { $0.type == type }
        }
        return VStack(alignment: .leading, spacing: 12) {
            checkboxGroup("Type") {
                ForEach(present, id: \.self) { type in
                    checkbox(type.rawValue, on: activeTypes.isEmpty || activeTypes.contains(type)) {
                        activeTypes = Self.toggled(type, in: activeTypes, of: Set(present))
                        mapSelectedID = nil
                    }
                }
            }
            if legs.count > 1 {
                checkboxGroup("City") {
                    ForEach(legs, id: \.self) { leg in
                        checkbox(leg, on: activeLegs.isEmpty || activeLegs.contains(leg)) {
                            activeLegs = Self.toggled(leg, in: activeLegs, of: Set(legs))
                            mapSelectedID = nil
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tomorrowSection() -> some View {
        if let index = selectedDayIndex, index + 1 < plans.count {
            let next = plans[index + 1]
            let names = next.scheduled.filter { !isHiddenVisited($0.item) }.prefix(3).map(\.item.name).joined(separator: ", ")
            Button { withAnimation(.easeOut(duration: 0.15)) { selection = .day(index + 1) } } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Next day")
                        .font(.system(size: 10, weight: .semibold, design: .serif))
                        .textCase(.uppercase)
                        .foregroundStyle(Color.sunSecondary.opacity(0.7))
                    if !names.isEmpty || next.scheduled.isEmpty {
                        Text(names.isEmpty ? "Nothing scheduled yet" : names)
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(Color.sunSecondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
            }
            .buttonStyle(.plain)
            .overlay(Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1), alignment: .top)
        }
    }


    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
            Text("Offline - showing the last synced plan. Maps and directions still open.")
                .multilineTextAlignment(.leading)
        }
        .font(.system(.caption, design: .serif))
        .foregroundStyle(Color.sunBackground)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.sunAccent)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.title)
                .foregroundStyle(Color.sunSecondary)
            Text(loadErrorMessage ?? "Nothing on this trip yet")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(Color.sunText)
            Text("Add a hotel, restaurant or activity in Notion and it shows up here, with or without a date.")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(Color.sunSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    // MARK: - Shared bits

    private func locationLine(_ item: TripItem) -> String? {
        if !item.address.isEmpty { return item.address }
        let parts = [item.type?.rawValue, item.venue.isEmpty || item.venue == item.name ? nil : item.venue]
        let line = parts.compactMap { $0 }.joined(separator: " - ")
        return line.isEmpty ? nil : line
    }

    /// Directions work offline: Apple Maps takes the handoff and the address or
    /// coordinate is already on the device.
    private func directionsButton(_ item: TripItem) -> some View {
        Button {
            openDirections(item)
        } label: {
            Label("Directions", systemImage: "arrow.triangle.turn.up.right.circle.fill")
                .font(.system(.caption, design: .serif, weight: .semibold))
                .foregroundStyle(Color.sunAccent)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func openDirections(_ item: TripItem) {
        if let lat = item.latitude, let lon = item.longitude {
            let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)))
            mapItem.name = item.name
            mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
            return
        }
        // No coordinate: hand Apple Maps the best text we have rather than
        // silently doing nothing.
        let query = [item.address.isEmpty ? item.venue.isEmpty ? item.name : item.venue : item.address, item.legCity]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "http://maps.apple.com/?q=\(encoded)") else { return }
        UIApplication.shared.open(url)
    }

    private func weekday(_ dateString: String) -> String { formatted(dateString, "EEE") }
    private func shortDate(_ dateString: String) -> String { formatted(dateString, "MMM d") }
    private func longDate(_ dateString: String) -> String { formatted(dateString, "EEEE, MMMM d") }

    private func formatted(_ dateString: String, _ pattern: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM-dd"
        parser.timeZone = TimeZone(identifier: "UTC")
        guard let date = parser.date(from: dateString) else { return dateString }
        let out = DateFormatter()
        out.dateFormat = pattern
        out.timeZone = TimeZone(identifier: "UTC")
        return out.string(from: date)
    }

    // MARK: - Load

    private func load(force: Bool = false) async {
        loadSeq += 1
        let seq = loadSeq
        do {
            let result = try await TravelService.shared.fetchTripItems(tripId: trip.id, force: force)
            // A newer load owns the screen; this one's answer is older.
            guard seq == loadSeq else { return }
            let withCoords = TravelService.shared.applyCachedCoordinates(result.items, tripId: trip.id)
            apply(withCoords, offline: result.isOffline)
            isLoading = false
            if !didFirstLoad {
                didFirstLoad = true
                openTodayMap()
                restoreWidgetDay()
                TravelResume.remember(day: day?.dateString, tripID: trip.id)
            }

            // Fresh pins need the network, so they come after the day is already
            // on screen. Without them the day still renders from the last answer.
            let geocoded = await TravelService.shared.geocodeItems(withCoords, tripId: trip.id)
            guard seq == loadSeq else { return }
            apply(geocoded, offline: result.isOffline)
        } catch {
            isLoading = false
            if items.isEmpty { loadErrorMessage = "Could not load this trip: \(error.localizedDescription)" }
        }
    }

    private func openTodayMap() {
        // Only the copy in front may take the jump; a copy under another tab would swallow it.
        guard didFirstLoad, TravelResume.isVisible(screenToken), TravelResume.takeToday(tripID: trip.id) else { return }
        if let index = plans.firstIndex(where: { $0.dateString == tripToday }) { selection = .day(index) }
        // The widget's "N shortlisted in <city>" line opens the map with Shortlisted switched on.
        shownLists = TravelResume.takeShortlisted() ? Self.defaultLists.union([.shortlisted]) : Self.defaultLists
        showFilters = false
        mapSelectedID = nil
    }

    private func restoreWidgetDay() {
        guard didFirstLoad, TravelResume.isVisible(screenToken), let saved = TravelResume.dayToRestore(tripID: trip.id),
              let index = plans.firstIndex(where: { $0.dateString == saved }) else { return }
        selection = .day(index)
    }

    private func apply(_ loaded: [TripItem], offline: Bool) {
        let previousDate = day?.dateString
        var newItems = loaded
        for (id, day) in visitedEdits {
            if let index = newItems.firstIndex(where: { $0.id == id }) { newItems[index].visitedOn = day }
        }
        for index in newItems.indices where !newItems[index].hasCoordinates {
            guard let pin = savedPins[newItems[index].id] else { continue }
            newItems[index].latitude = pin.latitude
            newItems[index].longitude = pin.longitude
        }
        items = newItems
        plans = TripDayPlanner.plans(for: newItems)
        isOffline = offline
        // Keep whatever she was looking at across a refresh. All stays All: it
        // is the default and nothing here may quietly move her off it. A day
        // that no longer exists falls back to All, never to a day she did not
        // pick.
        if let previousDate {
            selection = plans.firstIndex(where: { $0.dateString == previousDate }).map { .day($0) } ?? .all
        }
    }
}

/// Wrapper so a plain array can drive `.sheet(item:)`.
struct ClusterSelection: Identifiable {
    let id = UUID()
    let items: [TripItem]
}

/// Shown when several pins sit on the same coordinate and zooming can never
/// separate them. Six Park City items share the "Montage Deer Valley" geocode,
/// so without this those items are simply unreachable on the map.
struct ClusterPickerSheet: View {
    let items: [TripItem]
    let onSelect: (TripItem) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(items) { item in
                Button { onSelect(item) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.type?.sfSymbol ?? "mappin")
                            .font(.system(size: 13))
                            .foregroundStyle(item.type?.color ?? Color.sunSecondary)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(.subheadline, design: .serif))
                                .foregroundStyle(Color.sunText)
                                .multilineTextAlignment(.leading)
                            if let label = item.listLabel {
                                Text(label)
                                    .font(.system(.caption2, design: .serif))
                                    .foregroundStyle(item.listColor)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.sunSecondary)
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.sunSurface)
            }
            .scrollContentBackground(.hidden)
            .background(Color.sunBackground)
            .navigationTitle("\(items.count) in the same spot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color.sunSurface, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.foregroundStyle(Color.sunAccent)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
