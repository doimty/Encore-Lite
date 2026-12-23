// Read only installed bundle metadata. The UIKit loader makes its own
// decision each launch, even if installd coalesces notifications.
#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <unistd.h>
#import "../shims/uikit/Eligibility.h"

static NSString *stringValue(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static NSDictionary *snapshot(void) {
    NSFileManager *files = NSFileManager.defaultManager;
    NSString *base = @"/var/containers/Bundle/Application";
    NSArray *containers = [files contentsOfDirectoryAtPath:base error:nil];
    if (!containers) return nil;
    int os = (int)NSProcessInfo.processInfo.operatingSystemVersion.majorVersion;
    NSMutableDictionary *apps = [NSMutableDictionary dictionary];
    for (NSString *uuid in containers) {
        if (![[NSUUID alloc] initWithUUIDString:uuid]) continue;
        NSString *folder = [base stringByAppendingPathComponent:uuid];
        for (NSString *name in [files contentsOfDirectoryAtPath:folder error:nil]) {
            if (![name.pathExtension isEqual:@"app"]) continue;
            NSString *bundle = [folder stringByAppendingPathComponent:name];
            NSString *path = [bundle stringByAppendingPathComponent:@"Info.plist"];
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:[NSURL fileURLWithPath:path] error:nil];
            NSString *identifier = stringValue(info[@"CFBundleIdentifier"]);
            NSString *type = stringValue(info[@"CFBundlePackageType"]);
            NSString *minimum = stringValue(info[@"MinimumOSVersion"]);
            NSString *exe = stringValue(info[@"CFBundleExecutable"]);
            if (!identifier.length || !minimum.length || !exe.length ||
                !encore_application_path([bundle stringByAppendingPathComponent:exe].fileSystemRepresentation)) continue;
            BOOL eligible = encore_eligible(os, identifier.UTF8String, type.UTF8String, minimum.UTF8String);
            apps[identifier] = @{@"minimum": minimum, @"eligible": @(eligible),
                                 @"build": stringValue(info[@"CFBundleVersion"]) ?: @"",
                                 @"version": stringValue(info[@"CFBundleShortVersionString"]) ?: @""};
        }
    }
    return apps;
}

static NSDictionary *previous;
static dispatch_source_t watcher;
static dispatch_source_t settle;
static void scan(void) {
    @autoreleasepool {
        NSDictionary *current = snapshot();
        if (!current) { fputs("Cannot read application container directory\n", stderr); return; }
        NSMutableSet *keys = [NSMutableSet setWithArray:current.allKeys];
        if (previous) [keys addObjectsFromArray:previous.allKeys];
        for (NSString *identifier in [keys.allObjects sortedArrayUsingSelector:@selector(compare:)]) {
            NSDictionary *old = previous[identifier], *entry = current[identifier];
            if ([old isEqual:entry] || (!previous && ![entry[@"eligible"] boolValue])) continue;
            NSString *event = !previous ? @"present" : !entry ? @"removed" : !old ? @"installed" : @"updated";
            NSDictionary *report = @{@"id": identifier, @"event": event, @"metadata": entry ?: NSNull.null};
            NSData *json = [NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingSortedKeys error:nil];
            if (json) { fwrite(json.bytes, 1, json.length, stdout); putchar('\n'); }
        }
        fflush(stdout);
        previous = current;
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc == 1) { scan(); return previous ? 0 : 1; }
        if (argc != 2 || strcmp(argv[1], "--watch")) return 2;
        // The installer replaces a UUID container on updates. Wait for
        // staging to finish before comparing, even after a burst of writes.
        int fd = open("/var/containers/Bundle/Application", O_EVTONLY | O_CLOEXEC);
        if (fd < 0) return 3;
        watcher = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, fd,
            DISPATCH_VNODE_WRITE | DISPATCH_VNODE_RENAME | DISPATCH_VNODE_DELETE, dispatch_get_main_queue());
        settle = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        if (!watcher || !settle) { close(fd); return 3; }
        dispatch_source_set_event_handler(settle, ^{ scan(); });
        dispatch_source_set_event_handler(watcher, ^{
            if (dispatch_source_get_data(watcher) & (DISPATCH_VNODE_DELETE | DISPATCH_VNODE_RENAME)) exit(4);
            dispatch_source_set_timer(settle, dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC),
                                      DISPATCH_TIME_FOREVER, 50 * NSEC_PER_MSEC);
        });
        dispatch_resume(settle);
        dispatch_resume(watcher);
        scan();
        if (!previous) return 1;
        dispatch_main();
    }
}
