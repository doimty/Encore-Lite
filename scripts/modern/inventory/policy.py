"""Port / keep policy for the EncoreModern inventory.

The rule (verified on device): iOS 27 code that only works in-process may be
ported into the iOS 16 app process; anything that talks to an iOS 16 system
daemon (XPC / mach services / WindowServer-ish backends) or that is part of the
core runtime must stay the iOS 16 build, and whatever the ported code imports
from it that iOS 16 lacks becomes the "seam".

decide() below applies, in order:

 1. SEEDS                        -> port (the task's roots)
 2. KEEP_RULES (explicit)        -> keep, with the rule's category + reason
 3. absent from the iOS 16 cache -> port (in-process) or port-daemon-stub
                                    (if IPC evidence says it needs a daemon
                                    that does not exist on iOS 16)
 4. present on iOS 16:
      a. strong IPC evidence                      -> keep (daemon-facing)
      b. no ported image imports a symbol that
         the iOS 16 build lacks                   -> keep (iOS 16 build is enough)
      c. loaded by a stock UIKit app on iOS 16
         (baseline) -> a second copy would dual-load -> keep, seam the gap
      d. otherwise (in-process, not always loaded, iOS 16 lacks imported
         symbols)                                 -> port
 5. PORT_OVERRIDES / KEEP_OVERRIDES (hand decisions, each with a reason,
    applied last so a reviewer can see exactly where judgement overrode data)
"""
import re

SEEDS = [
    '/System/Library/Frameworks/SwiftUI.framework/SwiftUI',
    '/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore',
    '/System/Library/PrivateFrameworks/AttributeGraph.framework/AttributeGraph',
]

# (regex on install path, category, reason)
KEEP_RULES = [
    (r'^/usr/lib/(libSystem\.B|libobjc\.A|libc\+\+(abi)?\.1?|libc\+\+\.1|libdyld|libdispatch|libxpc|libz\.1|libicucore\.A|'
     r'libMobileGestalt|libAccessibility|libsqlite3)\.dylib$|^/usr/lib/system/|^/usr/lib/libc\+\+',
     'core-runtime', 'libSystem/libobjc/libc++/dyld family and C support libraries: core runtime, '
                     'ABI-coupled to dyld and the kernel, never ported'),
    (r'^/System/Library/Frameworks/(CoreFoundation|Foundation)\.framework/',
     'core-runtime', 'CoreFoundation/Foundation: iOS 16 daemons (cfprefsd, lsd, ...) and every kept framework '
                     'share their object model; ported code must see one copy'),
    (r'^/usr/lib/swift/(libswiftCore|libswift_Concurrency|libswift_StringProcessing|libswift_RegexParser|'
     r'libswiftDispatch|libswiftObjectiveC|libswiftCoreFoundation|libswiftDarwin|libswiftFoundation|libswift_Differentiation|'
     r'libswiftos|libswiftUniformTypeIdentifiers|libswiftsimd|libswiftCoreGraphics|libswiftQuartzCore|libswiftUIKit)\.dylib$',
     'swift-runtime', 'Swift runtime / overlays bound to kept frameworks: a second runtime copy would split '
                      'type metadata caches; the gap is the seam'),
    (r'^/System/Library/(Private)?Frameworks/(UIKit|UIKitCore|QuartzCore|CoreGraphics|CoreText|ImageIO|CoreImage|CoreVideo|'
     r'CoreMedia|Metal|IOSurface|IOKit|CoreServices|MobileCoreServices|CFNetwork|Security|SystemConfiguration|'
     r'CoreAudio|AudioToolbox|AVFoundation|AVFAudio|MediaToolbox|VideoToolbox|CoreMotion|CoreLocation|'
     r'CoreBluetooth|UserNotifications|BackgroundTasks|Accelerate|vImage)\.framework/',
     'system-daemon-facing', 'Public system framework backed by iOS 16 daemons (WindowServer/backboardd, fontd, '
                             'mediaserverd, lsd, ...): must be the iOS 16 build'),
    (r'^/System/Library/PrivateFrameworks/(RunningBoardServices|FrontBoardServices|BackBoardServices|BaseBoard|'
     r'BacklightServices|UIKitServices|GraphicsServices|SpringBoardServices|SpringBoardUIServices|LaunchServices|'
     r'AXRuntime|AccessibilityUtilities|AXCoreUtilities|FrontBoard|BoardServices|IOMobileFramebuffer|'
     r'CoreAnalytics|AggregateDictionary|MobileAsset|TCC|PowerLog|ProtocolBuffer|CoreDuet|CoreSymbolication)\.framework/',
     'system-daemon-facing', 'Private client of an iOS 16 system daemon (runningboardd, SpringBoard, backboardd, ...)'),
    (r'^/System/Library/Frameworks/Accessibility\.framework/',
     'system-daemon-facing', 'Accessibility client of axserver/AccessibilityUIServer'),
]

