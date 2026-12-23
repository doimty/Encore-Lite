// Declarations for PassKitAdditions.swift (module PassKit; the SDK's PassKit is not imported).
#import <Foundation/Foundation.h>

typedef NS_OPTIONS(NSUInteger, PKMerchantCapability) {
    PKMerchantCapability3DS = 1 << 0, PKMerchantCapabilityEMV = 1 << 1,
    PKMerchantCapabilityCredit = 1 << 2, PKMerchantCapabilityDebit = 1 << 3
};

// Defined in ServiceClasses.m.
@interface PKIdentityNationalIDCardDescriptor : NSObject
@property (nonatomic, copy, nullable) NSString *regionCode;
@end
