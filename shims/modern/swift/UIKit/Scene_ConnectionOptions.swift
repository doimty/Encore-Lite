// Scene connection options, scene activation requests and window scene placements of the iOS 27 UIKit overlay,
// rebuilt on top of the iOS 16 scene API (module UIKit; see docs/modern/uikit-seam.md section 4.4).
//
// iOS 27 carries a typed payload from `UIApplication.activateSceneSession(for:)` to the new scene's
// `UISceneConnectionOptions` through a FrontBoard action. iOS 16 has no such channel, but a scene activation
// request can carry an `NSUserActivity`, which arrives again in `connectionOptions.userActivities`. The payload
// is therefore JSON-encoded into the user activity under a private key and decoded again by the subscript.
// A launch that nothing requested (the normal case) has no such key and reads nil.
import Foundation
import ObjectiveC

// MARK: - Connection option definitions

public protocol UISceneConnectionOptionDefinition {
    associatedtype Payload: Codable
    associatedtype SceneType: UIScene
    associatedtype SceneDelegate
    associatedtype SceneDelegateMethod

    static var sceneDelegateMethod: (SceneDelegate) -> SceneDelegateMethod { get }
    static func invokeSceneDelegate(_ method: SceneDelegateMethod, scene: SceneType, payload: Payload)
    static func didFinishHandling(payload: Payload, for scene: SceneType)
    static func didFailHandling(error: any Error, sceneSession: UISceneSession, payload: Payload?)
}

extension UISceneConnectionOptionDefinition {
    public static func didFinishHandling(payload: Payload, for scene: SceneType) {}

    public static func didFailHandling(error: any Error, sceneSession: UISceneSession, payload: Payload?) {}
}

extension UISceneConnectionOptionDefinition where SceneDelegateMethod == (SceneType) -> Void {
    public static func invokeSceneDelegate(_ method: @escaping (SceneType) -> Void, scene: SceneType, payload: Payload) {
        method(scene)
    }
}

public protocol _UISceneConnectionOptionDefinitionCustomHandling {
    var connectionOptionDefinitionTarget: AnyObject? { get }

    func handleConnectionOptionDefinition<D: UISceneConnectionOptionDefinition>(
        payload: D.Payload, definition: D.Type, scene: D.SceneType
    ) async throws
}

public enum UISceneConnectionOptionDefinitionError: Error {
    case invalidAction
    case definitionNotFound
    case missingDefinitionID
    case missingPayloadData
    case nonConformingDelegate
    case minimumSceneTypeNotSatisfied
}

// The user-activity key one definition's payload travels under.
private func sceneOptionPayloadKey<D: UISceneConnectionOptionDefinition>(_ definition: D.Type) -> String {
    "EncoreSceneConnectionOption:" + String(reflecting: definition)
}

// Type of the carrier activity when the request had none of its own.
private let sceneOptionCarrierActivityType = "com.apple.uikit.encore.sceneConnectionOptions"

// MARK: - UISceneConnectionOptions

extension UIScene.ConnectionOptions {
    public subscript<D: UISceneConnectionOptionDefinition, P>(_ definition: D.Type) -> P? where P == D.Payload {
        get {
            let key = sceneOptionPayloadKey(definition)
            for activity in userActivities {
                guard let data = activity.userInfo?[key] as? Data else { continue }
                if let payload = try? JSONDecoder().decode(D.Payload.self, from: data) { return payload }
            }
            return nil
        }
    }

    public func contains(targetContentIdentifier: String) -> Bool {
        for activity in userActivities where activity.targetContentIdentifier == targetContentIdentifier {
            return true
        }
        if let content = notificationResponse?.notification.request.content,
            content.targetContentIdentifier == targetContentIdentifier
        {
            return true
        }
        return false
    }
}

// MARK: - Window scene placement

public protocol UIWindowScenePlacement: Hashable {}

