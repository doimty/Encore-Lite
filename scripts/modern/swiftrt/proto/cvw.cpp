// swift_cvw_* (value witnesses driven by layout strings, Swift 6.x).
//  * BytecodeLayouts.cpp (swift-6.4.2 stdlib/public/runtime) is compiled unmodified, outside the stdlib build:
//    it provides swift_cvw_destroy/initWithCopy/assignWithCopy/assignWithTake/initializeBufferWithCopyOfBuffer/
//    instantiateLayoutString and the enum helpers.
//  * swift_cvw_allocateGenericValueMetadataWithLayoutString: see packs.cpp.
//  * swift_cvw_initStructMetadataWithLayoutString and swift_cvw_initEnumMetadataMultiPayloadWithLayoutString
//    are ports of Metadata.cpp (swift_cvw_initStructMetadataWithLayoutStringImpl, _swift_refCountBytesForMetatype,
//    _swift_addRefCountStringForMetatype, installCommonValueWitnesses) and Enum.cpp
//    (swift_cvw_initEnumMetadataMultiPayloadWithLayoutStringImpl) from swift-6.4.2. Bodies are Apple's;
//    the differences are listed under "Local replacements" below.
//  * swift::getResilientImmediateMembersOffset is internal to libswiftCore (not exported on iOS 16); the
//    cached-bounds path is reproduced, the uncached path asks the class for its metadata first.
#include "Private.h"
#include "BytecodeLayouts.h"
#include "swift/ABI/Enum.h"
#include "swift/ABI/Metadata.h"
#include "swift/Runtime/Enum.h"
#include "swift/Runtime/HeapObject.h"
#include "swift/Runtime/Metadata.h"
#include <algorithm>
#include <climits>
#include <cstdlib>
#include <cstring>
#include <new>

using namespace swift;

// swift_cvw_allocateGenericValueMetadataWithLayoutString lives in packs.cpp: it must allocate the 5.9+ metadata
// header (layout-string slot), which iOS 16's swift_allocateGenericValueMetadata lacks.

int32_t swift::getResilientImmediateMembersOffset(const ClassDescriptor *description) {
  auto &storedBounds = *description->ResilientMetadataBounds.get();
  ptrdiff_t result;
  if (storedBounds.tryGetImmediateMembersOffset(result))
    return result / sizeof(void *);
  // Not computed yet: realize the class (its metadata accessor fills the bounds), then read them.
  if (!description->isGeneric())
    (void)description->getAccessFunction()(MetadataState::Abstract);
  if (storedBounds.tryGetImmediateMembersOffset(result))
    return result / sizeof(void *);
  __builtin_trap();
}

// ---------------------------------------------------------------------------------------------------------
// Local replacements for libswiftCore-internal helpers (iOS 16's libswiftCore does not export them).
//  * MetadataAllocator(LayoutStringTag) / allocateMetadata: plain malloc. Metadata is immortal in the real
//    runtime as well (never freed), so the only difference is that the allocations are not tagged for leaks(1).
//  * _swift_pod_copy/_swift_pod_destroy/_swift_pod_{direct,indirect}_initializeBufferWithCopyOfBuffer: copied.
//  * VALUE_WITNESS_SYM(Bi8_) ... (the builtin integer value witness tables) are exported by iOS 16 libswiftCore
//    and bind there.
// ---------------------------------------------------------------------------------------------------------

