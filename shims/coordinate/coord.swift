import SwiftUI

public protocol CoordinateSpaceProtocol {
  var coordinateSpace: CoordinateSpace { get }
}

public struct LocalCoordinateSpace: CoordinateSpaceProtocol {
  public init() {}
  public var coordinateSpace: CoordinateSpace { return .local }
}

public struct GlobalCoordinateSpace: CoordinateSpaceProtocol {
  public init() {}
  public var coordinateSpace: CoordinateSpace { return .global }
}

public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable {
  @usableFromInline var _name: AnyHashable
  @usableFromInline init(_ name: AnyHashable) { self._name = name }
  public var coordinateSpace: CoordinateSpace { return .named(_name) }
  public static func == (a: NamedCoordinateSpace, b: NamedCoordinateSpace) -> Bool {
    return a._name == b._name
  }
}

extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace {
  public static var local: LocalCoordinateSpace { return LocalCoordinateSpace() }
}

extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace {
  public static var global: GlobalCoordinateSpace { return GlobalCoordinateSpace() }
}

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
  public static func named<H: Hashable>(_ name: H) -> NamedCoordinateSpace {
    return NamedCoordinateSpace(AnyHashable(name))
  }
  public static var scrollView: NamedCoordinateSpace {
    return NamedCoordinateSpace(AnyHashable("SwiftUI.ScrollView"))
  }
  public static func scrollView(axis: Axis) -> NamedCoordinateSpace {
    switch axis {
    case .horizontal: return NamedCoordinateSpace(AnyHashable("SwiftUI.ScrollView.horizontal"))
    case .vertical: return NamedCoordinateSpace(AnyHashable("SwiftUI.ScrollView.vertical"))
    }
  }
}

extension GeometryProxy {
  @_silgen_name("$s7SwiftUI13GeometryProxyV6bounds2ofSo6CGRectVSgAA20NamedCoordinateSpaceV_tF")
  public func _enc_bounds(of coordinateSpace: NamedCoordinateSpace) -> CGRect? {
    return self.frame(in: coordinateSpace.coordinateSpace)
  }
  @_silgen_name("$s7SwiftUI13GeometryProxyV5frame2inSo6CGRectVx_tAA23CoordinateSpaceProtocolRzlF")
  public func _enc_frame<C: CoordinateSpaceProtocol>(in coordinateSpace: C) -> CGRect {
    return self.frame(in: coordinateSpace.coordinateSpace)
  }
}

extension View {
  @_silgen_name("$s7SwiftUI4ViewPAAE15coordinateSpaceyQrAA015NamedCoordinateE0VF")
  public func _enc_coordinateSpace(_ name: NamedCoordinateSpace) -> some View {
    return coordinateSpace(name: name._name)
  }
}
