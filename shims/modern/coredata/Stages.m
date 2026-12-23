// For iOS 16 clients that explicitly link the migration adapter.
// Do not load alongside Core Data 17's implementations.
#import "Stages.h"
#import <CommonCrypto/CommonDigest.h>

NSString * const NSPersistentStoreStagedMigrationManagerOptionKey =
    @"NSPersistentStoreStagedMigrationManagerOptionKey";

@implementation NSManagedObjectModel (EncoreModelVersion)
- (NSString *)versionChecksum {
    NSDictionary *hashes = self.entityVersionHashesByName;
    CC_SHA256_CTX context;
    CC_SHA256_Init(&context);
    for (NSString *name in [hashes.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSData *hash = hashes[name];
        CC_SHA256_Update(&context, hash.bytes, (CC_LONG)hash.length);
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &context);
    return [[NSData dataWithBytes:digest length:sizeof digest] base64EncodedStringWithOptions:0];
}
@end

@implementation NSManagedObjectModelReference
- (instancetype)initWithModel:(NSManagedObjectModel *)model versionChecksum:(NSString *)checksum {
    if (!model || !checksum.length) return nil;
    if ((self = [super init])) {
        _resolvedModel = model;
        _versionChecksum = [checksum copy];
    }
    return self;
}
- (instancetype)initWithFileURL:(NSURL *)url versionChecksum:(NSString *)checksum {
    if (!url.isFileURL) return nil;
    return [self initWithModel:[[NSManagedObjectModel alloc] initWithContentsOfURL:url]
               versionChecksum:checksum];
}
- (instancetype)initWithName:(NSString *)name inBundle:(NSBundle *)bundle versionChecksum:(NSString *)checksum {
    bundle = bundle ?: NSBundle.mainBundle;
    NSURL *url = [bundle URLForResource:name withExtension:@"mom"] ?:
                 [bundle URLForResource:name withExtension:@"momd"];
    if (!url) return nil;
    return [self initWithFileURL:url versionChecksum:checksum];
}
- (instancetype)initWithEntityVersionHashes:(NSDictionary *)hashes inBundle:(NSBundle *)bundle
                            versionChecksum:(NSString *)checksum {
    if (!hashes.count) return nil;
    NSManagedObjectModel *model = [NSManagedObjectModel mergedModelFromBundles:@[bundle ?: NSBundle.mainBundle]
        forStoreMetadata:@{NSStoreModelVersionHashesKey:hashes}];
    return [self initWithModel:model versionChecksum:checksum];
}
@end

@implementation NSMigrationStage
@synthesize label = _label;
- (void)setLabel:(NSString *)label { _label = [label copy]; }
- (NSString *)label { return _label ?: @""; }
@end

@implementation NSLightweightMigrationStage
- (instancetype)initWithVersionChecksums:(NSArray<NSString *> *)checksums {
    if (!checksums.count) return nil;
    if ((self = [super init])) _versionChecksums = [[NSArray alloc] initWithArray:checksums copyItems:YES];
    return self;
}
@end

@implementation NSCustomMigrationStage
- (instancetype)initWithCurrentModelReference:(NSManagedObjectModelReference *)current
                           nextModelReference:(NSManagedObjectModelReference *)next {
    if (!current || !next) return nil;
    if ((self = [super init])) {
        _currentModel = current;
        _nextModel = next;
    }
    return self;
}
@end

@interface NSStagedMigrationManager ()
@property (readwrite, strong) NSPersistentContainer *container;
@end

@implementation NSStagedMigrationManager
- (instancetype)initWithMigrationStages:(NSArray<__kindof NSMigrationStage *> *)stages {
    if ((self = [super init])) _stages = [stages copy];
    return self;
}
@end

static BOOL failStage(NSError **error, NSString *reason) {
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSMigrationError
        userInfo:@{NSLocalizedDescriptionKey:reason}];
    return NO;
}

static BOOL runHandler(NSStagedMigrationManager *manager, NSCustomMigrationStage *stage,
                       BOOL before, NSManagedObjectModel *model, NSURL *url, NSError **error) {
    __auto_type handler = before ? stage.willMigrateHandler : stage.didMigrateHandler;
    if (!handler) return YES;
    NSPersistentContainer *container = [[NSPersistentContainer alloc] initWithName:@"Migration"
        managedObjectModel:model];
    NSPersistentStoreCoordinator *psc = container.persistentStoreCoordinator;
    NSPersistentStore *store = [psc addPersistentStoreWithType:NSSQLiteStoreType configuration:nil
        URL:url options:nil error:error];
    if (!store) return NO;
    manager.container = container;
    BOOL ok = NO;
    @try {
        ok = handler(manager, stage, error);
        if (ok && container.viewContext.hasChanges) ok = [container.viewContext save:error];
    } @finally {
        manager.container = nil;
        [container.viewContext reset];
        if (![psc removePersistentStore:store error:ok ? error : NULL]) ok = NO;
    }
    return ok;
}