namespace {
void *encoreAllocMetadata(size_t size, size_t align) {
  void *p = nullptr;
  if (align < sizeof(void *)) align = sizeof(void *);
  if (posix_memalign(&p, align, size ? size : 1) != 0) __builtin_trap();
  memset(p, 0, size);
  return p;
}

uint8_t *encoreAllocLayoutString(size_t size) {
  return (uint8_t *)encoreAllocMetadata(llvm::alignTo(size, sizeof(void *)), alignof(uint64_t));
}

OpaqueValue *encoreIndirectInitBufferWithCopy(ValueBuffer *dest, ValueBuffer *src, const Metadata *self) {
  auto wtable = self->getValueWitnesses();
  auto *srcReference = *reinterpret_cast<HeapObject **>(src);
  *reinterpret_cast<HeapObject **>(dest) = srcReference;
  swift_retain(srcReference);
  unsigned alignMask = wtable->getAlignmentMask();
  unsigned byteOffset = (sizeof(HeapObject) + alignMask) & ~alignMask;
  auto *bytePtr = reinterpret_cast<char *>(srcReference);
  return reinterpret_cast<OpaqueValue *>(bytePtr + byteOffset);
}

void encorePodDestroy(OpaqueValue *object, const Metadata *self) {}

OpaqueValue *encorePodCopy(OpaqueValue *dest, OpaqueValue *src, const Metadata *self) {
  memcpy(dest, src, self->getValueWitnesses()->size);
  return dest;
}

OpaqueValue *encoreDirectInitBufferWithCopy(ValueBuffer *dest, ValueBuffer *src, const Metadata *self) {
  return encorePodCopy(reinterpret_cast<OpaqueValue *>(dest), reinterpret_cast<OpaqueValue *>(src), self);
}

constexpr uint64_t sizeWithAlignmentMask(uint64_t size, uint64_t alignmentMask, uint64_t hasExtraInhabitants) {
  return (hasExtraInhabitants << 48) | (size << 16) | alignmentMask;
}

constexpr TypeLayout getInitialLayoutForValueType() {
  return {0, 0, ValueWitnessFlags().withAlignment(1).withPOD(true), 0};
}

// Metadata.cpp: performBasicLayout (verbatim).
template <typename ElementType, typename GetLayoutFn, typename SetOffsetFn>
void performBasicLayout(TypeLayout &layout, ElementType *elements, size_t numElements,
                        GetLayoutFn &&getLayout, SetOffsetFn &&setOffset) {
  size_t size = layout.size;
  size_t alignMask = layout.flags.getAlignmentMask();
  bool isPOD = layout.flags.isPOD();
  bool isCopyable = layout.flags.isCopyable();
  bool isBitwiseTakable = layout.flags.isBitwiseTakable();
  bool isBitwiseBorrowable = layout.flags.isBitwiseBorrowable();
  bool isAddressableForDependencies = layout.flags.isAddressableForDependencies();
  for (unsigned i = 0; i != numElements; ++i) {
    auto &elt = elements[i];
    const TypeLayout *eltLayout = getLayout(i, elt);
    size = roundUpToAlignMask(size, eltLayout->flags.getAlignmentMask());
    setOffset(i, elt, size);
    size += eltLayout->size;
    alignMask = std::max(alignMask, eltLayout->flags.getAlignmentMask());
    if (!eltLayout->flags.isPOD()) isPOD = false;
    if (!eltLayout->flags.isCopyable()) isCopyable = false;
    if (!eltLayout->flags.isBitwiseTakable()) isBitwiseTakable = false;
    if (!eltLayout->flags.isBitwiseBorrowable()) isBitwiseBorrowable = false;
    if (eltLayout->flags.isAddressableForDependencies()) isAddressableForDependencies = true;
  }
  bool isInline = ValueWitnessTable::isValueInline(isBitwiseTakable, size, alignMask + 1);

  layout.size = size;
  layout.flags = ValueWitnessFlags()
                     .withAlignmentMask(alignMask)
                     .withPOD(isPOD)
                     .withCopyable(isCopyable)
                     .withBitwiseTakable(isBitwiseTakable)
                     .withBitwiseBorrowable(isBitwiseBorrowable)
                     .withAddressableForDependencies(isAddressableForDependencies)
                     .withInlineStorage(isInline);
  layout.extraInhabitantCount = 0;
  layout.stride = std::max(size_t(1), roundUpToAlignMask(size, alignMask));
}

// Metadata.cpp: getMutableVWTableForInit(StructMetadata *, ...) and Enum.cpp: getMutableVWTableForInit(EnumMetadata *, ...).
ValueWitnessTable *getMutableVWTableForInit(StructMetadata *self, StructLayoutFlags flags) {
  auto oldTable = self->getValueWitnesses();
  if (isValueWitnessTableMutable(flags)) return const_cast<ValueWitnessTable *>(oldTable);
  void *memory = encoreAllocMetadata(sizeof(ValueWitnessTable), alignof(ValueWitnessTable));
  auto newTable = ::new (memory) ValueWitnessTable(*oldTable);
  self->setValueWitnesses(newTable);
  return newTable;
}

EnumValueWitnessTable *getMutableVWTableForInit(EnumMetadata *self, EnumLayoutFlags flags) {
  auto oldTable = static_cast<const EnumValueWitnessTable *>(self->getValueWitnesses());
  if (isValueWitnessTableMutable(flags)) return const_cast<EnumValueWitnessTable *>(oldTable);
  void *memory = encoreAllocMetadata(sizeof(EnumValueWitnessTable), alignof(EnumValueWitnessTable));
  auto newTable = ::new (memory) EnumValueWitnessTable(*oldTable);
  self->setValueWitnesses(newTable);
  return newTable;
}
} // namespace

