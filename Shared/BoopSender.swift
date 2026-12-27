import Foundation
import UIKit

enum BoopSender {
    static let server = "https://ntfy.sh"
    static let title = "Boop! \(HomeBoops.heart)"

    private static let tagKey = "boopDeviceTag"
    private static var shared: UserDefaults? { UserDefaults(suiteName: WidgetDinoStore.groupID) }

    @MainActor private static var ownTag: String? {
        guard let id = UIDevice.current.identifierForVendor?.uuidString else { return nil }
        return String(id.replacingOccurrences(of: "-", with: "").lowercased().prefix(6))
    }

    /// Stable 6-char device tag used to filter out own sent messages. The widget sends with the app's.
    @MainActor static var deviceTag: String {
        shared?.string(forKey: tagKey) ?? ownTag ?? "unknow"
    }

    @MainActor static func shareDeviceTag() {
        guard let tag = ownTag else { return }
        shared?.set(tag, forKey: tagKey)
    }

    static func post(_ message: String) async throws {
        guard let url = URL(string: "\(server)/\(Constants.Boop.topic)") else { return }
        let tag = await MainActor.run { deviceTag }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(title, forHTTPHeaderField: "X-Title")
        req.setValue("high", forHTTPHeaderField: "X-Priority")
        req.setValue("boop,\(tag)", forHTTPHeaderField: "X-Tags")
        req.httpBody = message.data(using: .utf8)
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw BoopError.sendFailed
        }
    }

    static func send(_ message: String) async throws {
        try await post(message)
        // APNs push for instant delivery (ntfy above is the fallback for polling)
        await PushSender.send(title: title, body: message)
    }

    /// The widget's tap: the post has 10 seconds, then the push has 8.
    static func outcome(of message: String) async -> BoopStatus.Outcome {
        // Without an identity, the push would still pick a phone.
        guard AppIdentity.current != nil else { return .noIdentity }
        let post = Task { try await post(message) }
        let limit = Task {
            try await Task.sleep(for: .seconds(10))
            post.cancel()
        }
        defer { limit.cancel() }
        do {
            try await post.value
        } catch {
            return .failed
        }
        let push = Task { await PushSender.send(title: title, body: message) }
        let pushLimit = Task {
            try await Task.sleep(for: .seconds(8))
            push.cancel()
        }
        await push.value
        pushLimit.cancel()
        return .sent
    }
}

enum BoopError: Error {
    case sendFailed
}

enum PushSender {
    /// Fetches the partner's DeviceToken from Notion, then POSTs to the push endpoint.
    static func send(title: String, body: String) async {
        let partnerPageID = AppIdentity.isBranch
            ? Constants.Status.hummingbirdPageID
            : Constants.Status.branchPageID

        guard let token = await deviceToken(pageID: partnerPageID), !token.isEmpty else { return }
        guard let url = URL(string: Constants.Status.pushEndpoint) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Constants.Status.pushSecret, forHTTPHeaderField: "X-Sunzzari-Secret")
        let payload: [String: String] = ["title": title, "body": body, "deviceToken": token]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        _ = try? await URLSession.shared.data(for: req)
    }

    private static func deviceToken(pageID: String) async -> String? {
        guard let url = URL(string: "https://api.notion.com/v1/pages/\(pageID)") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(Constants.Notion.token)", forHTTPHeaderField: "Authorization")
        req.setValue(Constants.Notion.version, forHTTPHeaderField: "Notion-Version")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = json["properties"] as? [String: Any],
              let rtArr = (props["DeviceToken"] as? [String: Any])?["rich_text"] as? [[String: Any]]
        else { return nil }
        return rtArr.compactMap { $0["plain_text"] as? String }.joined()
    }
}
