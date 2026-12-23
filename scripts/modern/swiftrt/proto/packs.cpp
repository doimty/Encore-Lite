// Variadic and value generics (Swift 5.9 / 6.2) on the iOS 16 Swift runtime.
//
// The iOS 16 runtime predates parameter packs and integer generic parameters. For a type whose generic
// context has type packs (`struct Predicate<each Input>`) or values (`struct InlineArray<let count: Int, E>`):
//  * its metadata cache key covers one word per *parameter*, while such types also pass pack shapes and
//    values as key arguments, so distinct instantiations collide;
//  * pack arguments are not uniqued, so a caller's on-stack pack would be stored in the metadata;
//  * checkTransitiveCompleteness / findAnyTransitiveMetadata read every key argument as type metadata
//    (a pack count of 1 is dereferenced as a metadata pointer).
//
// So swift_getGenericMetadata is hooked (ellekit, as shims/runtime/compat.c does for type-by-name lookup) and
// such types are instantiated here: packs are uniqued (swift_allocateMetadataPack semantics of the 5.9+
// runtime), the type's own instantiation and completion functions build the metadata, and the result is
// marked as canonical statically-specialized metadata. performOnMetadataCache in the iOS 16 runtime treats
// such metadata as complete without looking at its arguments, which keeps every iOS 16 walk (state checks,
// transitive completeness of e.g. Optional<Predicate<String>>) away from pack and value arguments.
//
// Also here: swift_allocateMetadataPack / swift_allocateWitnessTablePack (absent from iOS 16), and
// swift_cvw_allocateGenericValueMetadataWithLayoutString, which must allocate the Swift 5.9+ metadata header
// (layout string + value witnesses): iOS 16's swift_allocateGenericValueMetadata has no layout-string slot, so
// the layout string stored by swift_cvw_initStructMetadataWithLayoutString would land before the allocation.
#include "swift/ABI/Metadata.h"
#include "swift/Runtime/Metadata.h"
#include <dlfcn.h>
#include <mach/mach.h>
#include <pthread.h>
#include <sched.h>
#include <cstdlib>
#include <cstring>

using namespace swift;

// Zeroed, permanent metadata memory.
static void *encoreAllocMetadata(size_t size, size_t align) {
  void *p = nullptr;
  if (align < sizeof(void *)) align = sizeof(void *);
  if (posix_memalign(&p, align, size ? size : 1) != 0) __builtin_trap();
  memset(p, 0, size);
  return p;
}

// ----------------------------------------------------------------------------------------------- packs

namespace {
struct PackNode {
  PackNode *next;
  size_t hash;
  size_t count;          // read by TargetPackPointer::getNumElements at elements[-1]
  const void *elements[];
};
constexpr size_t kPackBuckets = 1024;
PackNode *packTable[2][kPackBuckets];
pthread_mutex_t packLock = PTHREAD_MUTEX_INITIALIZER;

size_t hashWords(const void *const *words, size_t count, size_t seed) {
  size_t h = seed ^ (count * 0x9e3779b97f4a7c15ULL);
  for (size_t i = 0; i < count; i++) h = (h ^ (size_t)words[i]) * 0x100000001b3ULL;
  return h;
}

const void *uniquePack(const void *const *ptr, size_t count, int kind) {
  if ((uintptr_t)ptr & 1) return ptr;   // already on the heap (uniqued)
  size_t h = hashWords(ptr, count, (size_t)kind);
  pthread_mutex_lock(&packLock);
  PackNode **bucket = &packTable[kind][h % kPackBuckets];
  for (PackNode *n = *bucket; n; n = n->next)
    if (n->hash == h && n->count == count && !memcmp(n->elements, ptr, count * sizeof(void *))) {
      pthread_mutex_unlock(&packLock);
      return (const void *)((uintptr_t)n->elements | 1);
    }
  auto *n = (PackNode *)encoreAllocMetadata(sizeof(PackNode) + count * sizeof(void *), alignof(void *));
  n->hash = h;
  n->count = count;
  memcpy(n->elements, ptr, count * sizeof(void *));
  n->next = *bucket;
  *bucket = n;
  pthread_mutex_unlock(&packLock);
  return (const void *)((uintptr_t)n->elements | 1);
}
} // namespace

