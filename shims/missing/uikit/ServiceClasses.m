// CoreML, PassKit and Network additions of iOS 17/18. Foundation only, so none of those frameworks is linked.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#define RUNTIME(name) __attribute__((objc_runtime_name(#name), visibility("default")))
#define EXPORT __attribute__((visibility("default"), used))

// CoreML. MLAllComputeDevices() (Constants.m) lists none, so instances only come from the app itself.
RUNTIME(MLNeuralEngineComputeDevice)
@interface EncoreNeuralEngineDevice : NSObject
@end
@implementation EncoreNeuralEngineDevice
- (NSInteger)totalNeuralEngineCoreCount { return 0; }
@end

// PassKit identity verification: the descriptor can be built, but iOS 16 cannot request this document.
RUNTIME(PKIdentityNationalIDCardDescriptor)
@interface EncoreNationalIDDescriptor : NSObject {
    NSMutableArray *_elements;
    NSMapTable *_intents;
}
@property (nonatomic, copy) NSString *regionCode;
@end
@implementation EncoreNationalIDDescriptor
- (instancetype)init {
    if ((self = [super init])) {
        _elements = [NSMutableArray array];
        _intents = [NSMapTable strongToStrongObjectsMapTable];
    }
    return self;
}
- (NSArray *)elements { return [_elements copy]; }
- (void)addElements:(NSArray *)elements withIntentToStore:(id)intent {
    for (id element in elements) {
        [_elements addObject:element];
        if (intent) [_intents setObject:intent forKey:element];
    }
}
- (id)intentToStoreForElement:(id)element { return [_intents objectForKey:element]; }
@end

// Network proxy configurations (iOS 17). iOS 16 has nothing that accepts one (no
// WKWebsiteDataStore.proxyConfigurations), so it records what it was given and routes nothing.
@interface EncoreProxyConfig : NSObject
@property (nonatomic, strong) id endpoint, tlsOptions;
@property (nonatomic, strong) NSMutableArray<NSString *> *matchDomains, *excludedDomains;
@end
@implementation EncoreProxyConfig
@end

EXPORT __attribute__((ns_returns_retained)) id nw_proxy_config_create_http_connect(id endpoint, id tlsOptions) {
    EncoreProxyConfig *config = [EncoreProxyConfig new];
    config.endpoint = endpoint;
    config.tlsOptions = tlsOptions;
    config.matchDomains = [NSMutableArray array];
    config.excludedDomains = [NSMutableArray array];
    return config;
}

static void append(id config, NSString * (^domain)(void), BOOL excluded) {
    if (![config isKindOfClass:EncoreProxyConfig.class]) return;
    NSString *value = domain();
    EncoreProxyConfig *proxy = config;
    if (value) [excluded ? proxy.excludedDomains : proxy.matchDomains addObject:value];
}

EXPORT void nw_proxy_config_add_match_domain(id config, const char *domain) {
    append(config, ^{ return domain ? [NSString stringWithUTF8String:domain] : nil; }, NO);
}

EXPORT void nw_proxy_config_add_excluded_domain(id config, const char *domain) {
    append(config, ^{ return domain ? [NSString stringWithUTF8String:domain] : nil; }, YES);
}
