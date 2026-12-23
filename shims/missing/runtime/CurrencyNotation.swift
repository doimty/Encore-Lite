// Decimal.FormatStyle.Currency.notation(_:) (iOS 18).
//
// Stub: iOS 16's Currency style has nowhere to store a notation (its layout belongs to Foundation), so the
// style is returned unchanged. `.automatic` is exact; `.compactName` formats the full amount.
import Foundation

extension Decimal.FormatStyle.Currency {
  @_silgen_name("$sSo9NSDecimala10FoundationE11FormatStyleV8CurrencyV8notationyAgC06NumbercD13ConfigurationO8NotationVF")
  public func _encoreNotation(_ notation: NumberFormatStyleConfiguration.Notation) -> Decimal.FormatStyle.Currency {
    self
  }
}
