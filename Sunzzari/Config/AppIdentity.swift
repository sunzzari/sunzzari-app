import Foundation

enum SunzzariPerson: String {
    case branch      = "Branch"
    case hummingbird = "Hummingbird"
}

struct AppIdentity {
    static let udKey = "sunzzari_identity"

    private static var shared: UserDefaults? { UserDefaults(suiteName: WidgetDinoStore.groupID) }

    static var current: SunzzariPerson? {
        get { (UserDefaults.standard.string(forKey: udKey) ?? shared?.string(forKey: udKey)).flatMap(SunzzariPerson.init) }
        set {
            UserDefaults.standard.set(newValue?.rawValue, forKey: udKey)
            shared?.set(newValue?.rawValue, forKey: udKey)
        }
    }

    /// The widget runs outside the app and reads the choice from the shared folder.
    static func shareWithWidget() {
        guard let own = UserDefaults.standard.string(forKey: udKey) else { return }
        shared?.set(own, forKey: udKey)
    }

    static var isBranch: Bool      { current == .branch }
    static var isHummingbird: Bool { current == .hummingbird }
}
