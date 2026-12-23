// Include inside the source build's two-level resolver after it has checked
// the requested library and all of its re-exports. This file has no library
// loading operations. It cannot override an existing definition.
if (!buildingCache && libOrdinal > 0 && !weakImport && !lazyBind && diag.noError()
    && !this->dylibInDyldCache && result.targetLoader->dylibInDyldCache
    && state.config.process.platform == dyld3::Platform::iOS
    && (state.config.dyldCache.osVersion >> 16) == 16
    && encore16::eligible(state.config.process.mainExecutablePath, this->path(),
                          state.config.process.mainExecutableMinOSVersion)) {
    if (const char* source = encore16::sourceFor(result.targetLoader->path(), symbolName)) {
        __block bool matched = false;
        __block ResolvedSymbol fallback = result;
        state.withLoadersReadLock(^{
            for (const Loader* candidate : state.loaded) {
                if (candidate->neverUnload && !strcmp(candidate->path(), source)) {
                    matched = candidate->hasExportedSymbol(diag, state, symbolName, Loader::staticLink,
                                                           &fallback, &alreadySearched);
                    break;
                }
            }
        });
        if (matched && diag.noError()) return fallback;
    }
}
