// Bridging header for the UIKit seam (module UIKit compiled with -import-objc-header).
// Declares C/ObjC helpers (implemented in shims/modern/uikit/*.m) that the Swift seam files call.
// Each cluster owns one header; keep declarations in your own header only.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Host.h"
#import "Cells.h"
#import "Controls.h"
#import "Scene.h"
#import "Text.h"
#import "Gaps.h"
