import SwiftUI
import UIKit

// 6 one-tap boops elevated from BoopView presets (user-selected 2026-04-19)
private let homeBoops: [String] = [
    "HUMMINGBIRD NEEDS A BRANCH 🌿",
    "Coming to rub your butt 🍑",
    "poop 💩",
    "🤘",
    "Miss you! 🦕",
    "Come cuddle me 🫶",
]

struct TodayView: View {
    // Memory = strict date-match (month/day hits); Nudge = strict Tier-3 year-only pick
    @State private var memoryEntries: [BestOfEntry] = []
    @State private var nudgeEntry: BestOfEntry? = nil
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isNewYearsDay = false
    /// The trip she is on right now, by date. Surfaced at the top of Home so
    /// today's plan is zero taps away while travelling.
    @State private var liveTrip: Trip?

    // Boop tile state
    @State private var sendingBoop: String? = nil
    @State private var toastMessage: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil
    @State private var showCustomBoop = false

    // Home checklists (restaurants / activities / movies / shows) + period summary
    @StateObject private var lists = HomeListsModel()
    @State private var addTarget: HomeList? = nil
    @State private var browseTarget: HomeList? = nil
    @State private var showBookmarksConnect = false
    @State private var showCycle = false

    @State private var selectedEntry: BestOfEntry? = nil
    @State private var entryToEdit: BestOfEntry? = nil
    @Namespace private var cardNamespace

    private var hasMemory: Bool { !memoryEntries.isEmpty }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                Color.sunBackground.ignoresSafeArea()

