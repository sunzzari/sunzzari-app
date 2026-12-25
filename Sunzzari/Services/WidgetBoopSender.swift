import Foundation

enum WidgetBoopSender {
    static func send(_ message: String) async -> BoopStatus.Outcome {
        // Without an identity, sendPush would still pick a phone.
        guard AppIdentity.current != nil else { return .noIdentity }
        do {
            try await BoopService.shared.send(message: message)
            return .sent
        } catch {
            return .failed
        }
    }
}
