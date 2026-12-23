#if ENCORE_MOBILE
import SwiftUI
import UIKit

// iOS 16 offers page snapping for full-width pages. For smaller targets
// preserve continuous scrolling and use the native fast stopping behavior.
public protocol ScrollTargetBehavior {}
public struct PagingScrollTargetBehavior: ScrollTargetBehavior {
    public init() {}
}
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {
    public struct LimitBehavior {
        let single: Bool
        public static var automatic: Self { Self(single: false) }
        public static var always: Self { Self(single: false) }
        public static var alwaysByOne: Self { Self(single: true) }
    }
    let limit: LimitBehavior
    public init(limitBehavior: LimitBehavior) { limit = limitBehavior }
}

private struct ScrollOptions: UIViewRepresentable {
    let paging: Bool?
    let flash: Bool
    final class Coordinator {
        weak var scroll: UIScrollView?
        var modified = false
        var originalPaging = false
        var originalRate: UIScrollView.DecelerationRate = .normal
        func restore() {
            guard modified else { return }
            modified = false
            scroll?.isPagingEnabled = originalPaging
            scroll?.decelerationRate = originalRate
            scroll = nil
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ScrollProbe {
        let probe = ScrollProbe()
        probe.isUserInteractionEnabled = false
        return probe
    }
    func updateUIView(_ view: ScrollProbe, context: Context) {
        let state = context.coordinator
        view.handle = { scroll in
            if state.scroll === scroll { return }
            if paging != nil { state.restore() }
            state.scroll = scroll
            if let paging {
                state.modified = true
                state.originalPaging = scroll.isPagingEnabled
                state.originalRate = scroll.decelerationRate
                if paging { scroll.isPagingEnabled = true }
                else { scroll.decelerationRate = .fast }
            }
            if flash { scroll.flashScrollIndicators() }
        }
        view.requestSample()
    }
    static func dismantleUIView(_ uiView: ScrollProbe, coordinator: Coordinator) {
        uiView.handle = nil
        coordinator.restore()
    }
}

extension View {
    @_silgen_name("$s7SwiftUI4ViewPAAE20scrollTargetBehavioryQrqd__AA06ScrolleF0Rd__lF")
    public func encoreScrollTarget<Behavior: ScrollTargetBehavior>(_ behavior: Behavior) -> some View {
        background(ScrollOptions(paging: behavior is PagingScrollTargetBehavior, flash: false))
    }
    @_silgen_name("$s7SwiftUI4ViewPAAE21scrollIndicatorsFlash8onAppearQrSb_tF")
    public func encoreFlash(onAppear: Bool) -> some View {
        background(ScrollOptions(paging: nil, flash: onAppear))
    }
    @_silgen_name("$s7SwiftUI4ViewPAAE21scrollIndicatorsFlash7triggerQrqd___tSQRd__lF")
    public func encoreFlashChange<Trigger: Equatable>(trigger: Trigger) -> some View {
        background(GeometryProbe(transform: { _ in trigger }, action: { _, _, scroll in scroll.flashScrollIndicators() }))
    }
    @_silgen_name("$s7SwiftUI4ViewPAAE14contentMargins_3forQr12CoreGraphics7CGFloatV_AA22ContentMarginPlacementVtF")
    public func encoreUniformMargin(_ length: CGFloat, for placement: ContentMarginPlacement) -> some View {
        padding(.all, placement.indicatorsOnly ? 0 : length)
    }
    @_silgen_name("$s7SwiftUI4ViewPAAE10onKeyPress_6phases6actionQrAA0E10EquivalentV_AA0eF0V6PhasesVAJ6ResultOAJctF")
    public func encoreKeyWithPhase(_ key: KeyEquivalent, phases: KeyPress.Phases,
                                   action: @escaping (KeyPress) -> KeyPress.Result) -> some View { self }
    @_silgen_name("$s7SwiftUI4ViewPAAE19hoverEffectDisabledyQrSbF")
    public func encoreHoverDisabled(_ disabled: Bool) -> some View { self }
    @_silgen_name("$s7SwiftUI4ViewPAAE20invalidatableContentyQrSbF")
    public func encoreInvalidatable(_ enabled: Bool) -> some View { self }
    @_silgen_name("$s7SwiftUI4ViewPAAE19simultaneousGesture_4name9isEnabledQrqd___SSSbtAA0E0Rd__lF")
    public func encoreNamedGesture<G: Gesture>(_ gesture: G, name: String, isEnabled: Bool) -> some View {
        simultaneousGesture(gesture, including: isEnabled ? .all : .subviews)
    }
    @_silgen_name("$s7SwiftUI4ViewPAAE19typesettingLanguage_9isEnabledQr10Foundation6LocaleV0E0V_SbtF")
    public func encoreTypeset(_ language: Locale.Language, isEnabled: Bool) -> some View { self }
}
#endif
