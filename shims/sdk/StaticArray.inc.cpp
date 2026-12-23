// Swift 5.8's deferred NSArray relies on storage that knows its element
// type. Newer static arrays share untyped storage. Use the matching array
// conversion only when this same image requires the missing storage ABI.
// Ordinary buffers are forwarded to the system Foundation implementation.
if (!buildingCache && libOrdinal > 0 && !weakImport && !lazyBind && diag.noError()
    && !this->dylibInDyldCache && result.targetLoader->dylibInDyldCache
    && !strcmp(symbolName, encore16::arrayBridge)
    && !strcmp(result.targetLoader->path(), encore16::foundation)
    && state.config.process.platform == dyld3::Platform::iOS
    && (state.config.dyldCache.osVersion >> 16) == 16
    && encore16::eligible(state.config.process.mainExecutablePath, this->path(),
                          state.config.process.mainExecutableMinOSVersion)
    && encore16::supports(encore16::swiftCore, encore16::staticStorage)
    && this->analyzer(state)->hasChainedFixups()) {
    __block const Loader* provider = nullptr;
    Diagnostics imports;
    this->analyzer(state)->forEachChainedFixupTarget(imports,
        ^(int index, const char* name, uint64_t addend, bool weak, bool& stop) {
            if (weak || addend || index < 1 || (uint32_t)index > this->dependentCount()
                || strcmp(name, encore16::staticStorage)) return;
            const Loader* dep = this->dependent(state, index - 1);
            if (dep && dep->dylibInDyldCache && !strcmp(dep->path(), encore16::swiftCore)) {
                provider = dep;
                stop = true;
            }
        });
    ResolvedSymbol storage = {};
    if (provider && imports.noError() &&
        !provider->hasExportedSymbol(imports, state, encore16::staticStorage, Loader::shallow, &storage)
        && imports.noError()) {
        __block ResolvedSymbol converted = {};
        __block bool paired = false;
        state.withLoadersReadLock(^{
            for (const Loader* candidate : state.loaded) {
                if (!candidate->neverUnload || strcmp(candidate->path(), encore16::sharedPath)) continue;
                Diagnostics check;
                ResolvedSymbol metadata = {};
                paired = candidate->hasExportedSymbol(check, state, encore16::staticStorage, Loader::shallow, &metadata)
                      && metadata.targetLoader == candidate
                      && candidate->hasExportedSymbol(check, state, encore16::arrayBridge, Loader::shallow, &converted)
                      && converted.targetLoader == candidate && check.noError();
                break;
            }
        });
        if (paired) return converted;
    }
}