@implementation NSStagedMigrationManager (EncoreCopy)
- (NSURL *)encoreMigrateCopyOfStore:(NSURL *)source usingModels:(NSArray<NSManagedObjectModel *> *)models
                              error:(NSError **)error {
    if (!source.isFileURL || !NSThread.isMainThread || self.container || models.count < 2) {
        failStage(error, @"Expected a closed SQLite store and ordered models on the main thread.");
        return nil;
    }
    // Validate the whole plan before creating a working copy. A lightweight
    // stage lists consecutive versions. A custom stage describes one edge.
    NSArray *versions = [models valueForKey:@"versionChecksum"];
    NSMutableArray *plan = [NSMutableArray array];
    NSMutableDictionary *handlers = [NSMutableDictionary dictionary];
    for (NSMigrationStage *stage in self.stages) {
        NSArray *step;
        if ([stage isKindOfClass:NSCustomMigrationStage.class]) {
            NSCustomMigrationStage *custom = (id)stage;
            NSManagedObjectModelReference *a = custom.currentModel, *b = custom.nextModel;
            if (![a.versionChecksum isEqual:a.resolvedModel.versionChecksum] ||
                ![b.versionChecksum isEqual:b.resolvedModel.versionChecksum]) {
                failStage(error, @"Migration model reference checksum mismatch.");
                return nil;
            }
            step = @[a.versionChecksum, b.versionChecksum];
            handlers[a.versionChecksum] = custom;
        } else if ([stage isKindOfClass:NSLightweightMigrationStage.class]) {
            step = [(NSLightweightMigrationStage *)stage versionChecksums];
        } else {
            failStage(error, @"Unknown migration stage.");
            return nil;
        }
        if ([plan.lastObject isEqual:step.firstObject])
            step = [step subarrayWithRange:NSMakeRange(1, step.count - 1)];
        [plan addObjectsFromArray:step];
    }
    if (![plan isEqual:versions] || [NSSet setWithArray:versions].count != versions.count) {
        failStage(error, @"Missing, duplicate or out-of-order model version.");
        return nil;
    }
    NSDictionary *metadata = [NSPersistentStoreCoordinator metadataForPersistentStoreOfType:NSSQLiteStoreType
        URL:source options:@{NSReadOnlyPersistentStoreOption:@YES} error:error];
    if (!metadata) return nil;
    if (![models.firstObject isConfiguration:nil compatibleWithStoreMetadata:metadata]) {
        failStage(error, @"Source store does not match the starting model.");
        return nil;
    }
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [files.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    if (![files createDirectoryAtURL:directory withIntermediateDirectories:NO
                          attributes:@{NSFilePosixPermissions:@0700} error:error]) return nil;
    BOOL complete = NO;
    @try {
        NSURL *current = [directory URLByAppendingPathComponent:@"0.sqlite"];
        NSPersistentStoreCoordinator *psc = [[NSPersistentStoreCoordinator alloc]
            initWithManagedObjectModel:models.firstObject];
        if (![psc replacePersistentStoreAtURL:current destinationOptions:nil
            withPersistentStoreFromURL:source sourceOptions:@{NSReadOnlyPersistentStoreOption:@YES}
            storeType:NSSQLiteStoreType error:error]) return nil;
        for (NSUInteger i = 1; i < models.count; ++i) {
            NSManagedObjectModel *from = models[i-1], *to = models[i];
            NSCustomMigrationStage *custom = handlers[versions[i-1]];
            NSURL *next = [directory URLByAppendingPathComponent:[NSString stringWithFormat:@"%lu.sqlite",
                (unsigned long)i]];
            NSMappingModel *mapping = [NSMappingModel inferredMappingModelForSourceModel:from
                destinationModel:to error:error];
            if (!mapping || !runHandler(self, custom, YES, from, current, error)) return nil;
            NSMigrationManager *migration = [[NSMigrationManager alloc] initWithSourceModel:from destinationModel:to];
            if (![migration migrateStoreFromURL:current type:NSSQLiteStoreType options:nil withMappingModel:mapping
                toDestinationURL:next destinationType:NSSQLiteStoreType destinationOptions:nil error:error]) return nil;
            if (!runHandler(self, custom, NO, to, next, error)) return nil;
            if (![psc destroyPersistentStoreAtURL:current withType:NSSQLiteStoreType options:nil error:error]) return nil;
            current = next;
        }
        complete = YES;
        return current;
    } @finally {
        if (!complete) [files removeItemAtURL:directory error:NULL];
    }
}
@end
