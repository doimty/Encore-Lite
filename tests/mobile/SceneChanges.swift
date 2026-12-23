import SwiftUI

// A non-UI process can exercise the opaque result ABI without attaching
// a scene. No initial action should execute during construction.
@main struct SceneChanges {
    @MainActor static func main() {
        for value in 0..<128 {
            let scene = WindowGroup { EmptyView() }
                .onChange(of: value, initial: true) { _, _ in
                    fatalError("unmounted scene delivered a value")
                }
                .onChange(of: value, initial: false) {
                    fatalError("unmounted scene delivered an action")
                }
            withExtendedLifetime(scene) { precondition(MemoryLayout.size(ofValue: scene) > 0) }
        }
        print("Constructed and released 128 scenes with both change overloads")
    }
}
