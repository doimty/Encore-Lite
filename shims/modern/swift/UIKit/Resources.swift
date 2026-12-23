import UIKit
import DeveloperToolsSupport

// UIKit's asset-catalog resource initializers (iOS 17). The resource types come from the relinked iOS 27
// DeveloperToolsSupport, whose public surface exposes `name` but keeps the bundle inside a private
// `reference` enum; the bundle is read from the value's reflection metadata.
private func resourceBundle(_ value: Any, depth: Int = 0) -> Bundle? {
  if let bundle = value as? Bundle { return bundle }
  guard depth < 4 else { return nil }
  for child in Mirror(reflecting: value).children {
    if let bundle = resourceBundle(child.value, depth: depth + 1) { return bundle }
  }
  return nil
}

extension UIColor {
  @_silgen_name("$sSo7UIColorC5UIKitE8resourceAB21DeveloperToolsSupport13ColorResourceV_tcfC")
  public convenience init(encoreResource resource: DeveloperToolsSupport.ColorResource) {
    let bundle = resourceBundle(resource) ?? .main
    if UIColor(named: resource.name, in: bundle, compatibleWith: nil) != nil {
      self.init(named: resource.name, in: bundle, compatibleWith: nil)!
    } else {
      self.init(white: 0, alpha: 0)
    }
  }
}

extension UIImage {
  @_silgen_name("$sSo7UIImageC5UIKitE8resourceAB21DeveloperToolsSupport13ImageResourceV_tcfC")
  public convenience init(encoreResource resource: DeveloperToolsSupport.ImageResource) {
    let bundle = resourceBundle(resource) ?? .main
    if UIImage(named: resource.name, in: bundle, compatibleWith: nil) != nil {
      self.init(named: resource.name, in: bundle, compatibleWith: nil)!
    } else {
      self.init()
    }
  }
}
