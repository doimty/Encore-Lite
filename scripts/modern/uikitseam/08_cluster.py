#!/usr/bin/env python3
"""Assign every gap item (missing symbol, gap selector, missing hook) to a feature cluster.

Inputs : build/modern/uikitseam/missing_{UIKit,QuartzCore,CoreText,UIFoundation,Foundation}.tsv,
         selectors.json (+xrefs.json), hooks.json, xrefs.json
Output : build/modern/uikitseam/clusters.json  {cluster: {symbols:[...], selectors:[...], hooks:[...], ...}}
         build/modern/uikitseam/clusters.tsv   one line per item: cluster, kind, name, demangled/detail, size, referencing funcs
Rules are ordered; first match wins.  Run with python3 -P (reads /tmp/uikitseam/x27/UIKitCore for sizes).
"""
import bisect
import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from machoobjc import Macho, exports  # noqa: E402

OUT = ROOT / 'build/modern/uikitseam'

# (cluster id, regex over "<demangled or name>")  first match wins
RULES = [
    ('hosting', r'UIHostingViewBase|UICorePlatformViewHost|UICoreViewControllerProvider|UICoreTraitCollectionResolution|UICorePlatformBridged|UITraitBridgedEnvironmentKey|coreGetBridgedValue|coreSetBridgedValue|coreInheritedTraitCollection|coreResolved|currentUIViewTransaction|uiViewAnimation|bridgedAnimation|UICoreSafeAreaHelper|UICorePlatformColorDefinition'),
    ('hittest', r'UIPlatformHitTesting|_UIHitTestContext|UICurrentHitTestContext|hitTestWithContext|GestureRecognizerContainer|_canBePreventedBy|__canPrevent|__requiresGesture|_canBeCancelledByGesture'),
    ('traits', r'UITraitOverrides|UIMutableTraits|UITraitDefinition|UITrait\w+|UITraitCollection|unregisterForTraitChanges|_UICustomRawRepresentableTraitDefinition|_headroomUsage|sceneCaptureState|systemPrefersReducedResourceUsage|SystemPrefersReducedResourceUsage|_activationInteractionPolicy|_UITraitWindowSceneActivationInteractionPolicy|objectForTrait|forTrait|ForTrait|splitViewControllerLayoutEnvironment|tabAccessoryEnvironment|listEnvironment|navigationTitleAlignment|imageDynamicRange|typesettingLanguage|_UITraitOverrides'),
    ('textinput', r'UITextInputLayoutControllerBridge|selectedRanges|_NSTextRangeFromNSRange|_attributesForApplyingFormattingModification|intelligenceCursor|preferKeyboardInput|allowedTypingAttributes|setRequiresCTLineRef|layoutFragmentWithKeyframe|renderingAttributeOverrides|_willDrawContentOfSurface|_setNeedsFrameUpdateForCustomRendering|_showWithBounds|writingTools|WritingTools|inlinePrediction|mathExpression|grammarChecking|supportsAdaptiveImageGlyph|insertAdaptiveImageGlyph|insertInputSuggestion|conversationContext|allowsNumberPadPopover|truncatedRanges|spansAllLines|baselineInterval|isFullyJustified|horizontalAlignment|secondaryLineBreakMode|TextCorrectionMarker|markedText|MarkedText|_adjustFontForTypesettingLanguage|_shouldInvalidateLayoutForLinkAttributesChange|_setCollectorInteraction'),
    ('attrscope', r'AttributeScopes|AdaptiveImageGlyph|NSAdaptiveImageGlyph|imageContent'),
    ('textfmt', r'UITextFormatting|TextFormattingViewController'),
    ('textitem', r'UITextItem|TextItem|_UITextItem'),
    ('list', r'UICollectionLayoutListConfiguration|UIListContentConfiguration|UIBackgroundConfiguration|UICellConfigurationState|UIViewConfigurationState|UIConfigurationState|UIContentConfiguration|UIContentView|UICellAccessory|UIListSeparatorConfiguration|_bridgedConfigurationState|_bridgedUpdateConfigurationUsingState|_listLayoutItemMaxWidth|_listCell|_defaultListContent|IndexPath|_collectionView:|_deselect(Items|Rows)AtIndexPaths|UIListContentView'),
    ('scene', r'UISceneConnectionOptionDefinition|UISceneSessionActivationRequest|UIWindowScenePlacement|UIWindowSceneProminentPlacement|UISceneAccessory|UISceneClosureConfirmation|UIMainMenuSystem|AssistiveAccess|UIWindowSceneActivationConfiguration|UISceneConnectionOptions|sceneAccessory|SceneAccessory|closureConfirmation|ClosureConfirmation|_initWithConfiguration:sceneDelegateWrapper|_initWithRole|_internalConfigurationWithRole|systemProtectionManager|_sceneRegionsDidChange|UISceneConfiguration|SceneSession|isUserAuthenticationEnabled|_setOverrideBuildConfiguration|_compatibilityConfiguration|sharedSystem'),
    ('document', r'UIDocumentViewController|UIDocumentCreationIntent|documentDidOpen|launchOptions|UIDocumentViewControllerLaunchOptions|createDocumentAction|BrowserViewController|ForegroundAccessory|BackgroundAccessory|setSecondaryMenu|setPrimaryMenu|setSecondaryAction|DocumentTargetView|OverridePasteActionUTTypes|navigationItemDidUpdate'),
    ('tabs', r'UITab\b|UITabGroup|UISearchTab|UITabAccessory|UITabBarController|UITabBarControllerSidebar|_UITabBarItemTitleStyle|_isInSidebarTransition|_prefersTabBarPresentation|tabBarMinimizeBehavior|setBottomAccessory|setProminentTabIdentifier|setBottomBarView|setNavigationOverflowItems|selectedTab|selectedChild|displayOrderIdentifiers|isCollapsedByDefault|allowsReordering|allowsHiding|hasVisiblePlacement|setTabs|\btabs\b|sidebarActions|setSidebarActions|preferredPlacement|setPreferredPlacement|_resetViewController|initWithTabs|initWithTitle:image:identifier:viewControllerProvider|customizationIdentifier'),
    ('barbutton', r'UIBarMinimization|_UIBarButtonItemMetrics|UIBarButtonItem|_isPaddingRemoved|_setPaddingRemoved|PaddingRemoved|UIBarButtonItemGroup|UIBarButtonItemVisibilityPriority|setMinorLengthFlexible|setVisibilityPriority|setHidesSharedBackground|_initializeSystemItem|UINavigationItem|_UINavigationItemProxy|_largeTitleView|_setLargeTitleView|largeSubtitleView|setLargeSubtitleView|subtitleView|setSubtitleView|searchBarPlacement|SearchBarVisibilityWhenScrolling|transferPropertiesFromItem|UISearchController|_UISearchSuggestionItemGroup|_setSearchSuggestionGroups|UISearchBar|_setTitleControlHidden|UINavigationBarAppearance|setToolbarIntegration|_showcaseView|_resetHidesNavigationBarDuringPresentation|_setClearAsCancelButtonVisibilityWhenEmpty|_setUsesSearchSuggestionsMenuForStackedSearch|_overrideInlineInactiveWidth|_setOverrideInlineInactiveWidth|automaticallyActivatesSearch|setTitleAlignment|setAttributedTitle|titleAlignment|UINavigationController'),
    ('scrolledge', r'ScrollEdgeEffect|_UIScrollPocket|ScrollPocket|EdgeEffect|_hiddenPocketEdges|_setHiddenPocketEdges|_pocketsEnabled|_setPocketsEnabled|_uiScrollEdgeEffectTagReceiver|bottomEdgeEffect|topEdgeEffect|leftEdgeEffect|rightEdgeEffect|_observeScrollViewDidScroll|_suspendDidScrollNotifications|_resumeDidScrollNotifications|_adjustsContentInsetWhenScrollDisabled|_effectiveHorizontalVelocity|_effectiveVerticalVelocity|_pageSize|_setPageSize|_autoScrollFromPoint|_stopAutoScroll|isScrollAnimating|stopScrollingAndZooming|transfersHorizontalScrollingToParent|transfersVerticalScrollingToParent|TransfersVerticalScrollingToParent|TransfersHorizontalScrollingToParent'),
    ('pointer', r'UIPointerEffect|UIPointerShape|UIPointerRegion|UIHoverStyle|hoverStyle|setHoverStyle|UIPencil|hoverPose|azimuthAngle|rollAngle|_UIDynamicButton|_UIPhysicalButton|UIImpactFeedbackGenerator|UICanvasFeedbackGenerator|UISelectionFeedbackGenerator|UINotificationFeedbackGenerator|alignmentOccurred|pathCompleted|impactOccurred|notificationOccurred|selectionChangedAt|normalizedForceVelocity|_numberOfStages|_stage|_physicalButton|_cameraShutter|UIPencilInteractionSqueeze|preferredSqueezeAction'),
    ('presentation', r'UISheetPresentation|UIViewControllerTransition|UIZoomTransition|_preferredTransition|preferredTransition|_zoomWithOptions|_barDetent|UIPopoverPresentation|_setPrefersZoomTransitions|_willPreemptRunningPresentationTransition|prefersPageSizing|_setGrabberTopSpacing|setBackgroundEffect|_popPreemptsPush|preferredCornerRadius|childViewControllerForInterfaceOrientationLock|childViewControllerForStatusBarStyle|UISplitViewController|MinimumInspector|MaximumInspector|PreferredInspector|inspectorColumn|SecondaryColumnWidth|_setCollapsingEnabled|_setDimsColumnsForOverlay|_setWantsFloatingSidebar|_setSkipsConfiguringColumnNavigationController|isShowingColumn'),
    ('glass', r'UIButton\.Configuration|UIButton\.init|UIButton\.configuration|\b_Glass\b|overrideGlass|Glass|UISlider|TrackConfiguration|variableValue|baselineOffsetFromBottom|UIImage\.init|contentsCDRStrength|contentsEDRStrength|setPreferredDynamicRange|CASDF|setPunchoutShadow|setSkipHitTesting|setAllowsFilteredLuma|setPremultiplied|flushWithTransactionAndTargetTime|UIPasteControl|_UIScrollPocket'),
    ('menu', r'UIMenu\b|UIMenu\.init|UIAction\.init|UICommand\.init|UIKeyCommand|UIMenuElement|_UIMenu|UIEditMenu|setPreferredImageVisibility|setSelectedImage|_setHighlightStateUpdateHandler|_fulfillIfNecessaryWithInitialResponder|setShowsMenuFromSource|setPreferredIntelligentAssistantVisibility|UIPopoverPresentationControllerSourceItem|frameInView'),
    ('focus', r'UIFocus|_UIFocus|focusItemDeferralMode|_extantFocusItemsInRect|_focusSpeedBumpEdges|_focusScrollBoundaryMetrics|focusSystem|_requestFocusEffectUpdateToEnvironment'),
    ('a11y', r'Accessibility|accessibility|automationElements|AutomationElements|UIAccessibility'),
    ('intelligence', r'_appIntentsDataSourcePayloadProvider|_intelligence|Intelligence'),
    ('drag', r'_UIDragSessionProperties|_dragInteraction:sessionPropertiesForSession|_supportsSystemDrag'),
    ('resource', r'ReducedResourceUsage|UpdateAdaptiveRate|UIUpdate|isAccessibilityCategory|UIContentSizeCategory|UIViewAnimationCurve'),
]