SWIFT_RUNTIME_EXPORT SWIFT_CC(swift)
const Metadata *const *swift::swift_allocateMetadataPack(const Metadata *const *ptr, size_t count) {
  return (const Metadata *const *)uniquePack((const void *const *)ptr, count, 0);
}

SWIFT_RUNTIME_EXPORT SWIFT_CC(swift)
const WitnessTable *const *swift::swift_allocateWitnessTablePack(const WitnessTable *const *ptr, size_t count) {
  return (const WitnessTable *const *)uniquePack((const void *const *)ptr, count, 1);
}

// Copy key arguments into dst, heap-allocating (uniquing) metadata and witness-table packs.
static void installKeyArguments(const TypeContextDescriptor *description, const void **dst,
                                const void *const *src) {
  const auto &context = *description->getGenericContext();
  const auto &header = context.getGenericContextHeader();
  memcpy(dst, src, header.NumKeyArguments * sizeof(void *));
  if (!header.Flags.hasTypePacks()) return;
  auto shapes = context.getGenericPackShapeDescriptors();
  for (const auto &pack : shapes) {
    size_t count = reinterpret_cast<size_t>(dst[pack.ShapeClass]);
    dst[pack.Index] = uniquePack(reinterpret_cast<const void *const *>(dst[pack.Index]), count,
                                 pack.Kind == GenericPackKind::Metadata ? 0 : 1);
  }
}

// ------------------------------------------------------------------- value metadata with layout string

extern "C" SWIFT_RUNTIME_EXPORT_ATTRIBUTE
ValueMetadata *swift_cvw_allocateGenericValueMetadataWithLayoutString(
    const ValueTypeDescriptor *description, const void *arguments,
    const GenericValueMetadataPattern *pattern, size_t extraDataSize) {
  // FullMetadata<ValueMetadata> of the 5.9+ ABI: layout string, value witnesses, kind, description.
  size_t totalSize = sizeof(FullMetadata<ValueMetadata>) + extraDataSize;
  auto bytes = (char *)encoreAllocMetadata(totalSize, alignof(void *));
  auto metadata = reinterpret_cast<ValueMetadata *>(bytes + sizeof(ValueMetadata::HeaderType));
  auto fullMetadata = asFullMetadata(metadata);
  if (pattern->hasExtraDataPattern()) {
    void **extraData = reinterpret_cast<void **>(reinterpret_cast<char *>(metadata) + sizeof(ValueMetadata));
    auto extraPattern = pattern->getExtraDataPattern();
    memset(extraData, 0, size_t(extraPattern->OffsetInWords) * sizeof(void *));
    memcpy(extraData + extraPattern->OffsetInWords, extraPattern->Pattern.get(),
           size_t(extraPattern->SizeInWords) * sizeof(void *));
  }
  fullMetadata->setValueWitnesses(pattern->getValueWitnessesPattern());
  metadata->setKind(pattern->getMetadataKind());
  metadata->Description = description;
  installKeyArguments(description,
                      reinterpret_cast<const void **>(metadata) + description->getGenericArgumentOffset(),
                      reinterpret_cast<const void *const *>(arguments));
  return metadata;
}

// -------------------------------------------------------------- pack / value generic instantiation

