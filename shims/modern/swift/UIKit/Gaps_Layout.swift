// Overlay gaps (docs/modern/overlay-gaps.md): UIView.LayoutRegion (iOS 26) on top of the iOS 16 layout guides.
//
// iOS 26 describes the areas of a view in which content should be laid out (safe area, layout margins, readable
// content, bars at an edge) as `LayoutRegion` values, optionally adapted to the rounded corners of the window.
// iOS 16 has the corresponding guides (`safeAreaLayoutGuide`, `layoutMarginsGuide`, `readableContentGuide`) but no
// corner adaptation, so `cornerAdaptation` is remembered (it takes part in equality) and otherwise ignored.
// A `bar(onEdge:extent:)` region is the strip of the given extent along the edge, inside the safe area.
import Foundation
import CoreGraphics
import ObjectiveC

extension UIView {
    public struct LayoutRegion: Hashable, Equatable {
        public enum AdaptivityAxis: Equatable {
            case horizontal
            case vertical
        }

        enum Kind: Hashable {
            case safeArea
            case margins
            case readableContent
            case bar(edge: UInt, extent: CGFloat)
        }

        var kind: Kind
        var cornerAdaptation: AdaptivityAxis?

        init(kind: Kind, cornerAdaptation: AdaptivityAxis? = nil) {
            self.kind = kind
            self.cornerAdaptation = cornerAdaptation
        }

        public static func safeArea(cornerAdaptation: AdaptivityAxis? = nil) -> LayoutRegion {
            LayoutRegion(kind: .safeArea, cornerAdaptation: cornerAdaptation)
        }

        public static func margins(cornerAdaptation: AdaptivityAxis? = nil) -> LayoutRegion {
            LayoutRegion(kind: .margins, cornerAdaptation: cornerAdaptation)
        }

        public static func readableContent(cornerAdaptation: AdaptivityAxis? = nil) -> LayoutRegion {
            LayoutRegion(kind: .readableContent, cornerAdaptation: cornerAdaptation)
        }

        public static func bar(onEdge edge: UIRectEdge, extent: CGFloat) -> LayoutRegion {
            LayoutRegion(kind: .bar(edge: edge.rawValue, extent: extent))
        }

        public static func == (a: LayoutRegion, b: LayoutRegion) -> Bool {
            a.kind == b.kind && a.cornerAdaptation == b.cornerAdaptation
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(kind)
            hasher.combine(cornerAdaptation)
        }
    }
}

extension UIView.LayoutRegion.AdaptivityAxis: Hashable {}

private let layoutRegionGuidesKey = controlsKey()

private final class LayoutRegionGuides {
    var guides: [UIView.LayoutRegion: UILayoutGuide] = [:]
}

extension UIView {
    public func layoutGuide(for region: UIView.LayoutRegion) -> UILayoutGuide {
        switch region.kind {
        case .safeArea:
            return safeAreaLayoutGuide
        case .margins:
            return layoutMarginsGuide
        case .readableContent:
            return readableContentGuide
        case .bar(let rawEdge, let extent):
            let store: LayoutRegionGuides
            if let existing = objc_getAssociatedObject(self, layoutRegionGuidesKey) as? LayoutRegionGuides {
                store = existing
            } else {
                store = LayoutRegionGuides()
                objc_setAssociatedObject(self, layoutRegionGuidesKey, store, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            if let guide = store.guides[region] { return guide }
            let guide = UILayoutGuide()
            guide.identifier = "UIViewLayoutRegionBar"
            addLayoutGuide(guide)
            let safe = safeAreaLayoutGuide
            let edge = UIRectEdge(rawValue: rawEdge)
            var constraints: [NSLayoutConstraint] = []
            if edge.contains(.top) || edge.contains(.bottom) {
                constraints += [guide.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
                                guide.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
                                edge.contains(.top) ? guide.topAnchor.constraint(equalTo: safe.topAnchor)
                                                    : guide.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
                                guide.heightAnchor.constraint(equalToConstant: extent)]
            } else {
                constraints += [guide.topAnchor.constraint(equalTo: safe.topAnchor),
                                guide.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
                                edge.contains(.left) ? guide.leftAnchor.constraint(equalTo: safe.leftAnchor)
                                                     : guide.rightAnchor.constraint(equalTo: safe.rightAnchor),
                                guide.widthAnchor.constraint(equalToConstant: extent)]
            }
            NSLayoutConstraint.activate(constraints)
            store.guides[region] = guide
            return guide
        }
    }

    public func edgeInsets(for region: UIView.LayoutRegion) -> UIEdgeInsets {
        switch region.kind {
        case .safeArea:
            return safeAreaInsets
        case .margins:
            return layoutMargins
        case .readableContent:
            let frame = readableContentGuide.layoutFrame
            return UIEdgeInsets(top: frame.minY - bounds.minY, left: frame.minX - bounds.minX,
                                bottom: bounds.maxY - frame.maxY, right: bounds.maxX - frame.maxX)
        case .bar(let rawEdge, let extent):
            let edge = UIRectEdge(rawValue: rawEdge)
            let safe = safeAreaInsets
            // The strip along the edge, inside the safe area, as insets from the view's bounds.
            var insets = safe
            if edge.contains(.top) { insets.bottom = bounds.height - safe.top - extent }
            else if edge.contains(.bottom) { insets.top = bounds.height - safe.bottom - extent }
            else if edge.contains(.left) { insets.right = bounds.width - safe.left - extent }
            else if edge.contains(.right) { insets.left = bounds.width - safe.right - extent }
            return insets
        }
    }

    public func directionalEdgeInsets(for region: UIView.LayoutRegion) -> NSDirectionalEdgeInsets {
        let insets = edgeInsets(for: region)
        let rightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        return NSDirectionalEdgeInsets(top: insets.top, leading: rightToLeft ? insets.right : insets.left,
                                       bottom: insets.bottom, trailing: rightToLeft ? insets.left : insets.right)
    }
}
