import Foundation

nonisolated struct BoopStatus: Codable, Equatable, Sendable {
    enum Outcome: String, Codable, Sendable {
        case sent, failed, noIdentity
    }

    let message: String
    let outcome: Outcome
    let date: Date

    private static let key = "boopStatus"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetDinoStore.groupID) }

    // The widget reloads twice after a boop, seconds apart, so the end is a fixed time.
    var visibleUntil: Date { date + (outcome == .sent ? 5 : 9) }

    var label: String {
        switch outcome {
        case .sent:       return "Sent \(HomeBoops.heart)"
        case .failed:     return "Try again"
        case .noIdentity: return "Open Sunzzari first"
        }
    }

    static func recent(at now: Date) -> BoopStatus? {
        guard let data = defaults?.data(forKey: key),
              let status = try? JSONDecoder().decode(BoopStatus.self, from: data),
              status.date <= now, now < status.visibleUntil else { return nil }
        return status
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }
}