# keep (with a seam) instead of porting when the iOS 16 build lacks at most this many imported symbols
SEAM_MAX = 4

# hand decisions (applied last). path -> (status, reason)
OVERRIDES = {}


def match_keep(path):
    for rx, cat, why in KEEP_RULES:
        if re.search(rx, path):
            return cat, why
    return None


# IPC evidence strength -------------------------------------------------------
STRONG_C = re.compile(r'^_(xpc_connection_create(_mach_service|_from_endpoint)?|bootstrap_(look_up\w*|check_in\w*|'
                      r'register\w*|subset)|xpc_pipe_\w+|launch_msg|mach_service\w*|_xpc_\w*create\w*)$')
STRONG_OBJC = re.compile(r'^(NSXPC(Connection|Listener|ListenerEndpoint)|BSServiceConnection\w*|BSMachService\w*|'
                         r'BSXPC\w*|RBS\w*|FBS\w*|BKS\w*|LS(ApplicationProxy|ApplicationWorkspace|Bundle\w*)|'
                         r'_UIRemote\w+|CARSessionConfiguration)$')


def ipc_strength(info):
    """('strong'|'weak'|'none', reasons[])"""
    strong = [n for n in info.get('ipc_c', []) if STRONG_C.match(n)]
    strong += [n for n in info.get('ipc_objc', []) if STRONG_OBJC.match(n)]
    sel = [s for s in info.get('ipc_sel', []) if 'MachServiceName' in s or 'serviceConnection' in s]
    if strong or sel:
        return 'strong', strong + sel
    if info.get('ipc_c') or info.get('ipc_objc') or info.get('ipc_sel'):
        return 'weak', info.get('ipc_c', []) + info.get('ipc_objc', []) + info.get('ipc_sel', [])
    return 'none', []


