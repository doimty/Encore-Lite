import UIKit
import DeveloperToolsSupport

extension UIColor {
  @_silgen_name("$sSo7UIColorC5UIKitE8resourceAB21DeveloperToolsSupport13ColorResourceV_tcfC")
  public convenience init(encoreResource resource: DeveloperToolsSupport.ColorResource) {
    if let c = UIColor(named: resource.name, in: resource.bundle, compatibleWith: nil) {
      self.init(cgColor: c.cgColor)
    } else {
      self.init(cgColor: UIColor.clear.cgColor)
    }
  }
}

extension UIImage {
  @_silgen_name("$sSo7UIImageC5UIKitE8resourceAB21DeveloperToolsSupport13ImageResourceV_tcfC")
  public convenience init(encoreResource resource: DeveloperToolsSupport.ImageResource) {
    if let image = localSymbol(resource), let cg = image.cgImage {
      self.init(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
      return
    }
    diagnoseAsset(resource, "uikit")
    if let image = UIImage(named: resource.name, in: resource.bundle, compatibleWith: nil), let cg = image.cgImage {
      self.init(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    } else {
      self.init()
    }
  }
}
