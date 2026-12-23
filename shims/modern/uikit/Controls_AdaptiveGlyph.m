// Controls slice: neutral stand-in for NSAdaptiveImageGlyph (an iOS 18 UIFoundation class).
//
// SwiftUI 27 imports _OBJC_CLASS_$_NSAdaptiveImageGlyph, and the Swift AttributedString.AdaptiveImageGlyph
// bridge (Controls_AdaptiveGlyph.swift) constructs and reads instances. iOS 16 cannot render adaptive
// glyphs, so the class only carries its image data, identifier and description.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Controls.h"

@implementation NSAdaptiveImageGlyph {
    NSData *_imageContent;
    NSString *_contentIdentifier;
    NSString *_contentDescription;
}

- (instancetype)initWithImageContent:(NSData *)imageContent {
    if ((self = [super init])) {
        _imageContent = [imageContent copy] ?: [NSData data];
        _contentIdentifier = [[NSUUID UUID] UUIDString];
        _contentDescription = @"";
    }
    return self;
}

// SPI used by SwiftUICore (-[NSAdaptiveImageGlyph initWithCTAdaptiveImageGlyph:]): no CTAdaptiveImageGlyph exists on iOS 16.
- (instancetype)initWithCTAdaptiveImageGlyph:(id)glyph {
    return [self initWithImageContent:[NSData data]];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSData *content = [coder decodeObjectOfClass:[NSData class] forKey:@"imageContent"];
    if ((self = [self initWithImageContent:content])) {
        _contentIdentifier = [[coder decodeObjectOfClass:[NSString class] forKey:@"contentIdentifier"] copy] ?: _contentIdentifier;
        _contentDescription = [[coder decodeObjectOfClass:[NSString class] forKey:@"contentDescription"] copy] ?: @"";
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_imageContent forKey:@"imageContent"];
    [coder encodeObject:_contentIdentifier forKey:@"contentIdentifier"];
    [coder encodeObject:_contentDescription forKey:@"contentDescription"];
}

+ (BOOL)supportsSecureCoding { return YES; }

- (id)copyWithZone:(NSZone *)zone { return self; }

- (NSData *)imageContent { return _imageContent; }
- (NSString *)contentIdentifier { return _contentIdentifier; }
- (NSString *)contentDescription { return _contentDescription; }

+ (id)contentType {
    // UTType for the glyph payload (HEICS). Looked up by name: this file does not link UniformTypeIdentifiers.
    Class type = NSClassFromString(@"UTType");
    SEL make = NSSelectorFromString(@"typeWithIdentifier:");
    if (type && [type respondsToSelector:make]) {
        id (*send)(Class, SEL, NSString *) = (void *)[type methodForSelector:make];
        return send(type, make, @"public.heics");
    }
    return nil;
}

- (NSUInteger)hash { return _contentIdentifier.hash; }

- (BOOL)isEqual:(id)other {
    if (other == self) return YES;
    if (![other isKindOfClass:[NSAdaptiveImageGlyph class]]) return NO;
    return [_imageContent isEqual:[(NSAdaptiveImageGlyph *)other imageContent]];
}

@end