# Qualified later by name for the secondary libraries
RULES_OTHER = {
    'QuartzCore': [('qc-sdf-glass', r'CASDF|CABackdrop|CAPortal|CAMeshTransform|CAGlass|SDF'), ('qc-other', r'.')],
    'CoreText': [('ct-adaptive-glyph', r'AdaptiveImageGlyph|CTAdaptive'), ('ct-other', r'.')],
    'UIFoundation': [('uif-text', r'.')],
    'Foundation': [('fnd-swift', r'.')],
}


def demangle(swift):
    if not swift:
        return {}
    p = subprocess.run(['xcrun', 'swift-demangle', '--compact'], input='\n'.join(s[1:] for s in swift), capture_output=True, text=True)
    return dict(zip(swift, p.stdout.splitlines()))


def classify(text):
    for cid, rx in RULES:
        if re.search(rx, text):
            return cid
    return 'other'


def main():
    xr = json.load(open(OUT / 'xrefs.json'))
    sels = json.load(open(OUT / 'selectors.json'))
    hooks = json.load(open(OUT / 'hooks.json'))
    m = Macho('/tmp/uikitseam/x27/UIKitCore')
    ex = exports('/tmp/uikitseam/x27/UIKitCore')
    # sizes of exported text symbols
    from importlib import util
    spec = util.spec_from_file_location('summ', str(Path(__file__).parent / '06_summarize_funcs.py'))
    src = open(spec.origin).read().replace('\nmain()\n', '\n')
    ns = {'__file__': spec.origin, '__name__': 'summ'}
    exec(compile(src, spec.origin, 'exec'), ns)
    starts = ns['function_starts'](m)
    ta, ts, _ = m.sects[('__TEXT', '__text')]

    def size_of(sym):
        a = ex.get(sym)
        if a is None or not (ta <= a < ta + ts):
            return None
        k = bisect.bisect_right(starts, a)
        return (starts[k] if k < len(starts) else a + 4) - a

    clusters = defaultdict(lambda: {'symbols': [], 'selectors': [], 'hooks': []})
    rows = []
    for lib in ('UIKit', 'QuartzCore', 'CoreText', 'UIFoundation', 'Foundation'):
        recs = [l.rstrip('\n').split('\t') for l in open(OUT / f'missing_{lib}.tsv')]
        for kind, sym, dem, imp, weak in recs:
            name = dem or sym
            if lib == 'UIKit':
                cid = classify(name + ' ' + sym)
            else:
                cid = next(c for c, rx in RULES_OTHER[lib] if re.search(rx, name + sym))
            refs = xr['sym'].get(sym, {})
            funcs = sorted({f for v in refs.values() for f in v})
            item = {'lib': lib, 'kind': kind, 'symbol': sym, 'name': name, 'size': size_of(sym), 'importers': imp,
                    'weak': weak == 'weak', 'ref_funcs': len(funcs), 'ref_sample': funcs[:4]}
            clusters[cid]['symbols'].append(item)
    for sel, r in sels.items():
        if r['confidence'] == 'medium' and not (r['ok_count'] <= 3 and any(re.match(r'(UI|NS)[A-Z]', g) for g in r['gap_classes'])):
            tag = 'ambiguous'
        else:
            tag = r['confidence']
        text = sel + ' ' + ' '.join(r['gap_classes'] + r['new_classes'])
        cid = classify(sel + ' ' + ' '.join(r['gap_classes'][:3]))
        if cid == 'other':
            cid = classify(text)
        refs = xr['sel'].get(sel, {})
        funcs = sorted({f for v in refs.values() for f in v})
        clusters[cid]['selectors'].append({'selector': sel, 'confidence': tag, 'gap_classes': r['gap_classes'][:6],
                                           'new_classes': r['new_classes'][:4], 'ok_count': r['ok_count'],
                                           'sent_from': len(funcs), 'sent_sample': funcs[:3], 'self_defined': r['self_defined']})
    for h in hooks:
        cid = classify(h['selector'] + ' ' + h['super'] + ' ' + h['class'])
        clusters[cid]['hooks'].append(h)
    json.dump(clusters, open(OUT / 'clusters.json', 'w'), indent=1)
    print('%-14s %5s %5s %5s %5s %5s' % ('cluster', 'swift', 'class', 'c', 'sels', 'hooks'))
    for cid, c in sorted(clusters.items(), key=lambda kv: -len(kv[1]['symbols'])):
        k = defaultdict(int)
        for s in c['symbols']:
            k[s['kind'] if s['lib'] == 'UIKit' else 'other-lib'] += 1
        real_sels = [s for s in c['selectors'] if s['confidence'] != 'ambiguous']
        print('%-14s %5d %5d %5d %5d %5d   other-lib:%d  sent-sels:%d' % (
            cid, k['swift'], k['objc-class'] + k['objc-metaclass'], k['c'], len(real_sels), len(c['hooks']), k['other-lib'],
            sum(1 for s in real_sels if s['sent_from'])))


main()
