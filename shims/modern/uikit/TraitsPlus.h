// Bridging header for the modern trait seam (TraitsPlus.swift compiled together with shims/trait-storage/Traits.swift
// as module UIKit). Includes the existing Traits.h and adds the private UIKit 27 ObjC value types SwiftUI 27 names.
#import "../../trait-storage/Traits.h"
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, _UIHDRHeadroomUsage) { _UIHDRHeadroomUsageDefault = 0, _UIHDRHeadroomUsageHigh = 1 };
typedef NS_ENUM(NSInteger, UISceneCaptureState) { UISceneCaptureStateUnspecified = -1, UISceneCaptureStateInactive = 0, UISceneCaptureStateActive = 1 };
typedef NS_ENUM(NSInteger, UINavigationItemTitleAlignment) { UINavigationItemTitleAlignmentAutomatic = 0, UINavigationItemTitleAlignmentLeading = 1, UINavigationItemTitleAlignmentCenter = 2 };
typedef NS_ENUM(NSInteger, _UIWindowSceneActivationInteractionPolicy) { _UIWindowSceneActivationInteractionPolicyDefault = 0 };
typedef NS_ENUM(NSInteger, _UIUserInterfacePresentationSemanticContext) { _UIUserInterfacePresentationSemanticContextUnspecified = 0 };
@interface UITraitCollection (EncoreEnvironmentWrapper)
+ (UITraitCollection *)_traitCollectionWithEnvironmentWrapper:(NSObject *)wrapper;
@end
NS_ASSUME_NONNULL_END
