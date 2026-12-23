// Overlay gaps (docs/modern/overlay-gaps.md): UISceneConnectionOptions.appIntent (iOS 18, module _AppIntents_UIKit).
//
// Compiled as EncoreAppIntentsUIKitSeam with ABI name `_AppIntents_UIKit`. Scenes are never connected by an App
// Intent on iOS 16 (the intent-to-scene hand-off is a FrontBoard action of iOS 18), so no intent is carried.
import UIKit

public protocol UISceneAppIntent {}

extension UIScene.ConnectionOptions {
    public var appIntent: (any UISceneAppIntent)? { nil }
}
