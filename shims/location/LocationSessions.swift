// iOS 17/18 CoreLocation Swift types on iOS 16's CLLocationManager: CLLocationUpdate.liveUpdates,
// CLServiceSession and CLBackgroundActivitySession. Apps built for iOS 18 use them without an availability check.
// Module name CoreLocationSeam, ABI name CoreLocation, so the mangled names match what the apps import. The
// declarations follow Apple's CoreLocation.swiftinterface; CoreLocation itself comes in through the bridging header.
import Foundation

public final class CLBackgroundActivitySession: @unchecked Sendable {
    public init() {}
    // iOS 16 keeps delivering in the background through the app's own location background mode.
    public func invalidate() {}
}

public final class CLServiceSession: @unchecked Sendable {
    public enum AuthorizationRequirement { case none, whenInUse, always }
    private var manager: CLLocationManager?

    public init(authorization: AuthorizationRequirement) {
        request(authorization, purpose: nil)
    }
    public init(authorization: AuthorizationRequirement, fullAccuracyPurposeKey: String) {
        request(authorization, purpose: fullAccuracyPurposeKey)
    }
    public func invalidate() {
        DispatchQueue.main.async { self.manager = nil }
    }

    private func request(_ authorization: AuthorizationRequirement, purpose: String?) {
        guard authorization != .none || purpose != nil else { return }
        DispatchQueue.main.async {
            let manager = CLLocationManager()
            self.manager = manager
            switch authorization {
            case .whenInUse: manager.requestWhenInUseAuthorization()
            case .always: manager.requestAlwaysAuthorization()
            case .none: break
            }
            if let purpose, manager.accuracyAuthorization == .reducedAccuracy {
                manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: purpose)
            }
        }
    }
}

public struct CLLocationUpdate: @unchecked Sendable {
    public enum LiveConfiguration: Sendable { case `default`, automotiveNavigation, otherNavigation, fitness, airborne }

    public var location: CLLocation?
    public var accuracyLimited: Bool
    public var authorizationDenied: Bool
    public var authorizationDeniedGlobally: Bool
    public var authorizationRestricted: Bool
    public var authorizationRequestInProgress: Bool
    public var serviceSessionRequired: Bool { false }

    public struct Updates: AsyncSequence, Sendable {
        public typealias Element = CLLocationUpdate
        let configuration: LiveConfiguration
        public struct Iterator: AsyncIteratorProtocol {
            var base: AsyncStream<CLLocationUpdate>.Iterator
            public mutating func next() async throws -> CLLocationUpdate? { await base.next() }
        }
        public typealias AsyncIterator = Iterator
        public func makeAsyncIterator() -> Iterator {
            let configuration = self.configuration
            let stream = AsyncStream<CLLocationUpdate>(bufferingPolicy: .bufferingNewest(1)) { continuation in
                let source = LocationSource(configuration, continuation)
                continuation.onTermination = { _ in source.stop() }
                source.start()
            }
            return Iterator(base: stream.makeAsyncIterator())
        }
    }

    public static func liveUpdates(_ configuration: LiveConfiguration = .default) -> Updates {
        Updates(configuration: configuration)
    }
}

/// One CLLocationManager per iteration, created and driven on the main thread (where its delegate is called).
private final class LocationSource: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private let configuration: CLLocationUpdate.LiveConfiguration
    private let continuation: AsyncStream<CLLocationUpdate>.Continuation
    private var manager: CLLocationManager?
    private var stopped = false

    init(_ configuration: CLLocationUpdate.LiveConfiguration, _ continuation: AsyncStream<CLLocationUpdate>.Continuation) {
        self.configuration = configuration
        self.continuation = continuation
    }

    func start() {
        DispatchQueue.main.async {
            guard !self.stopped else { return }
            let manager = CLLocationManager()
            self.manager = manager
            switch self.configuration {
            case .automotiveNavigation: manager.activityType = .automotiveNavigation
            case .otherNavigation: manager.activityType = .otherNavigation
            case .fitness: manager.activityType = .fitness
            case .airborne: manager.activityType = .airborne
            case .default: break
            }
            manager.delegate = self
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
            manager.startUpdatingLocation()
            self.send(manager, nil)
        }
    }

    func stop() {
        DispatchQueue.main.async {
            self.stopped = true
            self.manager?.stopUpdatingLocation()
            self.manager?.delegate = nil
            self.manager = nil
        }
    }

    private func send(_ manager: CLLocationManager, _ location: CLLocation?) {
        let status = manager.authorizationStatus
        continuation.yield(CLLocationUpdate(location: location, accuracyLimited: manager.accuracyAuthorization == .reducedAccuracy,
                                            authorizationDenied: status == .denied, authorizationDeniedGlobally: false,
                                            authorizationRestricted: status == .restricted,
                                            authorizationRequestInProgress: status == .notDetermined))
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        send(manager, locations.last)
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { send(manager, nil) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { send(manager, nil) }
}
