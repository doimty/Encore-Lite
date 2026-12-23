// Declarations of the classes in AuthenticationServicesCompat.m, for
// AuthenticationServices.swift only (the .m file uses the SDK's own).
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSInteger ASCOSEAlgorithmIdentifier NS_TYPED_EXTENSIBLE_ENUM;

@interface ASPasskeyCredentialIdentity : NSObject
- (instancetype)initWithRelyingPartyIdentifier:(NSString *)relyingPartyIdentifier
                                      userName:(NSString *)userName
                                  credentialID:(NSData *)credentialID
                                    userHandle:(NSData *)userHandle
                              recordIdentifier:(nullable NSString *)recordIdentifier NS_REFINED_FOR_SWIFT;
@end

@interface ASPasskeyCredentialRequest : NSObject
@property (nonatomic, readonly) NSArray<NSNumber *> *supportedAlgorithms NS_REFINED_FOR_SWIFT;
@end

NS_ASSUME_NONNULL_END
