#import "../../shims/modern/coredata/Stages.h"
#include <assert.h>

static NSManagedObjectModel *model(unsigned version) {
    NSManagedObjectModel *m = [NSManagedObjectModel new];
    NSEntityDescription *entity = [NSEntityDescription new];
    entity.name = @"Sample";
    entity.managedObjectClassName = @"NSManagedObject";
    NSMutableArray *attrs = [NSMutableArray array];
    for (unsigned i=0; i<version; i++) {
        NSAttributeDescription *field = [NSAttributeDescription new];
        field.name = [NSString stringWithFormat:@"field%u",i];
        field.attributeType = NSStringAttributeType;
        field.optional = YES;
        [attrs addObject:field];
    }
    entity.properties = attrs;
    m.entities = @[entity];
    return m;
}

static NSManagedObject *row(NSManagedObjectContext *context) {
    NSFetchRequest *query = [NSFetchRequest fetchRequestWithEntityName:@"Sample"];
    NSArray *rows = [context executeFetchRequest:query error:NULL];
    assert(rows.count == 1);
    return rows.firstObject;
}

static void store(NSManagedObjectModel *m, NSURL *url, BOOL create, NSString *expected) {
    NSPersistentStoreCoordinator *psc = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:m];
    NSError *error = nil;
    NSPersistentStore *s = [psc addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:url
        options:create ? nil : @{NSReadOnlyPersistentStoreOption:@YES} error:&error];
    if (!s) NSLog(@"store error %@",error);
    assert(s);
    NSManagedObjectContext *ctx = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    ctx.persistentStoreCoordinator = psc;
    if (create) {
        NSManagedObject *obj = [NSEntityDescription insertNewObjectForEntityForName:@"Sample" inManagedObjectContext:ctx];
        [obj setValue:expected forKey:@"field0"];
        assert([ctx save:&error]);
    }
    assert([[row(ctx) valueForKey:@"field0"] isEqual:expected]);
    [ctx reset];
    assert([psc removePersistentStore:s error:&error]);
}

static NSManagedObjectModelReference *ref(NSManagedObjectModel *model) {
    return [[NSManagedObjectModelReference alloc] initWithModel:model versionChecksum:model.versionChecksum];
}

int main(void) {
    @autoreleasepool {
        NSMigrationStage *stage = [NSMigrationStage new];
        assert([stage.label isEqual:@""]);
        assert([NSPersistentStoreStagedMigrationManagerOptionKey isEqual:@"NSPersistentStoreStagedMigrationManagerOptionKey"]);
        NSFileManager *fm = NSFileManager.defaultManager;
        NSURL *dir = [fm.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
        assert([fm createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:NULL]);
        NSURL *source = [dir URLByAppendingPathComponent:@"source.sqlite"];
        NSManagedObjectModel *a = model(1), *b = model(2), *c = model(3);
        assert([[NSManagedObjectModel new].versionChecksum isEqual:@"47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU="]);
        store(a,source,YES,@"original");
        NSLightweightMigrationStage *light = [[NSLightweightMigrationStage alloc]
            initWithVersionChecksums:@[a.versionChecksum,b.versionChecksum]];
        NSCustomMigrationStage *custom = [[NSCustomMigrationStage alloc]
            initWithCurrentModelReference:ref(b) nextModelReference:ref(c)];
        __block unsigned calls = 0;
        custom.willMigrateHandler = ^BOOL(NSStagedMigrationManager *m, NSCustomMigrationStage *s, NSError **err) {
            assert(s == m.stages.lastObject && m.container.managedObjectModel == b);
            [row(m.container.viewContext) setValue:@"before" forKey:@"field0"];
            ++calls;
            return YES;
        };
        custom.didMigrateHandler = ^BOOL(NSStagedMigrationManager *m, NSCustomMigrationStage *s, NSError **err) {
            assert(m.container.managedObjectModel == c);
            NSManagedObject *obj = row(m.container.viewContext);
            assert([[obj valueForKey:@"field0"] isEqual:@"before"]);
            [obj setValue:@"after" forKey:@"field0"];
            ++calls;
            return YES;
        };
        NSStagedMigrationManager *mgr = [[NSStagedMigrationManager alloc] initWithMigrationStages:@[light,custom]];
        NSError *e = nil;
        assert(![mgr encoreMigrateCopyOfStore:source usingModels:(@[a,c,b]) error:&e] && e && !calls);
        NSManagedObjectModelReference *bad = [[NSManagedObjectModelReference alloc]
            initWithModel:b versionChecksum:a.versionChecksum];
        NSCustomMigrationStage *invalid = [[NSCustomMigrationStage alloc]
            initWithCurrentModelReference:bad nextModelReference:ref(c)];
        NSStagedMigrationManager *rejected = [[NSStagedMigrationManager alloc] initWithMigrationStages:@[light,invalid]];
        e = nil;
        assert(![rejected encoreMigrateCopyOfStore:source usingModels:(@[a,b,c]) error:&e]);
        assert([e.localizedDescription containsString:@"checksum mismatch"]);
        e = nil;
        NSURL *result = [mgr encoreMigrateCopyOfStore:source usingModels:(@[a,b,c]) error:&e];
        if (!result) NSLog(@"migration error %@",e);
        assert(result && !mgr.container && calls == 2);
        store(c,result,NO,@"after");
        assert([fm removeItemAtURL:result.URLByDeletingLastPathComponent error:NULL]);
        custom.didMigrateHandler = ^BOOL(NSStagedMigrationManager *m, NSCustomMigrationStage *s, NSError **err) {
            *err = [NSError errorWithDomain:@"test" code:42 userInfo:nil];
            return NO;
        };
        assert(![mgr encoreMigrateCopyOfStore:source usingModels:(@[a,b,c]) error:&e]);
        assert(e.code == 42 && !mgr.container && calls == 3);
        store(a,source,NO,@"original");
        assert([fm removeItemAtURL:dir error:NULL]);
        puts("Core Data: 3 versions, ordered callbacks, invalid plan, failed handler and source preservation passed");
    }
}
