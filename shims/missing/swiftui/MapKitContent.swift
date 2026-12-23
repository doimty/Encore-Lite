// iOS 17's content-builder Map on iOS 16. iOS 16's Map<Content> is only a wrapper whose body is its Content,
// so the new initializer produces a MapContentView that draws an MKMapView with the markers.
//
// Module _MapKit_SwiftUI (module-abi-name).
import MapKit
import SwiftUI

public struct EncoreMarker {
    let title: String?
    let coordinate: CLLocationCoordinate2D
}

public protocol MapContent {
    var _encoreMarkers: [EncoreMarker] { get }
}

extension MapContent {
    public var _encoreMarkers: [EncoreMarker] { [] }
}

extension Never: MapContent {}

@available(iOS 17.0, *)
public struct Marker<Label: View>: MapContent {
    let title: String?
    let coordinate: CLLocationCoordinate2D

    public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D) where Label == Text {
        let key = Mirror(reflecting: titleKey).children.first { $0.label == "key" }?.value as? String
        title = key.map { NSLocalizedString($0, comment: "") }
        self.coordinate = coordinate
    }

    public var _encoreMarkers: [EncoreMarker] { [EncoreMarker(title: title, coordinate: coordinate)] }
}

@available(iOS 17.0, *)
public struct MapCameraPosition {
    let region: MKCoordinateRegion?
    public static func region(_ region: MKCoordinateRegion) -> MapCameraPosition { MapCameraPosition(region: region) }
}

// Apps can only pass nil: none of its initializers exist here.
@available(iOS 17.0, *)
public struct MapCameraBounds {}

private struct EncoreMapView: UIViewRepresentable {
    let region: MKCoordinateRegion?
    let markers: [EncoreMarker]
    let pans: Bool
    let zooms: Bool

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.addAnnotations(markers.map(annotation))
        // Only the initial position: the user's later camera is theirs.
        if let region, CLLocationCoordinate2DIsValid(region.center) {
            map.setRegion(map.regionThatFits(region), animated: false)
        } else {
            map.showAnnotations(map.annotations, animated: false)
        }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.isScrollEnabled = pans
        map.isZoomEnabled = zooms
        let old = map.annotations.compactMap { $0 as? MKPointAnnotation }
        let same = old.count == markers.count && markers.allSatisfy { marker in
            old.contains {
                $0.title == marker.title && $0.coordinate.latitude == marker.coordinate.latitude
                    && $0.coordinate.longitude == marker.coordinate.longitude
            }
        }
        if !same {
            map.removeAnnotations(old)
            map.addAnnotations(markers.map(annotation))
        }
    }

    private func annotation(_ marker: EncoreMarker) -> MKPointAnnotation {
        let point = MKPointAnnotation()
        point.title = marker.title
        point.coordinate = marker.coordinate
        return point
    }
}

@available(iOS 17.0, *)
public struct MapContentView<SelectionValue: Hashable, Content: MapContent>: View {
    let region: MKCoordinateRegion?
    let pans: Bool
    let zooms: Bool
    let content: Content

    public var body: some View {
        EncoreMapView(region: region, markers: content._encoreMarkers, pans: pans, zooms: zooms)
    }
}

// Map.init(initialPosition:bounds:interactionModes:scope:content:). The result buffer is a Map, whose only
// stored property is its Content, so returning the Content initializes it. Initializer arguments are owned.
@available(iOS 17.0, *)
@_silgen_name("$s15_MapKit_SwiftUI0A0V15initialPosition6bounds16interactionModes5scope7contentACyAA0A11ContentViewVys5NeverOqd__GGAA0a6CameraF0V_AA0aO6BoundsVSgAA0a11InteractionI0V0cD09NamespaceV2IDVSgqd__yXEtcAMRszAA0aL0Rd__lufC")
public func encoreContentMap<C: MapContent>(_ position: __owned MapCameraPosition, _ bounds: __owned MapCameraBounds?,
                                            _ modes: __owned _MapKit_SwiftUI::MapInteractionModes,
                                            _ scope: __owned Namespace.ID?, _ content: () -> C) -> MapContentView<Never, C> {
    MapContentView(region: position.region, pans: modes.contains(.pan), zooms: modes.contains(.zoom), content: content())
}
