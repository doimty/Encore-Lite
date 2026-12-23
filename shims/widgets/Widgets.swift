import WidgetKit

extension WidgetCenter {
    @_silgen_name("$s9WidgetKit0A6CenterC21currentConfigurationsSayAA0A4InfoVGyYaKFTj")
    public func encoreConfigurations() async throws -> [WidgetInfo] {
        try await withCheckedThrowingContinuation { continuation in
            getCurrentConfigurations { result in
                switch result {
                case .success(let info): continuation.resume(returning: info)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }
    }
}