// Metadata.cpp: installCommonValueWitnesses (verbatim modulo the pod helpers above).
void swift::installCommonValueWitnesses(const TypeLayout &layout, ValueWitnessTable *vwtable) {
  auto flags = layout.flags;
  if (flags.isPOD()) {
    const ValueWitnessTable *commonVWT;
    bool hasExtraInhabitants = layout.hasExtraInhabitants();
    switch (sizeWithAlignmentMask(layout.size, flags.getAlignmentMask(), hasExtraInhabitants)) {
    default:
      if (flags.isInlineStorage()) {
        vwtable->initializeBufferWithCopyOfBuffer = encoreDirectInitBufferWithCopy;
      } else {
        vwtable->initializeBufferWithCopyOfBuffer = encoreIndirectInitBufferWithCopy;
      }
      vwtable->destroy = encorePodDestroy;
      vwtable->initializeWithCopy = encorePodCopy;
      vwtable->initializeWithTake = encorePodCopy;
      vwtable->assignWithCopy = encorePodCopy;
      vwtable->assignWithTake = encorePodCopy;
      return;
    case sizeWithAlignmentMask(1, 0, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi8_);
      break;
    case sizeWithAlignmentMask(2, 1, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi16_);
      break;
    case sizeWithAlignmentMask(4, 3, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi32_);
      break;
    case sizeWithAlignmentMask(8, 7, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi64_);
      break;
    case sizeWithAlignmentMask(16, 15, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi128_);
      break;
    case sizeWithAlignmentMask(32, 31, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi256_);
      break;
    case sizeWithAlignmentMask(64, 63, 0):
      commonVWT = &VALUE_WITNESS_SYM(Bi512_);
      break;
    }

#define WANT_ONLY_REQUIRED_VALUE_WITNESSES
#define VALUE_WITNESS(LOWER_ID, UPPER_ID) vwtable->LOWER_ID = commonVWT->LOWER_ID;
#define DATA_VALUE_WITNESS(LOWER_ID, UPPER_ID, TYPE)
#include "swift/ABI/ValueWitness.def"
    return;
  }

  if (flags.isBitwiseTakable()) {
    vwtable->initializeWithTake = encorePodCopy;
    return;
  }
}

// Metadata.cpp: _swift_refCountBytesForMetatype (verbatim).
size_t swift::_swift_refCountBytesForMetatype(const Metadata *type) {
  auto *vwt = type->getValueWitnesses();
  if (type->vw_size() == 0 || vwt->isPOD()) {
    return 0;
  } else if (auto *tuple = dyn_cast<TupleTypeMetadata>(type)) {
    size_t res = 0;
    for (InProcess::StoredSize i = 0; i < tuple->NumElements; i++) {
      res += _swift_refCountBytesForMetatype(tuple->getElement(i).Type);
    }
    return res;
  } else if (vwt == &VALUE_WITNESS_SYM(Bo) || vwt == &VALUE_WITNESS_SYM(BO) || vwt == &VALUE_WITNESS_SYM(Bb)) {
    return sizeof(uint64_t);
  } else if (auto *cls = type->getClassObject()) {
    if (cls->isTypeMetadata()) {
      goto metadata;
    }
    return sizeof(uint64_t);
  } else if (type->hasLayoutString()) {
    size_t offset = sizeof(uint64_t);
    return LayoutStringReader{type->getLayoutString(), offset}.readBytes<size_t>();
  } else if (type->isAnyExistentialType()) {
    return sizeof(uint64_t);
  } else {
  metadata:
    return sizeof(uint64_t) + sizeof(uintptr_t);
  }
}