                VStack(spacing: 0) {
                    PageHeader(headerDateString) {
                        HStack(spacing: 8) {
                            StoryHeaderButton()
                            InboxBellButton()

                            Button {
                                showCustomBoop = true
                            } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.system(size: 16, weight: .semibold, design: .serif))
                                    .foregroundStyle(Color.sunAccent)
                                    .padding(8)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(Circle())
                            }
                        }
                    }

                    if isLoading {
                        skeletonView
                    } else {
                        List {
                            // ON A TRIP - pinned above everything. During a trip
                            // this is the only thing she is opening the app for.
                            if let trip = liveTrip {
                                Section {
                                    NavigationLink { TripTodayView(trip: trip) } label: {
                                        tripBanner(trip)
                                    }
                                    .listRowBackground(Color.sunBackground)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                                }
                            }

                            // NEW YEAR'S DAY banner (kept above boops so priority-1 Boop
                            // still works on Jan 1 — regression from Session 46 first pass)
                            if isNewYearsDay {
                                Section {
                                    newYearView
                                }
                            }

                            // AROUND TOWN - moved here from the Hub. Elisa,
                            // 2026-10-11: "move the around town to the home
                            // page. above the boops."
                            Section {
                                NavigationLink { AroundTownView() } label: {
                                    homeBanner(
                                        icon: "mappin.and.ellipse", eyebrow: "OUR PLACES",
                                        title: "Elisa's Map", detail: "Opens on the city you're in"
                                    )
                                }
                                .listRowBackground(Color.sunBackground)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                            }

                            // BOOPS (one-tap) — always rendered, including NYD
                            Section {
                                boopGrid
                                    .listRowBackground(Color.sunBackground)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                            } header: {
                                sectionHeader("BOOPS", accent: true)
                            }

                            // MEMORY (date-matched only)
                            if hasMemory {
                                Section {
                                    ForEach(memoryEntries) { entry in entryRow(entry) }
                                } header: {
                                    sectionHeader("ON THIS DAY · \(memoryEntries.count)", accent: false)
                                }
                            }

                            // NUDGE (Tier-3 year-only only)
                            if let entry = nudgeEntry {
                                Section {
                                    nudgeCard(entry)
                                        .matchedGeometryEffect(id: entry.id, in: cardNamespace)
                                        .opacity(selectedEntry?.id == entry.id ? 0 : 1)
                                        .onTapGesture {
                                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                                selectedEntry = entry
                                            }
                                        }
                                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                            Button {
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                entryToEdit = entry
                                            } label: {
                                                Label("Edit", systemImage: "pencil")
                                            }
                                            .tint(.orange)
                                        }
                                        .listRowBackground(Color.sunBackground)
                                        .listRowSeparator(.hidden)
                                        .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                                } header: {
                                    sectionHeader("MEMORIES", accent: true)
                                }
                            }

                            // NEXT PERIOD (read-only summary; logging stays on Cycle)
                            Section {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showCycle = true
                                } label: {
                                    HomeNextPeriodRow(entries: lists.cycleEntries)
                                }
                                .buttonStyle(.plain)
                                    .listRowBackground(Color.sunBackground)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                            } header: {
                                sectionHeader("NEXT PERIOD", accent: false)
                            }

                            // THE FOUR CHECKLISTS — 2 per row so the page stays short
                            Section {
                                VStack(spacing: 10) {
                                    // Restaurants gets the full width — it is the
                                    // list Elisa wants to see the most of.
                                    checklistCard(.restaurants)
                                        .fixedSize(horizontal: false, vertical: true)

                                    // Two independent columns, not a grid. A grid
                                    // row is as tall as its taller card, which left
                                    // black gaps under the short ones. Elisa,
                                    // 2026-10-26: "i dont like how there is weird
                                    // black space".
                                    // Both columns end level: the HStack takes the
                                    // taller column's height and each column's last
                                    // card stretches to it; the others keep their own.
                                    HStack(alignment: .top, spacing: 10) {
                                        VStack(spacing: 10) {
                                            checklistCard(.activities).fixedSize(horizontal: false, vertical: true)
                                            checklistCard(.recipes)
                                        }
                                        VStack(spacing: 10) {
                                            checklistCard(.movies).fixedSize(horizontal: false, vertical: true)
                                            checklistCard(.shows).fixedSize(horizontal: false, vertical: true)
                                            // Read-only feed from the recipe app,
                                            // so not a HomeList.
                                            HomeRecipeBookmarksCard(
                                                bookmarks: lists.recipeBookmarks,
                                                state: lists.bookmarksState,
                                                onConnect: { showBookmarksConnect = true },
                                                onDisconnect: { lists.disconnectBookmarks() }
                                            )
                                        }
                                    }
                                    .fixedSize(horizontal: false, vertical: true)

                                    // Last, full width. Elisa, 2026-10-26: "travel
                                    // wishlist should be at the bottom".
                                    HomeTravelCard(
                                        onAdd:    { addTarget = .travel },
                                        onBrowse: { browseTarget = .travel }
                                    )
                                }
                                .listRowBackground(Color.sunBackground)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                            } header: {
                                sectionHeader("THINGS WE'VE BEEN TALKING ABOUT", accent: false)
                            }


                        }
                        .listStyle(.plain)
                        .listSectionSpacing(4)
                        .scrollContentBackground(.hidden)
                        .refreshable {
                            async let a: Void = load(force: true)
                            async let b: Void = lists.load(force: true)
                            _ = await (a, b)
                        }
                    }
                }

                // Transient toast
                if let msg = toastMessage {
                    Text(msg)
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(Color.sunBackground)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.sunAccent)
                        .clipShape(Capsule())
                        .shadow(color: Color.sunAccent.opacity(0.45), radius: 10, x: 0, y: 4)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // MUST be inside the NavigationStack. Attached outside it, this
            // modifier is silently inert and Browse All does nothing.
            .navigationDestination(item: $browseTarget) { list in
                switch list {
                case .restaurants: RestaurantHubView()
                case .travel:      TravelWishlistView()
                default:           ActivitiesHubView()
                }
            }
        }
        .overlay {
            if let entry = selectedEntry {
                ZStack {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                selectedEntry = nil
                            }
                        }
                    BestOfDetailView(entry: entry, namespace: cardNamespace, onDismiss: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            selectedEntry = nil
                        }
                    }, onEdit: {
                        let captured = entry
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            selectedEntry = nil
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            entryToEdit = captured
                        }
                    })
                }
                .transition(.identity)
            }
        }
        .sheet(item: $entryToEdit) { entry in
            EditEntryView(entry: entry) { updated in
                handleUpdate(updated)
            }
        }
        .sheet(isPresented: $showCustomBoop) {
            BoopView()
        }
        .sheet(isPresented: $showCycle) {
            CycleView()
        }
        .sheet(item: $addTarget) { list in
            if list == .restaurants {
                // The Restaurants card is LA only, so its quick add starts the
                // full form on LA and Bookmarked: the server will not save a
                // restaurant without an address (Elisa, 2026-10-08: "Block the add").
                AddRestaurantView(location: "LA", bookmarked: true) {
                    await lists.load(force: true)
                }
            } else {
                HomeChecklistAddView(list: list) { name, chips in
                    await lists.add(title: name, chips: chips, to: list)
                }
            }
        }
        .sheet(isPresented: $showBookmarksConnect) {
            HomeRecipeBookmarksConnectView { key in
                await lists.connectBookmarks(key: key)
            }
        }
        .task { await load() }
        .task { await lists.load() }
        .task { await loadLiveTrip() }
        .onChange(of: lists.toast) { _, msg in
            guard let msg else { return }
            showToast(msg)
            lists.toast = nil
        }
        .alert("Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    // MARK: - Boop grid (3 columns × 2 rows)

    private func tripBanner(_ trip: Trip) -> some View {
        homeBanner(
            icon: "suitcase.rolling.fill", eyebrow: "ON THIS TRIP NOW",
            title: trip.name, detail: "Open today's plan"
        )
    }

    /// One banner row on the home page: the live trip, and Around Town.
    private func homeBanner(icon: String, eyebrow: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Color.sunBackground)
                .frame(width: 38, height: 38)
                .background(Color.sunAccent)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow)
                    .font(.system(size: 10, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.sunAccent)
                Text(title)
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(Color.sunText)
                Text(detail)
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(Color.sunSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.sunAccent.opacity(0.12))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.sunAccent.opacity(0.3), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var boopGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
        ) {
            ForEach(homeBoops, id: \.self) { preset in
                boopTile(preset)
            }
        }
    }

    private func boopTile(_ preset: String) -> some View {
        Button {
            Task { await sendOneTapBoop(preset) }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.sunSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )

                if sendingBoop == preset {
                    ProgressView()
                        .tint(Color.sunAccent)
                } else {
                    Text(preset)
                        .font(.system(size: 12, weight: .semibold, design: .serif))
                        .foregroundStyle(Color.sunText)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                        .padding(8)
                }
            }
            .frame(height: 80)
        }
        .buttonStyle(.plain)
        .disabled(sendingBoop != nil)
    }

    private func sendOneTapBoop(_ message: String) async {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        sendingBoop = message
        defer { sendingBoop = nil }
        // Toast is fire-and-forget — do NOT await it here, otherwise `sendingBoop`
        // stays locked for the 1.8s toast duration instead of just the send duration.
        do {
            try await BoopService.shared.send(message: message)
            showToast("Boop sent 💛")
        } catch {
            showToast("Send failed — try again")
        }
    }

    @MainActor
    private func showToast(_ message: String) {
        // Cancel any in-flight toast so the newer one wins — single shared
        // @State collides if two sends fire within 1.8s of each other.
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            withAnimation(.easeOut(duration: 0.2)) { toastMessage = message }
            do {
                try await Task.sleep(nanoseconds: 1_800_000_000)
                withAnimation(.easeIn(duration: 0.25)) { toastMessage = nil }
            } catch {
                // Cancelled — a newer toast is taking over; leave the view state
                // alone so the new one's message isn't stomped.
            }
        }
    }

    // MARK: - Entry row

    @ViewBuilder
    private func entryRow(_ entry: BestOfEntry) -> some View {
        BestOfEntryCard(entry: entry)
            .matchedGeometryEffect(id: entry.id, in: cardNamespace)
            .opacity(selectedEntry?.id == entry.id ? 0 : 1)
            .onTapGesture {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    selectedEntry = entry
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    entryToEdit = entry
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.orange)
            }
            .listRowBackground(Color.sunBackground)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }

    private func handleUpdate(_ updated: BestOfEntry) {
        if let idx = memoryEntries.firstIndex(where: { $0.id == updated.id }) {
            memoryEntries[idx] = updated
        } else if nudgeEntry?.id == updated.id {
            nudgeEntry = updated
        }
    }

    // MARK: - New Year's Day view

    private var newYearView: some View {
        let newYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        return VStack(spacing: 16) {
            Text("🎆")
                .font(.system(size: 72, design: .serif))
            Text("Happy New Year")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Color.sunText)
            Text(String(newYear))
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Color.sunAccent)
            Text("See you on the other side")
                .font(.system(size: 14, design: .serif))
                .foregroundStyle(Color.sunSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .listRowBackground(Color.sunBackground)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }

    // MARK: - Section headers

    private var headerDateString: String {
        Date().formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func sectionHeader(_ label: String, accent: Bool) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .serif))
            .tracking(1.2)
            .foregroundStyle(accent ? Color.sunAccent : Color.sunSecondary)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }

    // MARK: - Home checklists

    private func checklistCard(_ list: HomeList) -> some View {
        HomeChecklistCard(
            list: list,
            items: lists[keyPath: list.itemsKey],
            completing: lists.completing,
            onAdd: { addTarget = list },
            onBrowse: { browseTarget = list },
            onComplete: { item in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await lists.complete(item, in: list) }
            }
        )
    }

    // MARK: - Nudge card

    private func nudgeCard(_ entry: BestOfEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CategoryChip(label: entry.category.rawValue, colorHex: entry.category.colorHex)
                Spacer()
                if !entry.isUnassigned {
                    Text(String(entry.year))
                        .font(.system(size: 10, weight: .bold, design: .serif))
                        .tracking(0.8)
                        .foregroundStyle(Color.sunSecondary)
                }
            }

            Text(entry.entry)
                .font(.system(size: 16, weight: .bold, design: .serif))
                .fontDesign(.serif)
                .foregroundStyle(Color.sunText)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !entry.notes.isEmpty {
                Text(entry.notes)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(Color.sunSecondary)
                    .lineLimit(3)
            }
        }
        .padding(16)
        .background(Color.sunSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Skeleton

    private var skeletonView: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    SkeletonEntryCard().frame(height: 12).opacity(0.5)
                    SkeletonEntryCard().frame(height: 28).opacity(0.7)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 24)

                VStack(spacing: 12) {
                    ForEach(0..<2, id: \.self) { _ in
                        SkeletonEntryCard().padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    // MARK: - Load

    /// Deliberately independent of load(): a travel fetch that fails must not
    /// take the rest of Home with it, and the banner is additive.
    private func loadLiveTrip() async {
        guard let trips = try? await TravelService.shared.fetchTrips().trips else { return }
        liveTrip = trips.first { $0.isLiveToday }
    }

    private func load(force: Bool = false) async {
        await DailySetupService.shared.runDailySetup()

        if !force, let cached = NotionService.shared.bestOfDiskCache() {
            applyEntries(cached)
            isLoading = false
            do {
                let fresh = try await NotionService.shared.fetchBestOf(force: true)
                applyEntries(fresh)
            } catch is CancellationError {
            } catch let urlErr as URLError where urlErr.code == .cancelled {
            } catch { }
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let all = try await NotionService.shared.fetchBestOf(force: force)
            applyEntries(all)
        } catch is CancellationError {
            return
        } catch let urlErr as URLError where urlErr.code == .cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // STRICT split: Memory = date-matched, Nudge = Tier-3 year-only (no mixing)
    private func applyEntries(_ all: [BestOfEntry]) {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let todayMonth = cal.component(.month, from: now)
        let todayDay   = cal.component(.day, from: now)

        if todayMonth == 1 && todayDay == 1 {
            isNewYearsDay = true
            memoryEntries = []
            nudgeEntry = nil
            return
        }
        isNewYearsDay = false

        // Memory: every date-matched entry today, excluding improvements
        memoryEntries = all
            .filter { entry in
                !entry.isYearOnly &&
                entry.category != .improvements &&
                cal.component(.month, from: entry.date) == todayMonth &&
                cal.component(.day, from: entry.date) == todayDay
            }
            .sorted { lhs, rhs in
                // Best Moments first, then by year descending
                if lhs.category == .bestMoments && rhs.category != .bestMoments { return true }
                if lhs.category != .bestMoments && rhs.category == .bestMoments { return false }
                return lhs.year > rhs.year
            }

        // Nudge: strict Tier-3 year-only pick, excluding improvements
        let nudgePool = all.filter { $0.isYearOnly && $0.category != .improvements }
        nudgeEntry = DailySetupService.shared.selectEntry(for: now, from: nudgePool)
    }
}
