// Stand-ins for the SwiftUI types WidgetKit 27 extends (module SwiftUICore, ABI name SwiftUI, never linked).
// Used by shims/modern/swift/WidgetKit: only the declarations matter (protocol requirements are not called there).
// `SwiftUI.WidgetConfiguration`, `ControlWidgetConfiguration`, `ContainerBackgroundPlacement` and `Image` are exported
// by the relinked SwiftUI (build/modern/manifest.json).
import Foundation

public protocol WidgetConfiguration { associatedtype Body: WidgetConfiguration; var body: Self.Body { get } }
public protocol ControlWidgetConfiguration { associatedtype Body: ControlWidgetConfiguration; var body: Self.Body { get } }

public struct ContainerBackgroundPlacement {
    public static var navigation: ContainerBackgroundPlacement { fatalError() }
}

@frozen public struct Image: View {
    var provider: AnyObject
    public typealias Body = Image
    public var body: Image { fatalError() }
}
