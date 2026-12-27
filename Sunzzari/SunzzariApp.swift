import SwiftUI
import UserNotifications

extension Notification.Name {
    static let openWeeklyBestOf = Notification.Name("sunzzari.openWeeklyBestOf")
}

@main
struct SunzzariApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    // Buffer for cold-launch notification taps — ContentView drains this on first task
    // if the post fired before its .onReceive was attached.
    static var pendingWeeklyBestOfDeepLink = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Handle background location relaunch — restart significant change monitoring immediately
        if launchOptions?[UIApplication.LaunchOptionsKey.location] != nil {
            LocationService.shared.startSignificantLocationChanges()
        }
        // Shared HTTP cache sized for gallery thumbnails — AsyncImage piggybacks on URLCache.shared.
        URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 500_000_000)
        // ── Global nav bar appearance (must run before any views are created) ──
        // Uses UINavigationBarAppearance so .toolbarBackground() in views cannot
        // override the serif font — this is the only reliable approach in iOS 15+.
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = UIColor(red: 0x1F/255, green: 0x29/255, blue: 0x37/255, alpha: 1) // sunSurface #1F2937
        let serifInline = UIFont.systemFont(ofSize: 17, weight: .semibold).fontDescriptor.withDesign(.serif)
        var inlineAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.white]
        if let si = serifInline { inlineAttrs[.font] = UIFont(descriptor: si, size: 17) }
        navAppearance.titleTextAttributes = inlineAttrs
        let serifLarge = UIFont.systemFont(ofSize: 34, weight: .bold).fontDescriptor.withDesign(.serif)
        var largeTitleAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.white]
        if let sd = serifLarge { largeTitleAttrs[.font] = UIFont(descriptor: sd, size: 34) }
        navAppearance.largeTitleTextAttributes = largeTitleAttrs
        UINavigationBar.appearance().standardAppearance   = navAppearance
        UINavigationBar.appearance().compactAppearance    = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance

        // ── Global tab bar appearance ──
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor(red: 0x1F/255, green: 0x29/255, blue: 0x37/255, alpha: 1) // sunSurface
        // Serif tab-bar labels so UIKit chrome matches the SwiftUI .fontDesign(.serif) inheritance.
        let tabLabelDescriptor = UIFont.systemFont(ofSize: 10, weight: .medium).fontDescriptor.withDesign(.serif)
        if let td = tabLabelDescriptor {
            let font = UIFont(descriptor: td, size: 10)
            tabAppearance.stackedLayoutAppearance.normal.titleTextAttributes[.font]   = font
            tabAppearance.stackedLayoutAppearance.selected.titleTextAttributes[.font] = font
            tabAppearance.inlineLayoutAppearance.normal.titleTextAttributes[.font]    = font
            tabAppearance.inlineLayoutAppearance.selected.titleTextAttributes[.font]  = font
            tabAppearance.compactInlineLayoutAppearance.normal.titleTextAttributes[.font]   = font
            tabAppearance.compactInlineLayoutAppearance.selected.titleTextAttributes[.font] = font
        }
        UITabBar.appearance().standardAppearance    = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance  = tabAppearance

        AppIdentity.shareWithWidget()
        BoopSender.shareDeviceTag()
        UNUserNotificationCenter.current().delegate = self
        // Register for remote (APNs) push notifications
        UIApplication.shared.registerForRemoteNotifications()
        Task { _ = try? await NotionService.shared.fetchDinosaurs() }
        Task {
            await NotificationService.shared.requestPermission()
            // Run today's setup first (precise pick + 9am notification)
            await DailySetupService.shared.runDailySetup()
            // Safety-net: schedule 30-day fallback pool for days the app isn't opened
            let allEntries = (try? await NotionService.shared.fetchBestOf()) ?? []
            await NotificationService.shared.scheduleOnThisDay(allEntries: allEntries)
            // Weekly Sunday 8pm prompt for batch Best Of capture
            await NotificationService.shared.scheduleWeeklyBestOfPrompt()
            // Daily 10am/2pm/6pm story nudge
            await NotificationService.shared.scheduleStoryNudge()
            // Clear any stale midnight trigger notifications left from previous builds
            let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            let stale = pending.filter { $0.identifier.hasPrefix("sunzzari-midnight-") }.map(\.identifier)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: stale)
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        Task { await StatusService.shared.storeDeviceToken(token) }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("[APNs] Failed to register:", error)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let id = notification.request.identifier
        let content = notification.request.content

        // Increment badge for remote pushes (local notifications set their own badge)
        if !id.hasPrefix("sunzzari-boop-") && !id.hasPrefix("sunzzari-status-") {
            let current = UIApplication.shared.applicationIconBadgeNumber
            UNUserNotificationCenter.current().setBadgeCount(current + 1)
        }

        // Mirror notification into the in-app inbox for foreground arrivals.
        // BoopService and StatusService already append from their polling paths;
        // this catches APNs deliveries that bypass polling.
        if id.hasPrefix("sunzzari-boop-") {
            NotificationInboxService.shared.append(
                id: id, type: .boop, title: "Boop! 💛", subtitle: content.body
            )
        } else if id.hasPrefix("sunzzari-status-") {
            NotificationInboxService.shared.append(
                id: id, type: .statusPrompt, title: content.body, subtitle: "Tap to update yours"
            )
        } else if id == "sunzzari-weekly-bestof" {
            NotificationInboxService.shared.append(
                id: weeklyInboxID(), type: .weeklyBestOf,
                title: "Weekly Best Of",
                subtitle: "Any highlights from the week?"
            )
        }

        completionHandler([.banner, .sound])
    }

    /// Stable per-week ID so the same week's prompt only enters the inbox once.
    private func weeklyInboxID() -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        let year = comps.yearForWeekOfYear ?? 0
        let week = comps.weekOfYear ?? 0
        return "sunzzari-weekly-bestof-\(year)-\(week)"
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.content.userInfo["destination"] as? String == "weekly-bestof" {
            AppDelegate.pendingWeeklyBestOfDeepLink = true
            NotificationCenter.default.post(name: .openWeeklyBestOf, object: nil)
        }
        completionHandler()
    }
}