// Metadata.cpp: _swift_addRefCountStringForMetatype (verbatim).
void swift::_swift_addRefCountStringForMetatype(LayoutStringWriter &writer, LayoutStringFlags &flags,
                                                const Metadata *fieldType, size_t &fullOffset,
                                                size_t &previousFieldOffset) {
  size_t unalignedOffset = fullOffset;
  fullOffset = roundUpToAlignMask(fullOffset, fieldType->vw_alignment() - 1);
  size_t offset = fullOffset - unalignedOffset + previousFieldOffset;
  auto *vwt = fieldType->getValueWitnesses();
  if (fieldType->vw_size() == 0) {
    return;
  } else if (vwt->isPOD()) {
    previousFieldOffset = offset + fieldType->vw_size();
    fullOffset += fieldType->vw_size();
  } else if (auto *tuple = dyn_cast<TupleTypeMetadata>(fieldType)) {
    previousFieldOffset = offset;
    for (InProcess::StoredSize i = 0; i < tuple->NumElements; i++) {
      _swift_addRefCountStringForMetatype(writer, flags, tuple->getElement(i).Type, fullOffset,
                                          previousFieldOffset);
    }
  } else if (vwt == &VALUE_WITNESS_SYM(Bo)) {
    auto tag = RefCountingKind::NativeStrong;
    writer.writeBytes(((uint64_t)tag << 56) | offset);
    previousFieldOffset = 0;
    fullOffset += fieldType->vw_size();
  } else if (vwt == &VALUE_WITNESS_SYM(BO)) {
#if SWIFT_OBJC_INTEROP
    auto tag = RefCountingKind::ObjC;
#else
    auto tag = RefCountingKind::Unknown;
#endif
    writer.writeBytes(((uint64_t)tag << 56) | offset);
    previousFieldOffset = 0;
    fullOffset += fieldType->vw_size();
  } else if (vwt == &VALUE_WITNESS_SYM(Bb)) {
    auto tag = RefCountingKind::Bridge;
    writer.writeBytes(((uint64_t)tag << 56) | offset);
    previousFieldOffset = 0;
    fullOffset += fieldType->vw_size();
  } else if (auto *cls = fieldType->getClassObject()) {
    RefCountingKind tag;
    if (!cls->isTypeMetadata()) {
#if SWIFT_OBJC_INTEROP
      tag = RefCountingKind::ObjC;
#else
      tag = RefCountingKind::Unknown;
#endif
    } else {
      goto metadata;
    }

    writer.writeBytes(((uint64_t)tag << 56) | offset);
    previousFieldOffset = 0;
    fullOffset += fieldType->vw_size();
  } else if (fieldType->hasLayoutString()) {
    LayoutStringReader reader{fieldType->getLayoutString(), 0};
    const auto fieldFlags = reader.readBytes<LayoutStringFlags>();
    const auto fieldRefCountBytes = reader.readBytes<size_t>();
    if (fieldRefCountBytes > 0) {
      flags |= fieldFlags;
      memcpy(writer.layoutStr + writer.offset, reader.layoutStr + layoutStringHeaderSize, fieldRefCountBytes);

      if (fieldFlags & LayoutStringFlags::HasRelativePointers) {
        swift_cvw_resolve_resilientAccessors(writer.layoutStr, writer.offset,
                                             reader.layoutStr + layoutStringHeaderSize, fieldType);
      }

      if (offset) {
        LayoutStringReader tagReader{writer.layoutStr, writer.offset};
        auto writerOffsetCopy = writer.offset;
        auto firstTagAndOffset = tagReader.readBytes<uint64_t>();
        firstTagAndOffset += offset;
        writer.writeBytes(firstTagAndOffset);
        writer.offset = writerOffsetCopy;
      }

      reader.offset = layoutStringHeaderSize + fieldRefCountBytes;
      previousFieldOffset = reader.readBytes<uint64_t>();
      writer.skip(fieldRefCountBytes);
    } else {
      previousFieldOffset += fieldType->vw_size();
    }
    fullOffset += fieldType->vw_size();
  } else if (fieldType->isAnyExistentialType()) {
    auto *existential = dyn_cast<ExistentialTypeMetadata>(fieldType);
    assert(existential);
    auto tag = existential->isClassBounded() ? RefCountingKind::Unknown : RefCountingKind::Existential;
    writer.writeBytes(((uint64_t)tag << 56) | offset);
    previousFieldOffset = fieldType->vw_size() - (existential->isClassBounded()
                                                      ? sizeof(uintptr_t)
                                                      : (NumWords_ValueBuffer * sizeof(uintptr_t)));
    fullOffset += fieldType->vw_size();
  } else {
  metadata:
    writer.writeBytes(((uint64_t)RefCountingKind::Metatype << 56) | offset);
    writer.writeBytes(fieldType);
    previousFieldOffset = 0;
    fullOffset += fieldType->vw_size();
  }
}

