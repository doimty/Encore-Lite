// Subset of the Swift 6.4 reflection runtime for complete iOS 16 metadata.
// See swift-6.4.2 MetadataLookup.cpp and ProtocolConformance.cpp.
#include "swift/ABI/Metadata.h"
#include "swift/Runtime/Metadata.h"
#include "swift/Runtime/Casting.h"

using namespace swift;

SWIFT_RUNTIME_STDLIB_SPI SWIFT_CC(swift)
bool swift::_swift_class_isSubclass(const Metadata *sub, const Metadata *base) {
  if (!sub || !base || !sub->isAnyClass() || !base->isAnyClass()) return false;
  return sub == base || swift_dynamicCastMetatype(sub, base) != nullptr;
}

SWIFT_RUNTIME_STDLIB_SPI SWIFT_CC(swift)
const Metadata *swift::_swift_instantiateCheckedGenericMetadata(
    const TypeContextDescriptor *type, const void *const *args, size_t count) {
  if (!type || !args || !count || !type->isGeneric()) return nullptr;
  const auto &header = type->getGenericContext()->getGenericContextHeader();
  // Do not call an accessor with missing conformance witnesses or shape
  // arguments. iOS 16 cannot validate those new signatures for us.
  if (header.NumParams != count || header.NumKeyArguments != count ||
      header.NumRequirements != 0 || !type->getAccessFunction()) return nullptr;
  auto params = type->getGenericParams();
  if (params.size() != count) return nullptr;
  for (size_t i = 0; i < count; ++i) {
    if (!args[i] || !params[i].hasKeyArgument() ||
        params[i].getKind() != GenericParamKind::Type) return nullptr;
  }
  return type->getAccessFunction()(MetadataState::Complete,
                                  llvm::ArrayRef<const void *>(args, count)).Value;
}
