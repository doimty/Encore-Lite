import WidgetKit
#if WEAK_CONTROLS
import Darwin
@_silgen_name("hasControlMetadata") private func hasControlMetadata() -> Int32
#endif

@inline(never)
private func refresh(_ center: ControlCenter, _ kind: String) {
    center.reloadControls(ofKind: kind)
    center.reloadAllControls()
}

@main struct Controls {
    static func main() {
        #if WEAK_CONTROLS
        guard hasControlMetadata() != 0 else {
            print("WidgetKit.ControlCenter metadata is unbound")
            exit(2)
        }
        #endif
        let center = ControlCenter.shared
        for index in 0..<256 {
            let next = ControlCenter.shared
            precondition(next === center && type(of: next) == ControlCenter.self)
            refresh(next, "org.encore.test.control.\(index)")
        }
        print("ControlCenter preserved identity through 256 reload cycles")
    }
}
