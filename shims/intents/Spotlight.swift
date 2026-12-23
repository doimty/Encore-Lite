import CoreSpotlight
import Foundation

// iOS 16 cannot store indexed AppEntity instances. Signal the unavailable
// feature to the caller rather than claiming that device search was updated.
extension CSSearchableIndex {
    @_silgen_name("$sSo17CSSearchableIndexC10AppIntentsE05indexC8Entities_8priorityySayxG_SitYaKAC13IndexedEntityRzlF")
    public func encoreIndex<T: IndexedEntity>(_ entities: [T], priority: Int) async throws {
        throw CocoaError(.featureUnsupported)
    }

    @_silgen_name("$sSo17CSSearchableIndexC10AppIntentsE06deleteC8Entities6ofTypeyxm_tYaKAC13IndexedEntityRzlF")
    public func encoreDelete<T: IndexedEntity>(ofType type: T.Type) async throws {
        throw CocoaError(.featureUnsupported)
    }
}