namespace {
using GetGenericMetadataFn = SWIFT_CC(swift) MetadataResponse (*)(MetadataRequest, const void *const *,
                                                                    const TypeContextDescriptor *);
GetGenericMetadataFn originalGetGenericMetadata;

using InstantiateFn = SWIFT_CC(swift) Metadata *(*)(const TypeContextDescriptor *, const void *,
                                                    const GenericMetadataPattern *);
using CompleteFn = SWIFT_CC(swift) MetadataDependency (*)(const Metadata *, MetadataCompletionContext *,
                                                          const GenericMetadataPattern *);

struct Entry {
  Entry *next;
  const TypeContextDescriptor *description;
  size_t hash;
  unsigned numKeys;
  Metadata *metadata;
  volatile int complete;
  pthread_t builder;
  const void *key[];
};
constexpr size_t kBuckets = 512;
Entry *table[kBuckets];
pthread_mutex_t tableLock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER;

bool needsOwnInstantiation(const TypeContextDescriptor *description) {
  if (!description->isGeneric()) return false;
  auto flags = description->getGenericContext()->getGenericContextHeader().Flags;
  return flags.hasTypePacks() || flags.hasValues();
}

const TypeGenericContextDescriptorHeader &typeHeader(const TypeContextDescriptor *description) {
  return description->getFullGenericContextHeader();
}

// Make `pattern` report trailing flags. The pattern is read-only image memory, often on a __TEXT page that also
// holds code, so the page must never lose execute permission (other threads, or this one later, run on it): patch a
// private copy, give it the original protection, and remap it over the page in one step.
void enableTrailingFlags(const GenericMetadataPattern *pattern) {
  static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
  auto *flags = const_cast<GenericMetadataPatternFlags *>(&pattern->PatternFlags);
  pthread_mutex_lock(&lock);
  if (!flags->hasTrailingFlags()) {
    vm_address_t page = (vm_address_t)flags & ~(vm_address_t)(vm_page_size - 1), copy = 0, region = page;
    vm_size_t regionSize = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    vm_prot_t current, maximum;
    if (vm_region_64(mach_task_self(), &region, &regionSize, VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info, &count,
                     &object) != KERN_SUCCESS ||
        vm_allocate(mach_task_self(), &copy, vm_page_size, VM_FLAGS_ANYWHERE) != KERN_SUCCESS)
      __builtin_trap();
    memcpy((void *)copy, (const void *)page, vm_page_size);
    reinterpret_cast<GenericMetadataPatternFlags *>(copy + ((vm_address_t)flags - page))->setHasTrailingFlags(true);
    vm_address_t target = page;
    if (vm_protect(mach_task_self(), copy, vm_page_size, false, info.protection) != KERN_SUCCESS ||
        vm_remap(mach_task_self(), &target, vm_page_size, 0, VM_FLAGS_FIXED | VM_FLAGS_OVERWRITE, mach_task_self(), copy,
                 false, &current, &maximum, VM_INHERIT_COPY) != KERN_SUCCESS)
      __builtin_trap();
    vm_deallocate(mach_task_self(), copy, vm_page_size);
  }
  pthread_mutex_unlock(&lock);
}

size_t trailingFlagsWord(const Metadata *metadata) {
  if (auto *s = dyn_cast<StructMetadata>(metadata)) {
    auto *d = s->getDescription();
    return d->FieldOffsetVectorOffset + (d->NumFields * sizeof(uint32_t) + sizeof(void *) - 1) / sizeof(void *);
  }
  auto *e = cast<EnumMetadata>(metadata);
  return EnumMetadata::getGenericArgumentOffset() +
         e->getDescription()->getFullGenericContextHeader().Base.getNumArguments() + (e->hasPayloadSize() ? 1 : 0);
}

// Value metadata: move it into an allocation with room for trailing flags and set
// IsStaticSpecialization | IsCanonicalStaticSpecialization. Class metadata: set the class flags.
Metadata *markCanonical(Metadata *metadata, const TypeContextDescriptor *description,
                        const GenericMetadataPattern *pattern) {
  if (auto *cls = dyn_cast<ClassMetadata>(metadata)) {
    cls->Flags = ClassFlags(uint32_t(cls->Flags) | uint32_t(ClassFlags::IsStaticSpecialization) |
                            uint32_t(ClassFlags::IsCanonicalStaticSpecialization));
    return metadata;
  }
  if (!isa<StructMetadata>(metadata) && !isa<EnumMetadata>(metadata)) return metadata;
  size_t flagsWord = trailingFlagsWord(metadata);
  const size_t prefix = 2;   // layout string (5.9+ header) + value witnesses
  auto bytes = (void **)encoreAllocMetadata((prefix + flagsWord + 1) * sizeof(void *), alignof(void *));
  auto *moved = reinterpret_cast<Metadata *>(bytes + prefix);
  const void *const *old = reinterpret_cast<const void *const *>(metadata);
  memcpy(moved, old, flagsWord * sizeof(void *));
  bytes[1] = (void *)old[-1];                                   // value witnesses
  if (description->hasLayoutString()) bytes[0] = (void *)old[-2];
  enableTrailingFlags(pattern);
  reinterpret_cast<uint64_t *>(moved)[flagsWord] =
      (1ULL << MetadataTrailingFlags::IsStaticSpecialization) |
      (1ULL << MetadataTrailingFlags::IsCanonicalStaticSpecialization);
  return moved;
}

MetadataResponse instantiate(MetadataRequest request, const void *const *arguments,
                             const TypeContextDescriptor *description) {
  const auto &header = typeHeader(description);
  unsigned numKeys = header.Base.NumKeyArguments;
  const void *key[numKeys ? numKeys : 1];
  installKeyArguments(description, key, arguments);
  size_t h = hashWords(key, numKeys, (size_t)description);

  pthread_mutex_lock(&tableLock);
  Entry **bucket = &table[h % kBuckets];
  for (Entry *e = *bucket; e; e = e->next) {
    if (e->hash != h || e->description != description || memcmp(e->key, key, numKeys * sizeof(void *))) continue;
    if (e->complete || pthread_equal(e->builder, pthread_self())) {
      // Recursive request from the type's own completion: hand out what exists (abstract at worst).
      Metadata *m = e->metadata;
      int done = e->complete;
      pthread_mutex_unlock(&tableLock);
      if (m) return MetadataResponse{m, done ? MetadataState::Complete : MetadataState::LayoutComplete};
      return MetadataResponse{nullptr, MetadataState::Abstract};
    }
    pthread_mutex_unlock(&tableLock);
    while (!e->complete) sched_yield();    // another thread is building it
    return MetadataResponse{e->metadata, MetadataState::Complete};
  }
  auto *e = (Entry *)encoreAllocMetadata(sizeof(Entry) + numKeys * sizeof(void *), alignof(void *));
  e->description = description;
  e->hash = h;
  e->numKeys = numKeys;
  e->builder = pthread_self();
  memcpy(e->key, key, numKeys * sizeof(void *));
  e->next = *bucket;
  *bucket = e;
  pthread_mutex_unlock(&tableLock);

  auto *pattern = header.DefaultInstantiationPattern.get();
  auto instantiateFn = reinterpret_cast<InstantiateFn>(pattern->InstantiationFunction.get());
  Metadata *metadata = instantiateFn(description, e->key, pattern);
  metadata = markCanonical(metadata, description, pattern);
  e->metadata = metadata;

  if (pattern->CompletionFunction) {
    auto completeFn = reinterpret_cast<CompleteFn>(pattern->CompletionFunction.get());
    MetadataCompletionContext context = {};
    for (int attempt = 0; attempt < 64; attempt++) {
      MetadataDependency dependency = completeFn(metadata, &context, pattern);
      if (!dependency) break;
      if (dependency.Value == metadata) break;
      // Wait for the dependency (blocking request), then retry the completion.
      swift_checkMetadataState(MetadataRequest(dependency.Requirement, /*non-blocking*/ false), dependency.Value);
    }
  }
  __atomic_store_n(&e->complete, 1, __ATOMIC_RELEASE);
  return MetadataResponse{metadata, MetadataState::Complete};
}

SWIFT_CC(swift) MetadataResponse hookedGetGenericMetadata(MetadataRequest request, const void *const *arguments,
                                                          const TypeContextDescriptor *description) {
  if (needsOwnInstantiation(description)) return instantiate(request, arguments, description);
  return originalGetGenericMetadata(request, arguments, description);
}

// On iOS 16 the exported swift_getGenericMetadata is a single `b _swift_getGenericMetadata`: too short for an
// inline patch (ellekit then falls back to a brk hook, which an app process cannot service). Hook the branch
// target instead; it has the same signature, and libswiftCore's internal callers use it directly as well.
void *followTailBranches(void *fn) {
  for (int i = 0; i < 3 && fn; i++) {
    uint32_t insn = *(const uint32_t *)fn;
    if ((insn & 0xfc000000) != 0x14000000) break;       // B imm26
    int64_t imm = insn & 0x03ffffff;
    if (imm & 0x02000000) imm -= 0x04000000;
    fn = (char *)fn + imm * 4;
  }
  return fn;
}

__attribute__((constructor)) void installGenericMetadataHook() {
  void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_LAZY | RTLD_NOLOAD);
  void *target = core ? followTailBranches(dlsym(core, "swift_getGenericMetadata")) : nullptr;
  void *ellekit = dlopen("/usr/lib/libellekit.dylib", RTLD_LAZY);
  auto hook = ellekit ? (void (*)(void *, void *, void **))dlsym(ellekit, "MSHookFunction") : nullptr;
  if (target && hook)
    hook(target, (void *)hookedGetGenericMetadata, (void **)&originalGetGenericMetadata);
}
} // namespace
