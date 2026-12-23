import SwiftUI
import WidgetKit

private struct Sample: ControlWidget {
    var body: EmptyControlWidgetConfiguration {
        // An iOS 16 widget bundle must never evaluate the unsupported control.
        return unexpected()
    }
    private func unexpected() -> EmptyControlWidgetConfiguration {
        fatalError("Unexpected Control Center evaluation")
    }
}

@main struct ControlClient {
    @MainActor @inline(never) static func check<W: Widget>(_ widget: W) {
        precondition(W.Body.self == EmptyWidgetConfiguration.self)
        withExtendedLifetime(widget.body) {}
    }
    @MainActor static func main() {
        let environment = EnvironmentValues()
        let margins = environment[keyPath: \.widgetContentMargins]
        precondition(margins == EdgeInsets())
        precondition(environment[keyPath: \.showsWidgetContainerBackground])
        let image = Image(systemName: "star")
        for mode: WidgetAccentedRenderingMode? in [.accented, .desaturated, .accentedDesaturated, .fullColor, nil] {
            let result = image.widgetAccentedRenderingMode(mode)
            precondition(type(of: result) == Image.self)
        }
        for _ in 0..<32 {
            check(_ControlWidgetAdaptor(Sample()))
        }
        print("Control widgets omitted from 32 configurations")
    }
}
