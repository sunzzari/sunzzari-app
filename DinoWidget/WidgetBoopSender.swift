// The keys live in the app, so the widget's own process can never send.
enum WidgetBoopSender {
    static func send(_ message: String) async -> BoopStatus.Outcome { .failed }
}
