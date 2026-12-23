// Controls slice: text selection, slider track configuration, popover source item frame, zoom transition,
// text item menus and text formatting additions that iOS 16 does not have.
import Foundation
import CoreGraphics

// MARK: - Text selection

private func controlsSelectedRanges(_ input: any UITextInput) -> [NSRange] {
    guard let range = input.selectedTextRange else { return [] }
    let location = input.offset(from: input.beginningOfDocument, to: range.start)
    let length = input.offset(from: range.start, to: range.end)
    return [NSRange(location: location, length: length)]
}

private func controlsSetSelectedRanges(_ input: any UITextInput, _ ranges: [NSRange]) {
    guard let first = ranges.first,
          let start = input.position(from: input.beginningOfDocument, offset: first.location),
          let end = input.position(from: start, offset: first.length) else {
        input.selectedTextRange = nil
        return
    }
    input.selectedTextRange = input.textRange(from: start, to: end)
}

@available(iOS 26.0, macCatalyst 26.0, tvOS 26.0, *)
extension UITextView {
    // iOS 26 supports multiple ranges; iOS 16 has a single selection, which maps to the first range.
    public var selectedRanges: [NSRange] {
        get { controlsSelectedRanges(self) }
        set { controlsSetSelectedRanges(self, newValue) }
    }
}

extension UITextField {
    public var _selectedRanges: [NSRange] {
        get { controlsSelectedRanges(self) }
        set { controlsSetSelectedRanges(self, newValue) }
    }
}

// MARK: - UISlider.TrackConfiguration (iOS 26)

@available(iOS 26.0, macCatalyst 26.0, *)
extension UISlider {
    public struct TrackConfiguration: Hashable {
        public struct Tick: Hashable {
            public let position: Float
            public var title: String?
            public var image: UIImage?

            public init(position: Float, title: String? = nil, image: UIImage? = nil) {
                self.position = position
                self.title = title
                self.image = image
            }
        }

        public var allowsTickValuesOnly: Bool
        public var neutralValue: Float
        public var enabledRange: ClosedRange<Float>
        public let ticks: [UISlider.TrackConfiguration.Tick]

        public init(allowsTickValuesOnly: Bool = true, neutralValue: Float = 0, enabledRange: ClosedRange<Float> = 0...1, ticks: [UISlider.TrackConfiguration.Tick]) {
            self.allowsTickValuesOnly = allowsTickValuesOnly
            self.neutralValue = neutralValue
            self.enabledRange = enabledRange
            self.ticks = ticks
        }

        public init(allowsTickValuesOnly: Bool = true, neutralValue: Float = 0, enabledRange: ClosedRange<Float> = 0...1, numberOfTicks: Int) {
            let count = max(numberOfTicks, 0)
            let step: Float = count > 1 ? 1 / Float(count - 1) : 0
            self.init(allowsTickValuesOnly: allowsTickValuesOnly, neutralValue: neutralValue, enabledRange: enabledRange,
                      ticks: (0..<count).map { Tick(position: Float($0) * step) })
        }
    }
}

private let controlsTrackConfigurationKey = controlsKey()

@available(iOS 26.0, macCatalyst 26.0, *)
extension UISlider {
    // iOS 16 sliders have a continuous plain track; the configuration is stored for read-back.
    public var trackConfiguration: UISlider.TrackConfiguration? {
        get { controlsStoredValue(self, controlsTrackConfigurationKey) }
        set { controlsSetStoredValue(self, controlsTrackConfigurationKey, newValue) }
    }
}

// MARK: - UIPopoverPresentationControllerSourceItem

@available(iOS 17.0, *)
extension UIPopoverPresentationControllerSourceItem {
    // Frame of the source item in `referenceView` coordinates; nil when it has no view yet.
    public func frame(in referenceView: UIView) -> CGRect? {
        let object = self as AnyObject
        if let view = object as? UIView {
            return referenceView.convert(view.bounds, from: view)
        }
        if let item = object as? UIBarButtonItem,
           item.responds(to: NSSelectorFromString("view")),
           let view = item.value(forKey: "view") as? UIView {
            return referenceView.convert(view.bounds, from: view)
        }
        return nil
    }
}

// MARK: - UIViewController.Transition.zoom (iOS 18)