# --------------------------------------------------------------------------------------
# Difficulty estimates for seam clusters.
#   trivial   : constants / typed-malloc style wrappers; define the symbol, value copied or defaulted
#   stub      : can return a neutral value (nil / 0 / SDR / empty) with graceful degradation
#   mechanical: thin Swift/C wrappers or aliases over APIs that already exist on iOS 16
#   real      : new type / class / behaviour that must be written (UIKit, CoreText, Foundation semantics)
#   runtime   : Swift runtime / concurrency / stdlib ABI work (metadata, executors, layout strings)
# Rules are ordered; first regex match on "provider|cluster" wins. They are judgement, derived from the
# symbol names; each note says what the work is.
# --------------------------------------------------------------------------------------
CLUSTER_RULES = [
    (r'UIKit\|swift:UIKit\.(UIHostingViewBase|UICorePlatformViewHost|UIPlatformHitTestingManagedView|'
     r'UITextInputLayoutControllerBridge|UICoreViewControllerProvider|UICoreTraitCollectionResolutionOptions|'
     r'_UIScrollEdgeEffectContainerProxy)',
     'real', 'iOS 27 UIKit ships the SwiftUI hosting layer itself (UIHostingViewBase, platform view host, text-input '
             'layout bridge). Must be re-implemented as an EncoreModern UIKit shim (module name UIKit) on top of '
             'iOS 16 UIView/CADisplayLink/CATransaction; this is the single biggest seam cluster.'),
    (r'UIKit\|swift:UIKit\.(UITrait\w*|UIMutableTraits|UITraitOverrides|_UITrait\w*)|UIKit\|swift:__C\.(UITraitCollection|'
     r'UIViewController|UIWindowScene|UIPresentationController|UIView)$',
     'real', 'iOS 17+ trait API (UITraitDefinition / UITraitOverrides / UIMutableTraits and trait-override '
             'accessors on views/controllers/scenes): needs a trait-resolution engine; check shims/ for an existing '
             'iOS 17 backport before writing.'),
    (r'UIKit\|swift:UIKit\.(UIListContentConfiguration|UICellConfigurationState|UICellAccessory|'
     r'UIListSeparatorConfiguration|UIBackgroundConfiguration|UIViewConfigurationState|UIContentView|'
     r'UIContentConfiguration|UICollectionLayoutListConfiguration)|UIKit\|swift:__C\.(UICollectionViewCell|'
     r'UICollectionViewListCell|UITableViewCell|UITableViewHeaderFooterView|UIButton)',
     'mechanical', 'Swift-only overlay API (content/background configurations, cell accessories, UIButton.Configuration '
                   'sugar) over ObjC classes that exist on iOS 16 (UIListContentConfiguration since iOS 14): '
                   'wrappers compiled with -module-name UIKit.'),
    (r'UIKit\|swift:Foundation\.AttributeScopes|CoreText\|swift:Foundation\.(AttributeScopes|AttributedString)|'
     r'Foundation\|swift:Foundation\.AttributeScopes',
     'mechanical', 'AttributedStringKey declarations for UIKit/CoreText attribute scopes (Swift structs + conformances + '
                   'nominal descriptors): small pure-Swift types, but must be compiled under the original module '
                   'names and attribute names must map onto NSAttributedString keys that iOS 16 honours.'),
    (r'QuartzCore\|c:(kCA|CADynamic|CATone|kCASDF)',
     'trivial', 'NSString/NSNumber constants (CAFilter names, SDF layer keys, dynamic-range/tone-map modes). '
                'Defining them is trivial; iOS 16 CoreAnimation silently ignores filter types it does not know, so '
                'effects degrade visually (glass/variable blur/EDR).'),
    (r'CoreUI\|c:CUIVector', 'trivial', 'Vector-glyph weight/size constants (floats): define with the iOS 27 values.'),
    (r'CoreUI\|objc:CUIVectorGlyphLayer', 'stub', 'Class backing variable-weight SF Symbol rendering; stub subclass of CALayer '
                                                    'renders nothing (symbols fall back to static glyph).'),
    (r'(UIKit|UIFoundation|CoreText|CoreGraphics|UIKitServices)\|c:(UIText|UIBar|UIMenu|UIAccessibility|UIDocument|NSText|'
     r'kCT|kCG|UISSystem)', 'trivial', 'String/enum constants; copy values from the iOS 27 image.'),
    (r'CoreGraphics\|c:(CGColor|CGImage|CGContext)', 'stub', 'EDR/HDR headroom queries: return 1.0 (SDR) / no-op setters; '
                                                              'CGColorSpaceCopyFromIOSurface-style helpers are mechanical.'),
    (r'CoreGraphics\|swift:', 'mechanical', 'Swift overlay conformances/extensions on CG types (CGSize/CGRect Hashable, '
                                              'CGPath quad curve, CGPathFillRule): tiny pure-Swift additions.'),
    (r'CoreText\|c:CT(Line|Font)', 'real', 'New CoreText entry points (line decorations, attribute overrides, tallest text-style '
                                            'language): need CoreText internals; approximate with existing CTLine/CTFont '
                                            'calls or fall back to default layout.'),
    (r'libSystem\|c:malloctype', 'trivial', 'malloc_type_* (typed malloc, iOS 17+): forward to malloc/calloc/free.'),
    (r'libswiftCore\|c:swiftcvw', 'runtime', 'Layout-string value witnesses (swift_cvw_*, Swift 5.9+): port '
                                              'LayoutStringMetadata/Interpreter from the open-source runtime or '
                                              'rewrite the importer to avoid layout strings; self-contained but hard.'),
    (r'libswiftCore\|c:swiftget', 'runtime', 'Runtime metadata entry points (fixed-array/InlineArray metadata, opaque-type '
                                              'conformance2): need runtime-internal metadata construction.'),
    (r'libswift_Concurrency\|c:swifttask', 'runtime', 'Task entry points (immediate tasks, deinit-on-executor, cancellation '
                                                      'flags): need concurrency-runtime internals.'),
    (r'libswift_Concurrency\|', 'runtime', 'Swift 6 executor/task-executor/isolation APIs on the iOS 16 concurrency runtime: '
                                            'protocol requirements + dispatch thunks must be provided consistently with '
                                            'the runtime; hard.'),
    (r'libswiftCore\|swift:Swift\.(Array|ContiguousArray|_ArrayBuffer)$',
     'mechanical', 'Generic pre-specializations of Array/ContiguousArray for AnyObject: forward to the unspecialized '
                   'generic entry points.'),
    (r'libswiftCore\|swift:Swift\.(RangeSet|DiscontiguousSlice|InlineArray|Int128|UInt128|\w*(Coding|Container)\w*)',
     'real', 'Swift 6 stdlib additions (RangeSet, DiscontiguousSlice, InlineArray, Int128 coding requirements): pure-Swift '
             'but must be compiled as module Swift with identical mangling/ABI; moderate-to-hard.'),
    (r'libswiftCore\|', 'real', 'Swift stdlib / runtime additions missing from the iOS 16 libswiftCore.'),
    (r'Foundation\|swift:Foundation\.(Date|DiscreteFormatStyle|Predicate\w*|ProgressManager|Subprogress)|'
     r'Foundation\|swift:Swift\.Duration|Foundation\|swift:Foundation\.Attributed\w+|Foundation\|swift:Foundation\.'
     r'(AttributeContainer|DiscontiguousAttributedSubstring)',
     'real', 'swift-foundation additions (Date.FormatStyle attributed styles, Duration format styles, #Predicate '
             'expressions, AttributedString views, ProgressManager): pure Swift, can be compiled from swift-foundation '
             'sources as module Foundation, but large and ABI-sensitive.'),
    (r'Foundation\|', 'real', 'Foundation Swift API additions.'),
    (r'DataDetection\|', 'mechanical', 'DataDetector.Match/Options Swift wrapper over DDScanner/DDScannerResult which exist on '
                                        'iOS 16: re-implement the wrapper types.'),
    (r'SFSymbols\|', 'trivial', 'Generated symbol-order / nofill-to-fill tables: return arrays (empty or copied from the iOS 27 '
                                 'data) from the getters.'),
    (r'Accessibility\|', 'mechanical', 'AccessibilityNotification.* Swift wrappers over UIAccessibilityPostNotification.'),
    (r'UIKit\|swift:(UIKit\.(UISceneConnectionOption\w*|UISceneSessionActivationRequest|UIBarMinimization|'
     r'UIPointerEffect|UIPointerShape|_UIBarButtonItemMetrics|UIWindowSceneProminentPlacement)|__C\.(UIBarButtonItem\w*|'
     r'UINavigationItem|UISlider|UITextField|UITextItemMenuConfiguration|UITextFormattingViewController|UIImage|'
     r'UIPointerRegion|UISceneConnectionOptions|UITabBarControllerSidebar|UIPasteControlConfiguration)|'
     r'SwiftUI\.EnvironmentValues|Foundation\.IndexPath)',
     'mechanical', 'Small Swift overlay additions on existing UIKit classes (iOS 17-26 API: scene options, pointer shapes, '
                   'bar button items, slider track configuration, ...); many can map to existing iOS 16 ObjC API or '
                   'degrade (iOS 26 glass/minimization APIs are no-ops).'),
    (r'UIKit\|objc:', 'stub', 'ObjC class absent on iOS 16 (e.g. UIDocumentViewController): a stub subclass of the nearest '
                               'iOS 16 superclass satisfies class lookup; behaviour only matters if the app uses it.'),
    (r'UIKit\|c:', 'trivial', 'Constants / small C helpers in UIKit.'),
    (r'UIKit\|swift:', 'mechanical', 'Swift overlay additions in UIKit.'),
]


def estimate(cluster, provider, rows):
    """(difficulty, note) for a seam cluster (ordered regex rules over 'provider|cluster')."""
    key = provider + '|' + cluster
    for rx, diff, note in CLUSTER_RULES:
        if re.search(rx, key):
            return diff, note
    kinds = {r['kind'] for r in rows}
    if kinds <= {'data'}:
        return 'trivial', 'Constants.'
    if kinds <= {'objc-class', 'objc-metaclass', 'objc-ivar'}:
        return 'stub', 'ObjC class(es) absent on iOS 16: stub subclass.'
    if kinds <= {'function'}:
        return 'stub', 'C functions: stub or forward to an iOS 16 equivalent (unclassified).'
    return 'real', 'Unclassified: new Swift/ObjC API surface.'