// Metadata.cpp: swift_cvw_initStructMetadataWithLayoutStringImpl (verbatim modulo the allocator).
extern "C" SWIFT_RUNTIME_EXPORT_ATTRIBUTE
void swift_cvw_initStructMetadataWithLayoutString(StructMetadata *structType, StructLayoutFlags layoutFlags,
                                                  size_t numFields, const uint8_t *const *fieldTypes,
                                                  const uint8_t *fieldTags, uint32_t *fieldOffsets) {
  assert(structType->hasLayoutString());

  auto layout = getInitialLayoutForValueType();
  performBasicLayout(
      layout, fieldTypes, numFields,
      [&](size_t i, const uint8_t *fieldType) {
        if (fieldTags[i]) {
          return (const TypeLayout *)fieldType;
        }
        return ((const Metadata *)fieldType)->getTypeLayout();
      },
      [&](size_t i, const uint8_t *fieldType, uint32_t offset) { assignUnlessEqual(fieldOffsets[i], offset); });

  // If the struct is always noncopyable, we must honor that.
  if (layout.flags.isCopyable() &&
      structType->getDescription()->isUnconditionallySuppressing(InvertibleProtocolKind::Copyable))
    layout.flags = layout.flags.withCopyable(false);

  // We have extra inhabitants if any element does. Use the field with the most.
  unsigned extraInhabitantCount = 0;
  // Compute total combined size of the layout string
  size_t refCountBytes = 0;
  for (unsigned i = 0; i < numFields; ++i) {
    auto fieldTag = fieldTags[i];
    if (fieldTag) {
      if (fieldTag <= 0x4) {
        refCountBytes += sizeof(uint64_t);
      }

      const TypeLayout *fieldType = (const TypeLayout *)fieldTypes[i];
      unsigned fieldExtraInhabitantCount = fieldType->getNumExtraInhabitants();
      if (fieldExtraInhabitantCount > extraInhabitantCount) {
        extraInhabitantCount = fieldExtraInhabitantCount;
      }
      continue;
    }

    const Metadata *fieldType = (const Metadata *)fieldTypes[i];
    unsigned fieldExtraInhabitantCount = fieldType->vw_getNumExtraInhabitants();
    if (fieldExtraInhabitantCount > extraInhabitantCount) {
      extraInhabitantCount = fieldExtraInhabitantCount;
    }
    refCountBytes += _swift_refCountBytesForMetatype(fieldType);
  }

  const size_t fixedLayoutStringSize = layoutStringHeaderSize + sizeof(uint64_t);
  uint8_t *layoutStr = encoreAllocLayoutString(fixedLayoutStringSize + refCountBytes);

  LayoutStringWriter writer{layoutStr, sizeof(uint64_t)};

  writer.writeBytes(refCountBytes);
  size_t fullOffset = 0;
  size_t previousFieldOffset = 0;
  LayoutStringFlags flags = LayoutStringFlags::Empty;
  for (unsigned i = 0; i < numFields; ++i) {
    size_t unalignedOffset = fullOffset;

    auto fieldTag = fieldTags[i];
    if (fieldTag) {
      const TypeLayout *fieldType = (const TypeLayout *)fieldTypes[i];
      auto alignmentMask = fieldType->flags.getAlignmentMask();
      fullOffset = roundUpToAlignMask(fullOffset, alignmentMask);
      size_t offset = fullOffset - unalignedOffset + previousFieldOffset;
      if (fieldTag <= 0x4) {
        auto tag = fieldTag <= 0x2 ? RefCountingKind::UnknownUnowned : RefCountingKind::UnknownWeak;

        auto tagAndOffset = ((uint64_t)tag << 56) | offset;
        writer.writeBytes(tagAndOffset);
        previousFieldOffset = fieldType->size - sizeof(uintptr_t);
      } else {
        previousFieldOffset = offset + fieldType->size;
      }

      fullOffset += fieldType->size;
      continue;
    }

    const Metadata *fieldType = (const Metadata *)fieldTypes[i];
    _swift_addRefCountStringForMetatype(writer, flags, fieldType, fullOffset, previousFieldOffset);
  }

  writer.writeBytes((uint64_t)previousFieldOffset);

  // we mask out HasRelativePointers, because at this point they have all been
  // resolved to metadata pointers
  writer.offset = 0;
  writer.writeBytes(((uint64_t)flags) & ~((uint64_t)LayoutStringFlags::HasRelativePointers));

  structType->setLayoutString(layoutStr);

  auto *vwtable = getMutableVWTableForInit(structType, layoutFlags);

  layout.extraInhabitantCount = extraInhabitantCount;

  // Substitute in better value witnesses if we have them.
  installCommonValueWitnesses(layout, vwtable);

  vwtable->publishLayout(layout);
}

