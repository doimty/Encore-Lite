// Module GenerativeModels (iOS 26 private framework): availability types SwiftUI 27 references.
public struct GenerativeModelsAvailability {
    public enum Availability {
        case available
        case unavailable(UnavailableInfo)

        public struct UnavailableInfo {
            public enum UnavailableReason {
                case deviceNotEligible
                case notEnabled
                case modelNotReady
                case startupInProgress
            }
            public let reason: UnavailableReason
        }
    }
}
