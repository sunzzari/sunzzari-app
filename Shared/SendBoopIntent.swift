import AppIntents
import WidgetKit

nonisolated struct SendBoopIntent: AppIntent {
    static let title: LocalizedStringResource = "Send a boop"
    static let isDiscoverable = false

    @Parameter(title: "Boop") var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        let outcome = await BoopSender.outcome(of: message)
        BoopStatus(message: message, outcome: outcome, date: .now).save()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetDinoStore.widgetKind)
        return .result()
    }
}
