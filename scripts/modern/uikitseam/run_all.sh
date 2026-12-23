#!/bin/bash
# Re-run the UIKit seam analysis (docs/modern/uikit-seam.md). Needs the inputs described in the doc under
# /tmp/uikitseam (UIKitCore 27 extract, selector map, class-dump headers, stub island listing) and /tmp/h27/x.
set -euo pipefail
cd "$(dirname "$0")/../../.."
S=scripts/modern/uikitseam
for lib in UIKit QuartzCore CoreText UIFoundation Foundation; do python3 -I $S/01_missing_symbols.py $lib; done
python3 -I $S/02_build_objc_index.py
python3 -I $S/03_selectors.py
python3 -P $S/04_xrefs.py         # python3 -P: needs numpy from the user site
python3 -I $S/05_hooks.py
python3 -P $S/08_cluster.py
python3 -P $S/09_export_tables.py
# optional feasibility closures (Swift types carved out of UIKitCore 27)
python3 -P $S/07_closure.py hosting_all 'UIKit\.(UIHostingViewBase|UICorePlatformViewHost|UIPlatformHitTestingManagedView|UICoreViewControllerProvider|UICoreSafeAreaHelper|UICoreHostingKeyboardTrackingElement|_UIGestureRecognizerContainerFactory|_UIComponentGestureRecognizerFactory|UICorePlatformColorDefinition|UICoreTraitCollectionResolutionOptions|UIPlatformHitTestingContext|UITextInputLayoutControllerBridge)'
python3 -P $S/07_closure.py list_cfg 'UIKit\.(UIListContentConfiguration|UIBackgroundConfiguration|UICellConfigurationState|UIViewConfigurationState|UICollectionLayoutListConfiguration|UIListSeparatorConfiguration)'
# API surface of individual UIKitCore 27 Swift functions, e.g.:
#   python3 -P $S/06_summarize_funcs.py 'UIKit\.UIHostingViewBase\.(setUp|layoutSubviews)'
