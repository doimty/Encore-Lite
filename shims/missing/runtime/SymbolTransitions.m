// NSSymbolReplaceContentTransition (Symbols, iOS 17). iOS 16 cannot animate symbol replacement, so instances
// are inert values that answer the factory methods.
#import <Foundation/Foundation.h>

@interface NSSymbolReplaceContentTransition : NSObject <NSCopying, NSSecureCoding>
@end

@implementation NSSymbolReplaceContentTransition
+ (BOOL)supportsSecureCoding { return YES; }
+ (instancetype)transition { return [[self alloc] init]; }
+ (instancetype)replaceDownUpTransition { return [[self alloc] init]; }
+ (instancetype)replaceUpUpTransition { return [[self alloc] init]; }
+ (instancetype)replaceOffUpTransition { return [[self alloc] init]; }
// iOS 18's MagicReplace has no class here; the Replace fallback is what would play.
+ (id)magicTransitionWithFallback:(NSSymbolReplaceContentTransition *)fallback {
    return fallback ?: [self transition];
}
- (instancetype)transitionWithByLayer { return self; }
- (instancetype)transitionWithWholeSymbol { return self; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
@end