public struct UIWindowSceneStandardPlacement: UIWindowScenePlacement {
    public init() {}
}
extension UIWindowScenePlacement where Self == UIWindowSceneStandardPlacement {
    public static func standard() -> Self { UIWindowSceneStandardPlacement() }
}

public struct UIWindowSceneProminentPlacement: UIWindowScenePlacement {
    public init() {}
}

extension UIWindowScenePlacement where Self == UIWindowSceneProminentPlacement {
    public static func prominent() -> Self { UIWindowSceneProminentPlacement() }
}

private nonisolated(unsafe) var scenePlacementKey: UInt8 = 0

extension UIWindowScene.ActivationRequestOptions {
    public var placement: (any UIWindowScenePlacement)? {
        get { objc_getAssociatedObject(self, &scenePlacementKey) as? any UIWindowScenePlacement }
        set {
            objc_setAssociatedObject(self, &scenePlacementKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            // iOS 16 knows one placement, through the iOS 15 presentation style.
            if newValue is UIWindowSceneProminentPlacement {
                preferredPresentationStyle = .prominent
            } else if newValue != nil {
                preferredPresentationStyle = .standard
            } else {
                preferredPresentationStyle = .automatic
            }
        }
    }
}

// MARK: - Activation requests

public struct UISceneSessionActivationRequest: Hashable {
    private var _role: UISceneSession.Role
    private var _session: UISceneSession?
    private var _configuration: UISceneConfiguration?
    private var _payloads: [String: Data] = [:]

    public var role: UISceneSession.Role { _role }

    public var session: UISceneSession? { _session }

    public var userActivity: NSUserActivity?

    public var options: UIScene.ActivationRequestOptions?

    public init(
        role: UISceneSession.Role = .windowApplication,
        userActivity: NSUserActivity? = nil,
        options: UIScene.ActivationRequestOptions? = nil
    ) {
        _role = role
        self.userActivity = userActivity
        self.options = options
    }

    public init(
        session: UISceneSession,
        userActivity: NSUserActivity? = nil,
        options: UIScene.ActivationRequestOptions? = nil
    ) {
        _role = session.role
        _session = session
        self.userActivity = userActivity
        self.options = options
    }

    public init(
        configuration: UISceneConfiguration,
        userActivity: NSUserActivity? = nil,
        options: UIScene.ActivationRequestOptions? = nil
    ) {
        _role = configuration.role
        _configuration = configuration
        self.userActivity = userActivity
        self.options = options
    }

    public subscript<D: UISceneConnectionOptionDefinition, P>(_ definition: D.Type) -> P? where P == D.Payload {
        get {
            guard let data = _payloads[sceneOptionPayloadKey(definition)] else { return nil }
            return try? JSONDecoder().decode(D.Payload.self, from: data)
        }
        set {
            let key = sceneOptionPayloadKey(definition)
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                _payloads[key] = data
            } else {
                _payloads[key] = nil
            }
        }
    }

    // The activity that goes to iOS 16: the caller's, with the payloads added.
    fileprivate func sceneActivationActivity() -> NSUserActivity? {
        if _payloads.isEmpty { return userActivity }
        let activity = userActivity ?? NSUserActivity(activityType: sceneOptionCarrierActivityType)
        var info = activity.userInfo ?? [:]
        for (key, data) in _payloads { info[key] = data }
        activity.addUserInfoEntries(from: info)
        return activity
    }
}

extension UIApplication {
    public func activateSceneSession(
        for request: UISceneSessionActivationRequest,
        errorHandler: (((any Error) -> Void))? = nil
    ) {
        requestSceneSessionActivation(
            request.session,
            userActivity: request.sceneActivationActivity(),
            options: request.options,
            errorHandler: errorHandler
        )
    }
}

extension UIWindowScene.ActivationConfiguration {
    public convenience init(
        userActivity: NSUserActivity,
        options: UIWindowScene.ActivationRequestOptions? = nil,
        preview: UITargetedPreview? = nil
    ) {
        self.init(__userActivity: userActivity)
        self.options = options
        self.preview = preview
    }
}
