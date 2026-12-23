#import <CoreData/CoreData.h>

// Explicit adapter for a closed SQLite store. Returns a migrated copy in a
// new directory. The caller owns that directory. Never substitutes the copy
// for the original store, or migrates a store implicitly.
@interface NSStagedMigrationManager (EncoreCopy)
- (NSURL *)encoreMigrateCopyOfStore:(NSURL *)source
                        usingModels:(NSArray<NSManagedObjectModel *> *)models
                              error:(NSError **)error;
@end