@available(iOS 18.0, macCatalyst 18.0, *)
extension UIViewController.Transition {
    // iOS 16 has no zoom transition; callers keep the standard presentation. The provider is remembered with
    // the transition object (Controls_Dynamic.m).
    public static func zoom(options: UIViewController.Transition.ZoomOptions? = nil, sourceViewProvider: @escaping (UIViewController.Transition.ZoomSourceViewProviderContext) -> UIView?) -> Self {
        let block: @convention(block) (UIViewController.Transition.ZoomSourceViewProviderContext) -> UIView? = sourceViewProvider
        let transition = EncoreMakeZoomTransition(self, options, block as AnyObject)!
        return unsafeDowncast(transition as AnyObject, to: self)
    }
}

// MARK: - UITextItem.MenuConfiguration (iOS 17)

@available(iOS 17.0, macCatalyst 17.0, *)
extension UITextItem.MenuConfiguration {
    public enum Preview {
        case `default`
        case view(UIView)
    }

    convenience public init(preview: UITextItem.MenuConfiguration.Preview? = .default, menu: UIMenu) {
        let objectiveCPreview: AnyObject?
        switch preview {
        case .some(.default): objectiveCPreview = EncoreMakeTextItemMenuPreview(nil) as AnyObject?
        case .some(.view(let view)): objectiveCPreview = EncoreMakeTextItemMenuPreview(view) as AnyObject?
        case .none: objectiveCPreview = nil
        }
        self.init(encoreWithPreview: objectiveCPreview, menu: menu)
    }
}

// MARK: - UITextFormattingViewController (iOS 18)

@available(iOS 18.0, *)
@available(macCatalyst, unavailable)
extension UITextFormattingViewController {
    public struct FormattingDescriptor {
        public var fonts: [UIFont]
        public var textColors: [UIColor]
        public var lineHeight: Double?
        public var underlinePresent: Bool
        public var strikethroughPresent: Bool
        public var textAlignments: Set<UITextFormattingViewController.TextAlignment>
        public var textLists: Set<UITextFormattingViewController.TextList>
        public var highlights: Set<UITextFormattingViewController.Highlight>
        public var formattingStyleKey: String?

        public init() {
            fonts = []
            textColors = []
            lineHeight = nil
            underlinePresent = false
            strikethroughPresent = false
            textAlignments = []
            textLists = []
            highlights = []
            formattingStyleKey = nil
        }

        public init(string: NSAttributedString, range: NSRange) {
            self.init()
            guard range.location != NSNotFound, NSMaxRange(range) <= string.length else { return }
            var fonts: [UIFont] = []
            var colors: [UIColor] = []
            var underline = false
            var strikethrough = false
            string.enumerateAttributes(in: range, options: []) { attributes, _, _ in
                if let font = attributes[.font] as? UIFont, !fonts.contains(font) { fonts.append(font) }
                if let color = attributes[.foregroundColor] as? UIColor, !colors.contains(color) { colors.append(color) }
                if let style = attributes[.underlineStyle] as? Int, style != 0 { underline = true }
                if let style = attributes[.strikethroughStyle] as? Int, style != 0 { strikethrough = true }
            }
            self.fonts = fonts
            self.textColors = colors
            self.underlinePresent = underline
            self.strikethroughPresent = strikethrough
        }

        public init(attributes: [NSAttributedString.Key: Any]) {
            self.init(string: NSAttributedString(string: " ", attributes: attributes), range: NSRange(location: 0, length: 1))
        }

        public init(string: some AttributedStringProtocol) {
            let attributed: AttributedString
            if let whole = string as? AttributedString { attributed = whole }
            else if let part = string as? AttributedSubstring { attributed = AttributedString(part) }
            else { attributed = AttributedString(String(string.characters)) }
            let converted = NSAttributedString(attributed)
            self.init(string: converted, range: NSRange(location: 0, length: converted.length))
        }

        public init(attributes: AttributeContainer) {
            self.init(string: AttributedString(" ", attributes: attributes))
        }
    }
}

private let controlsFormattingDescriptorKey = controlsKey()

@available(iOS 18.0, *)
@available(macCatalyst, unavailable)
extension UITextFormattingViewController {
    // The view controller class is iOS 18+; where it exists as a stand-in the descriptor is just remembered.
    public var formattingDescriptor: UITextFormattingViewController.FormattingDescriptor? {
        get { controlsStoredValue(self, controlsFormattingDescriptorKey) }
        set { controlsSetStoredValue(self, controlsFormattingDescriptorKey, newValue) }
    }
}

@available(iOS 18.0, *)
@available(macCatalyst, unavailable)
extension UITextFormattingViewController.Component {
    public static func component(_ componentKey: UITextFormattingViewController.ComponentKey, _ preferredSize: UITextFormattingViewController.ComponentSize) -> UITextFormattingViewController.Component {
        UITextFormattingViewController.Component(componentKey: componentKey, preferredSize: preferredSize)
    }
}
