// Built as a separate WidgetKit module to get the SDK's resilient class
// metadata, shared getter and dispatch thunks. iOS 16 has no registered
// third-party controls. A reload therefore matches zero controls. Do not
// spend a home screen widget's timeline budget on a control request.
public class ControlCenter {
    public static let shared = ControlCenter()

    private init() {}

    public func reloadControls(ofKind kind: String) {}
    public func reloadAllControls() {}
}
