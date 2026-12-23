import Foundation

// Use a single namespaced preferences value. Reset must never remove other app data.
enum Store {
    static let key = "org.encore.tipkit.v1"
    static let lock = NSRecursiveLock()
    static var defaults = UserDefaults.standard
    static var interval: TimeInterval = 0
    static var testing = false
    static let changed = Notification.Name("org.encore.tipkit.changed")
    static func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
    static func read<T: Codable>(_ name: String, default fallback: T) -> T {
        locked {
            guard let data = defaults.dictionary(forKey: key)?[name] as? Data else { return fallback }
            return (try? JSONDecoder().decode(T.self, from: data)) ?? fallback
        }
    }
    static func update<T: Codable>(_ name: String, default fallback: T, _ mutate: (inout T) -> Void) {
        locked {
            var value = read(name, default: fallback)
            mutate(&value)
            guard let data = try? JSONEncoder().encode(value) else { return }
            var dictionary = defaults.dictionary(forKey: key) ?? [:]
            dictionary[name] = data
            defaults.set(dictionary, forKey: key)
        }
        notify()
    }
    static func notify() {
        DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: nil) }
    }
}

public enum Tips {
    public enum InvalidationReason: Hashable, Sendable { case actionPerformed, displayCountExceeded, displayDurationExceeded, tipClosed }
    public enum Status: Hashable, Sendable { case pending, available, invalidated(InvalidationReason) }
    public struct ConfigurationOption: Sendable {
        public struct DisplayFrequency: Sendable {
            let interval: TimeInterval
            public static var immediate: Self { Self(interval: 0) }
            public static var daily: Self { Self(interval: 86400) }
        }
        public struct DatastoreLocation: Sendable {
            let group: String?      // nil: the app's own preferences
            public static var applicationDefault: Self { Self(group: nil) }
            public static func groupContainer(identifier: String) throws -> Self {
                guard !identifier.isEmpty, FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil
                else { throw CocoaError(.fileReadNoPermission) }
                return Self(group: identifier)
            }
        }
        // Tips are not synced through iCloud here; the option is accepted.
        public struct CloudKitContainer: Sendable {
            public static func named(_ name: String) -> Self { Self() }
        }
        public static func cloudKitContainer(_ container: CloudKitContainer?) -> Self { Self() }
        fileprivate var frequency: DisplayFrequency?
        fileprivate var location: DatastoreLocation?
        public static func displayFrequency(_ value: DisplayFrequency) -> Self { Self(frequency: value) }
        public static func datastoreLocation(_ value: DatastoreLocation) -> Self { Self(location: value) }
    }
    public static func configure(_ options: [ConfigurationOption] = []) throws {
        var defaults = UserDefaults.standard
        var interval: TimeInterval = 0
        for option in options {
            if let name = option.location?.group {
                guard let group = UserDefaults(suiteName: name) else { throw CocoaError(.fileReadNoPermission) }
                defaults = group
            }
            if let frequency = option.frequency { interval = frequency.interval }
        }
        Store.locked {
            Store.defaults = defaults
            Store.interval = interval
        }
        Store.notify()
    }
    public static func resetDatastore() throws {
        Store.locked {
            Store.defaults.removeObject(forKey: Store.key)
            Store.testing = false
        }
        Store.notify()
    }
    public static func showAllTipsForTesting() {
        Store.locked { Store.testing = true }
        Store.notify()
    }
}