// Enum.cpp: swift_cvw_initEnumMetadataMultiPayloadWithLayoutStringImpl (verbatim modulo the allocator).
extern "C" SWIFT_RUNTIME_EXPORT_ATTRIBUTE
void swift_cvw_initEnumMetadataMultiPayloadWithLayoutString(EnumMetadata *enumType, EnumLayoutFlags layoutFlags,
                                                            unsigned numPayloads,
                                                            const Metadata *const *payloadLayouts) {
  assert(enumType->hasLayoutString());

  // Accumulate the layout requirements of the payloads.
  size_t payloadSize = 0, alignMask = 0;
  bool isPOD = true, isBT = true, isBB = true, isAFD = false, isCopyable = true;

  size_t payloadRefCountBytes = 0;
  for (unsigned i = 0; i < numPayloads; ++i) {
    const TypeLayout *payloadLayout = payloadLayouts[i]->getTypeLayout();
    payloadSize = std::max(payloadSize, (size_t)payloadLayout->size);
    alignMask |= payloadLayout->flags.getAlignmentMask();
    isPOD &= payloadLayout->flags.isPOD();
    isBT &= payloadLayout->flags.isBitwiseTakable();
    isBB &= payloadLayout->flags.isBitwiseBorrowable();
    isAFD |= payloadLayout->flags.isAddressableForDependencies();
    isCopyable &= payloadLayout->flags.isCopyable();

    payloadRefCountBytes += _swift_refCountBytesForMetatype(payloadLayouts[i]);
    // NUL terminator
    payloadRefCountBytes += sizeof(uint64_t);
  }

  // If the enum is unconditionally noncopyable, then it doesn't matter if the
  // payloads are copyable.
  if (isCopyable && enumType->getDescription()->isUnconditionallySuppressing(InvertibleProtocolKind::Copyable))
    isCopyable = false;

  // Store the max payload size in the metadata.
  assignUnlessEqual(enumType->getPayloadSize(), payloadSize);

  // The total size includes space for the tag.
  auto tagCounts = getEnumTagCounts(payloadSize, enumType->getDescription()->getNumEmptyCases(), numPayloads);
  unsigned totalSize = payloadSize + tagCounts.numTagBytes;

  // See whether there are extra inhabitants in the tag.
  unsigned numExtraInhabitants =
      tagCounts.numTagBytes == 4 ? INT_MAX : (1 << (tagCounts.numTagBytes * 8)) - tagCounts.numTags;
  numExtraInhabitants = std::min(numExtraInhabitants, unsigned(ValueWitnessFlags::MaxNumExtraInhabitants));

  auto vwtable = getMutableVWTableForInit(enumType, layoutFlags);

  // Instantiate layout string
  {
    const size_t fixedLayoutHeaderSize = layoutStringHeaderSize + sizeof(uint64_t) +  // Tag + offset
                                         sizeof(size_t) +                             // Extra tag byte count
                                         sizeof(size_t) * 3;  // Payload count, ref count bytes, enum size

    const size_t allocationSize = fixedLayoutHeaderSize +
                                  (numPayloads * sizeof(size_t)) +          // Payload ref count offsets
                                  payloadRefCountBytes + sizeof(uint64_t);  // Last skip bytes

    uint8_t *layoutStr = encoreAllocLayoutString(allocationSize);

    LayoutStringWriter writer{layoutStr, sizeof(uint64_t)};

    uint64_t tagAndOffset = ((uint64_t)RefCountingKind::MultiPayloadEnumGeneric) << 56;

    size_t refCountBytes = allocationSize - layoutStringHeaderSize - (sizeof(uint64_t));
    writer.writeBytes(refCountBytes);
    writer.writeBytes(tagAndOffset);
    writer.writeBytes(size_t(tagCounts.numTagBytes));
    writer.writeBytes(size_t(numPayloads));
    writer.writeBytes(payloadRefCountBytes);
    writer.writeBytes(size_t(totalSize));

    LayoutStringFlags flags = LayoutStringFlags::Empty;

    LayoutStringWriter offsetWriter{layoutStr, writer.offset};
    size_t payloadRefCountOffset = 0;

    writer.skip(sizeof(size_t) * numPayloads);

    for (unsigned i = 0; i < numPayloads; ++i) {
      const Metadata *payloadType = payloadLayouts[i];

      offsetWriter.writeBytes(payloadRefCountOffset);

      size_t layoutStrOffsetBefore = writer.offset;
      size_t previousFieldOffset = 0;
      size_t fullOffset = 0;
      _swift_addRefCountStringForMetatype(writer, flags, payloadType, fullOffset, previousFieldOffset);

      // NUL terminator
      writer.writeBytes<uint64_t>(0);

      payloadRefCountOffset += (writer.offset - layoutStrOffsetBefore);
    }

    // Last skip bytes (always 0 for enums)
    writer.writeBytes<uint64_t>(0);

    // we mask out HasRelativePointers, because at this point they have all been
    // resolved to metadata pointers
    writer.offset = 0;
    writer.writeBytes(((uint64_t)flags) & ~((uint64_t)LayoutStringFlags::HasRelativePointers));

    enumType->setLayoutString(layoutStr);
  }

  // Set up the layout info in the vwtable.
  auto rawStride = (totalSize + alignMask) & ~alignMask;
  TypeLayout layout{totalSize,
                    rawStride == 0 ? 1 : rawStride,
                    ValueWitnessFlags()
                        .withAlignmentMask(alignMask)
                        .withPOD(isPOD)
                        .withCopyable(isCopyable)
                        .withBitwiseTakable(isBT)
                        .withBitwiseBorrowable(isBB)
                        .withAddressableForDependencies(isAFD)
                        .withEnumWitnesses(true)
                        .withInlineStorage(ValueWitnessTable::isValueInline(isBT, totalSize, alignMask + 1)),
                    numExtraInhabitants};

  installCommonValueWitnesses(layout, vwtable);

  // Unconditionally overwrite the enum-tag witnesses.
  // The compiler does not generate meaningful enum-tag witnesses for
  // enums in this state.
  vwtable->getEnumTagSinglePayload = swift_getMultiPayloadEnumTagSinglePayload;
  vwtable->storeEnumTagSinglePayload = swift_storeMultiPayloadEnumTagSinglePayload;

  vwtable->publishLayout(layout);
}
