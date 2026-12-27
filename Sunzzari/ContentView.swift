import SwiftUI
import UserNotifications

struct ContentView: View {
    // Persisted so the app reopens where she left it. Elisa, 2026-09-06:
    // "before it was always taking me to the home page. but when im traveling i
    // want to go directly to the travel page i was on."
    @AppStorage("sunzzari_last_tab") private var selectedTab = 0
    @State private var resumeTrip: Trip?
    @State private var showTravel = false
    @State private var showIdentitySetup = false
    @State private var showWeeklyBestOf = false
    @State private var showInbox = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                TodayView()
                    .tabItem {
                        Label("Home", systemImage: "sparkles")
                    }
                    .tag(0)

                ThoughtActionView()
                    .tabItem {
                        Label("Thoughts", systemImage: "lightbulb.fill")
                    }
                    .tag(1)

                StoriesView(selectedTab: $selectedTab)
                    .tabItem {
                        Label("Stories", systemImage: "circle.dashed.inset.filled")
                    }
                    .tag(2)

                HubView(resumeTrip: $resumeTrip, showTravel: $showTravel)
                    .tabItem {
                        Label("Hub", systemImage: "square.grid.2x2.fill")
                    }
                    .tag(3)

                UtilityView()
                    .tabItem {
                        Label("More", systemImage: "ellipsis.circle.fill")
                    }
                    .tag(4)
            }
            .tint(.sunAccent)
            .fontDesign(.serif)

            // Warm ambient glow — two-point radial system matching travel map body::before
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [Color(hex: "#FBBF24").opacity(0.10), .clear],
                        center: .init(x: 0.0, y: 1.0),
                        startRadius: 0,
                        endRadius: geo.size.height * 0.55
                    )
                    RadialGradient(
                        colors: [Color(hex: "#F97316").opacity(0.05), .clear],
                        center: .init(x: 1.0, y: 0.0),
                        startRadius: 0,
                        endRadius: geo.size.width * 0.6
                    )
                }
                .ignoresSafeArea()
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .sheet(isPresented: $showIdentitySetup) {
            SettingsView(onComplete: { showIdentitySetup = false })
                .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showWeeklyBestOf) {
            WeeklyBestOfInputView()
        }
        .sheet(isPresented: $showInbox) {
            NotificationInboxView { entry in
                switch entry.type {
                case .boop:
                    break
                case .statusPrompt:
                    selectedTab = 2
                case .thoughtAction:
                    selectedTab = 1
                case .weeklyBestOf:
                    showWeeklyBestOf = true
                case .storyUpdate:
                    selectedTab = 2
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openWeeklyBestOf)) { _ in
            showWeeklyBestOf = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .openInbox)) { _ in
            showInbox = true
        }
        // After the user views a story, re-sync inbox so the unseen count
        // drops (or the entry auto-marks read when the bucket is fully watched).
        // Local update — uses cached stories, no Notion refetch.
        .onReceive(NotificationCenter.default.publisher(for: .storiesDidMarkSeen)) { _ in
            Task { await refreshInboxFromCachedStories() }
        }
        .task {
            if AppIdentity.current == nil {
                showIdentitySetup = true
            }
            // Drain cold-launch deep-link buffer — handles the race where didReceive
            // posted before onReceive was attached (notification tapped from killed state).
            if AppDelegate.pendingWeeklyBestOfDeepLink {
                AppDelegate.pendingWeeklyBestOfDeepLink = false
                showWeeklyBestOf = true
            }
            await BoopService.shared.checkForBoops()
            await ThoughtActionService.shared.checkForNewEntries()
            await syncWeeklyBestOfFromDelivered()
            await syncStoriesIntoInbox()
            await syncBadgeFromInbox()
        }
        // Its own task: the widget's day must not wait behind the checks above.
        .task { await TravelWidgetSync.refresh() }
        .task {
            // Reopen the trip screen she was last on. Reads the on-disk trip
            // cache, so this works with no signal, and does nothing at all if
            // there is no resumable trip.
            if let trip = TravelResume.tripToResume(from: TravelResume.cachedTrips()) {
                selectedTab = 3          // Hub owns the travel navigation stack
                resumeTrip = trip
            }
        }
        .onOpenURL { url in
            if url == TravelResume.widgetURL { openTravelFromWidget() }
            if url == TravelWidgetStore.shortlistedURL { openTravelFromWidget(shortlisted: true) }
        }
        .onChange(of: resumeTrip) { previous, current in
            // She popped back out of the resumed screen: stop reopening it, so
            // backing out and quitting does not trap her in travel next launch.
            if previous != nil && current == nil { TravelResume.forget() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await TravelWidgetSync.refresh() }
                Task {
                    await BoopService.shared.checkForBoops()
                    await ThoughtActionService.shared.checkForNewEntries()
                    await syncWeeklyBestOfFromDelivered()
                    await syncStoriesIntoInbox()
                    await DailySetupService.shared.runDailySetup()
                    await syncBadgeFromInbox()
                }
            }
        }
    }

    private func openTravelFromWidget(shortlisted: Bool = false) {
        let live = TravelResume.cachedTrips().first(where: \.isLiveToday)
        TravelResume.widgetOpened(onTrip: live, shortlisted: shortlisted)
        // Already on the trip, under Home or Hub: it jumps to today where it is.
        if let live, TravelResume.visibleID == live.id { return }
        selectedTab = 3
        Task {
            // The Hub's top screen needs a moment to appear and report itself.
            try? await Task.sleep(for: .milliseconds(400))
            if let live {
                if TravelResume.visibleID != live.id { resumeTrip = live }
                return
            }
            guard TravelResume.visibleID == nil, resumeTrip == nil, !showTravel else { return }
            switch TravelResume.lastState(from: TravelResume.cachedTrips()) {
            case .trip(let trip): resumeTrip = trip
            case .list: showTravel = true
            }
        }
    }

    /// Drives the iOS app icon badge from the in-app inbox unread count.
    /// Replaces Session 52's deliveredNotifications.count sync — closes the gap
    /// where APNs pushes without aps.badge would not bump the count.
    private func syncBadgeFromInbox() async {
        let count = NotificationInboxService.shared.unreadCount
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }

    /// Pull active stories from Notion and aggregate partner-authored entries
    /// into the inbox at one entry per (person, day) bucket. Foreground-only
    /// path -- background APNs alone cannot guarantee inbox aggregation since
    /// willPresent only runs in foreground and remote pushes don't carry a
    /// sunzzari- prefixed identifier the inbox can route on. Force-fresh fetch
    /// so a story posted seconds ago lands in the inbox instead of being
    /// masked by a stale cache. Identity gate skips first-launch state where
    /// AppIdentity.current is nil and isHummingbird falsely returns false.
    /// Debounced to 30s so rapid foreground/background cycles (returning
    /// from Photos picker, Settings, Control Center) don't burn through the
    /// Notion 3 req/s rate limit.
    private func syncStoriesIntoInbox(force: Bool = false) async {
        guard AppIdentity.current != nil else { return }
        let key = "sunzzari_last_story_sync"
        let last = UserDefaults.standard.double(forKey: key)
        let now = Date().timeIntervalSince1970
        if !force, last > 0, now - last < 30 { return }
        UserDefaults.standard.set(now, forKey: key)

        let stories: [StoryPost]
        do {
            stories = try await NotionService.shared.fetchActiveStories(force: true)
        } catch {
            return
        }
        let me: StoryPost.Person = AppIdentity.isHummingbird ? .cathy : .elisa

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        let grouped = Dictionary(grouping: stories.filter { $0.person != me }) { story -> String in
            "\(story.person.rawValue)-\(dayFormatter.string(from: story.postedAt))"
        }

        for (_, bucket) in grouped {
            let sorted = bucket.sorted { $0.postedAt > $1.postedAt }
            guard let latest = sorted.first else { continue }
            let person = latest.person
            let dayStr = dayFormatter.string(from: latest.postedAt)
            let entryID = "sunzzari-story-day-\(person.rawValue)-\(dayStr)"

            // Count UNSEEN stories only -- "Elisa posted 5 stories" was always
            // showing the day's total, even when you'd already watched some.
            // Fall back to latest's seen state so an all-seen bucket auto-marks
            // its inbox entry read instead of lingering with a stale "new" badge.
            let unseen = SeenStoriesStore.shared.unseenCount(in: bucket)
            if unseen == 0 {
                NotificationInboxService.shared.markRead(entryID)
                continue
            }

            let title = unseen == 1
                ? "\(person.rawValue) posted a story"
                : "\(person.rawValue) posted \(unseen) stories"

            let subtitle: String
            if !latest.caption.isEmpty {
                subtitle = latest.caption
            } else if let loc = latest.location, !loc.isEmpty {
                subtitle = loc
            } else {
                subtitle = "Tap to watch"
            }

            NotificationInboxService.shared.upsert(
                id: entryID,
                type: .storyUpdate,
                title: title,
                subtitle: subtitle,
                timestamp: latest.postedAt
            )
        }
    }

    /// Local-only inbox refresh after a story is viewed. Recomputes unseen
    /// counts against the cached active stories so the badge / inbox text
    /// updates immediately without burning a Notion request.
    private func refreshInboxFromCachedStories() async {
        guard AppIdentity.current != nil,
              let stories = NotionService.shared.storiesActiveDiskCache() else { return }
        let me: StoryPost.Person = AppIdentity.isHummingbird ? .cathy : .elisa
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"
        let grouped = Dictionary(grouping: stories.filter { $0.person != me }) { story -> String in
            "\(story.person.rawValue)-\(dayFormatter.string(from: story.postedAt))"
        }
        for (_, bucket) in grouped {
            guard let latest = bucket.max(by: { $0.postedAt < $1.postedAt }) else { continue }
            let person = latest.person
            let dayStr = dayFormatter.string(from: latest.postedAt)
            let entryID = "sunzzari-story-day-\(person.rawValue)-\(dayStr)"
            let unseen = SeenStoriesStore.shared.unseenCount(in: bucket)
            if unseen == 0 {
                NotificationInboxService.shared.markRead(entryID)
                continue
            }
            let title = unseen == 1
                ? "\(person.rawValue) posted a story"
                : "\(person.rawValue) posted \(unseen) stories"
            let subtitle: String
            if !latest.caption.isEmpty {
                subtitle = latest.caption
            } else if let loc = latest.location, !loc.isEmpty {
                subtitle = loc
            } else {
                subtitle = "Tap to watch"
            }
            NotificationInboxService.shared.upsert(
                id: entryID,
                type: .storyUpdate,
                title: title,
                subtitle: subtitle,
                timestamp: latest.postedAt
            )
        }
        await syncBadgeFromInbox()
    }

    /// Recovery path: if the Sunday 8pm weekly notification fired while the app was
    /// killed, willPresent never ran. On next foreground, scan delivered notifications
    /// for the weekly identifier and append an inbox entry if not already present.
    private func syncWeeklyBestOfFromDelivered() async {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        let weekly = delivered.first { $0.request.identifier == "sunzzari-weekly-bestof" }
        guard weekly != nil else { return }
        let cal = Calendar.current
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        let weekID = "sunzzari-weekly-bestof-\(comps.yearForWeekOfYear ?? 0)-\(comps.weekOfYear ?? 0)"
        NotificationInboxService.shared.append(
            id: weekID,
            type: .weeklyBestOf,
            title: "Weekly Best Of",
            subtitle: "Any highlights from the week?"
        )
    }
}

#Preview {
    ContentView()
}
