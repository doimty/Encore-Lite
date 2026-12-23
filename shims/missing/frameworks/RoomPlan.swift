// iOS 17 additions to RoomPlan. iOS 16 has RoomPlan itself, but none of the
// multi-room or floor APIs, and a device without LiDAR cannot scan at all:
// everything here is empty or reports an unsupported device.
// Built with -module-abi-name RoomPlan.
import ARKit
import Foundation
// Weak and unlinked: only apps that link RoomPlan themselves use these.
@_weakLinked import RoomPlan
import UIKit

extension CapturedRoom {
    // Older captures carry no floor surfaces.
    public var floors: [CapturedRoom.Surface] {
        @_silgen_name("$s8RoomPlan08CapturedA0V6floorsSayAC7SurfaceVGvg")
        get { [] }
    }

    // CapturedRoom.ModelProvider. The SDK already has that name, so RoomPlan.s
    // aliases Apple's metadata accessor to this type's.
    public struct EncoreModelProvider {
        public private(set) var modelFileURLs: [URL] = []
        public init() {}
    }
}

public struct CapturedStructure: Codable, Sendable {
    public init(from decoder: any Decoder) throws {
        throw DecodingError.dataCorrupted(.init(
            codingPath: decoder.codingPath,
            debugDescription: "Captured structures are not supported on this system."))
    }

    public func encode(to encoder: any Encoder) throws {
        throw StructureBuilder.BuildError.deviceNotSupported
    }

    @_silgen_name("$s8RoomPlan17CapturedStructureV6export2to11metadataURL13modelProvider0E7Optionsy10Foundation0H0V_AKSgAA0cA0V05ModelJ0VSgAN09USDExportK0VtKF")
    public func export(to url: URL, metadataURL: URL? = nil,
                       modelProvider: CapturedRoom.EncoreModelProvider? = nil,
                       exportOptions: CapturedRoom.USDExportOptions = .mesh) throws {
        throw StructureBuilder.BuildError.deviceNotSupported
    }
}

public class StructureBuilder {
    public enum BuildError: LocalizedError, Equatable, Hashable {
        case insufficientInput
        case invalidInput
        case invalidRoomLocation
        case exceedSceneSizeLimit
        case deviceNotSupported
        case internalError
        public var errorDescription: String? { "This device does not support merging captured rooms." }
    }

    public init(options: RoomBuilder.ConfigurationOptions) {}

    public func capturedStructure(from rooms: [CapturedRoom]) async throws -> CapturedStructure {
        throw BuildError.deviceNotSupported
    }
}

extension RoomCaptureSession {
    // Apple's dispatch thunk name; an extension cannot add a vtable entry.
    @_silgen_name("$s8RoomPlan0A14CaptureSessionC4stop14pauseARSessionySb_tFTj")
    public func encoreStop(pauseARSession: Bool) {
        stop()
        if pauseARSession { arSession.pause() }
    }
}
