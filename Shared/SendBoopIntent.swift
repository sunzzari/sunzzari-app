import AppIntents
import WidgetKit

nonisolated struct SendBoopIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Send a boop"
    static let isDiscoverable = false

    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { [.main] }

    @Parameter(title: "Boop") var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult {
        let outcome = await WidgetBoopSender.send(message)
        BoopStatus(message: message, outcome: outcome, date: .now).save()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetDinoStore.widgetKind)
        return .result()
    }
}
