"""Patched copies of Apple's swift-foundation sources that the Foundation seam compiles.

generate(src_root, out_dir) writes the patched files into out_dir (flat, one Swift file per upstream file) and returns out_dir.
Sources come from swift-foundation tag swift-6.4.2-RELEASE (the iOS 27.2 era), compiled with -D FOUNDATION_FRAMEWORK, i.e. the
variant Apple ships in Foundation.framework.  Patches, all mechanical:
  * `package` access -> `internal` (no package-name outside the SwiftPM build);
  * imports of modules that only exist inside Apple's build are dropped (the symbols they provide are stubbed in
    shims/modern/swift/Foundation/PredicateSupport.swift);
  * Atomic<UInt> (Synchronization, iOS 18) -> a locked counter.
"""
import re
from pathlib import Path

ESSENTIALS = 'Sources/FoundationEssentials'

# Upstream files compiled verbatim (after the patches below).  Archiving (Codable of predicates) and NSPredicateConversion need
# Apple-private modules (ReflectionInternal, Foundation_Private); see foundation-seam.md.
PREDICATE_FILES = [
    'Predicate/Expression.swift', 'Predicate/KeyPath+Inspection.swift', 'Predicate/Predicate+Description.swift',
    'Predicate/Predicate.swift', 'Predicate/PredicateBindings.swift', 'Predicate/PredicateExpression.swift',
    'Predicate/Expressions/Aggregate.swift', 'Predicate/Expressions/Arithmetic.swift', 'Predicate/Expressions/Collection.swift',
    'Predicate/Expressions/Comparison.swift', 'Predicate/Expressions/Conditional.swift', 'Predicate/Expressions/Conjunction.swift',
    'Predicate/Expressions/Dictionary.swift', 'Predicate/Expressions/Disjunction.swift', 'Predicate/Expressions/Division.swift',
    'Predicate/Expressions/Equality.swift', 'Predicate/Expressions/ExpressionEvaluation.swift', 'Predicate/Expressions/Filter.swift',
    'Predicate/Expressions/Inequality.swift', 'Predicate/Expressions/Negation.swift', 'Predicate/Expressions/Optional.swift',
    'Predicate/Expressions/PredicateEvaluation.swift', 'Predicate/Expressions/Range.swift', 'Predicate/Expressions/Regex.swift',
    'Predicate/Expressions/Sequence.swift', 'Predicate/Expressions/StringComparison.swift', 'Predicate/Expressions/Types.swift',
    'Predicate/Expressions/UnaryMinus.swift',
]

# Not in FoundationEssentials: the localized string comparison expressions (FOUNDATION_FRAMEWORK only).
INTERNATIONALIZATION_FILES = ['Sources/FoundationInternationalization/Predicate/LocalizedString.swift']

PROGRESS_FILES = []


def patch(text):
    text = re.sub(r'#if canImport\(FoundationEssentials\)\s*import FoundationEssentials\s*#endif', 'import Foundation', text)
    if not re.search(r'^import Foundation\b', text, re.M):
        text = 'import Foundation\n' + text
    # KeyPath.debugDescription is iOS 16.4+
    # Regex._literalPattern is iOS 18 _StringProcessing SPI
    text = text.replace('regex._literalPattern', 'Optional(String(describing: regex))')
    text = text.replace('keyPath.debugDescription', 'String(describing: keyPath)')
    text = text.replace('self.debugDescription.split', 'String(describing: self).split')
    text = text.replace('@available(macOS 15, iOS 18, tvOS 18, watchOS 11, *)\nprivate func createDescription',
                        '@available(macOS 14.4, iOS 17.4, tvOS 17.4, watchOS 10.4, *)\nprivate func createDescription')
    text = re.sub(r'^\s*internal import (Synchronization|_ForSwiftFoundation|ReflectionInternal|OrderedCollections|'
                  r'_FoundationCollections|CollectionsInternal)\b.*$', '', text, flags=re.M)
    text = re.sub(r'\bpackage\b(?=\s+(?:var|let|func|init|struct|class|enum|protocol|static|final|subscript|typealias|extension))',
                  'internal', text)
    text = text.replace('private static let nextID = Atomic<UInt>(0)', 'private static let nextID = _EncoreAtomicCounter()')
    text = text.replace('Self.nextID.wrappingAdd(1, ordering: .relaxed).oldValue', 'Self.nextID.next()')
    return text


def generate(src, out):
    src, out = Path(src), Path(out)
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob('*.swift'):
        old.unlink()
    codable = (src / ESSENTIALS / 'CodableUtilities.swift').read_text()
    marker = codable.index('// Non-RawRepresentable Codable enum cases')
    (out / 'upstream_CodingKeys.swift').write_text(patch(codable[marker:]))
    for rel in [ESSENTIALS + '/' + f for f in PREDICATE_FILES + PROGRESS_FILES] + INTERNATIONALIZATION_FILES:
        text = (src / rel).read_text()
        name = 'upstream_' + rel.split('/', 2)[2].replace('/', '_')
        (out / name).write_text(patch(text))
    return out
