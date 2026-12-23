// Device check of lookup.cpp. Every "got" type comes from a mangled name (associated type witness or field
// reflection); every "want" type is built by compiled generic code through metadata accessors. They must be the
// identical metadata. Build/run: tests/run_device_tests.sh
import Foundation

public struct Box<each T> {}
public struct Need<each E: Hashable> {}
public struct Buf<let N: Int, E> {}
public struct Failure: Error {}

protocol HasX { associatedtype X }
func got<C: HasX>(_: C.Type) -> Any.Type { C.X.self }

func box<each T>(_ t: repeat (each T).Type) -> Box<repeat each T>.Type { Box<repeat each T>.self }
func need<each T: Hashable>(_ t: repeat (each T).Type) -> Need<repeat each T>.Type { Need<repeat each T>.self }
func opt<T>(_: T.Type) -> T?.Type { T?.self }
func dict<K: Hashable, V>(_: K.Type, _: V.Type) -> [K: V].Type { [K: V].self }
func array<T>(_: T.Type) -> Any.Type { [T].self }
func allowing<A, B>(_: A.Type, _: B.Type) -> Any.Type { (preferring: A, allowing: B).self }
func buf<let N: Int, E>(_: E.Type, _: Buf<N, E>.Type) -> Buf<N, E>.Type { Buf<N, E>.self }
func typed<E: Error>(_: E.Type) -> Any.Type { (() throws(E) -> Int).self }
func isolatedAny<T>(_: T.Type) -> Any.Type { (@isolated(any) @Sendable () async -> T).self }
typealias SendingFunction<T> = () -> sending T
func sendingResult<T>(_: T.Type) -> Any.Type { SendingFunction<T>.self }
func function<each T, R>(_: R.Type, _ t: repeat (each T).Type) -> Any.Type { ((repeat each T) -> R).self }

// The shape of SwiftUI's ActivationConditionsPreferenceKey.Value.
struct Scene: HasX { typealias X = (preferring: Box<String>?, allowing: Box<String>?) }
struct Empty: HasX { typealias X = Box< >? }
struct Nested: HasX { typealias X = [Box<Box<String, Int>, Box< >, Int?>?] }
struct Witnesses: HasX { typealias X = Need<String, Int>? }
struct Existentials: HasX { typealias X = Box<any Hashable & Sendable, Int.Type, any NSCopying, NSString, CGRect>? }
struct Functions: HasX { typealias X = (Int, String) -> Box<Int, String> }
struct Typed: HasX { typealias X = () throws(Failure) -> Int }
struct IsolatedAny: HasX { typealias X = @isolated(any) @Sendable () async -> Int }
struct Sending: HasX { typealias X = () -> sending String }
struct Integers: HasX { typealias X = Buf<3, String>? }
// Generic parameters of the context: x, q_, qd__.
struct Generic<A: Hashable, B>: HasX { typealias X = Box<A, [A: B], B?>? }
struct Outer<A> { struct Inner<B>: HasX { typealias X = Box<B, A> } }
struct Member<S: Sequence>: HasX { typealias X = Box<S.Element, S> }
// Pack-generic contexts.
struct Packs<each T>: HasX { typealias X = Box<repeat (each T)?> }
struct Wrapped<Z, each T>: HasX { typealias X = (repeat [each T], Z) }
struct Plain<Z, each T>: HasX { typealias X = [Z] }
struct Around<each T: Hashable>: HasX { typealias X = Need<Int, repeat each T, String> }
struct Elements<each S: Sequence>: HasX { typealias X = Box<repeat (each S).Element> }
struct Callbacks<each T>: HasX { typealias X = (repeat each T) -> Box<repeat each T> }
struct Opaque<each T>: HasX {
  var body: some Any { Box<repeat each T>() }
  typealias X = OpaqueBody
  typealias OpaqueBody = Int
}
protocol HasBody { associatedtype Body; var body: Body { get } }
struct OpaquePack<each T>: HasBody { var body: some Any { Box<repeat each T>() } }
struct OpaqueFixed<T>: HasBody { var body: some Any { Box<T, Int>() } }
func gotBody<C: HasBody>(_: C.Type) -> Any.Type { C.Body.self }

// Conditional conformance on a pack (iOS 16 checks `repeat each T: Named` as `T: Named`); the witness table pack
// it gets back is used when `name` calls through every element's conformance.
protocol Named { static var name: String { get } }
extension Int: Named { static var name: String { "Int" } }
extension String: Named { static var name: String { "String" } }
public struct Tup<each T> {}
extension Tup: Named where repeat each T: Named {
  static var name: String { var all = ""; repeat all += (each T).name + ";"; return all }
}
struct Holder<H: Named> {}
func holder<H: Named>(_: H.Type) -> Holder<H>.Type { Holder<H>.self }
func tup<each T>(_ t: repeat (each T).Type) -> Tup<repeat each T>.Type { Tup<repeat each T>.self }
func name(of type: Any.Type) -> String { (type as? any Named.Type)?.name ?? "not Named" }
struct Conditional: HasX { typealias X = Holder<Tup<Int, String>>? }
// A type nested in a pack-generic type.
struct PackOuter<each T> { struct Inner<U> {} }
struct NestedInPack: HasX { typealias X = PackOuter<Int, String>.Inner<Bool>? }
func nestedInPack<each T, U>(_: U.Type, _ t: repeat (each T).Type) -> PackOuter<repeat each T>.Inner<U>.Type {
  PackOuter<repeat each T>.Inner<U>.self
}

private func expect(_ label: String, _ actual: String, _ expected: String) {
  total += 1
  if actual == expected { print("ok   \(label): \(actual)") }
  else { failures += 1; print("FAIL \(label): got \(actual) want \(expected)") }
}

// Field reflection (Mirror) resolves field type names against the value's metadata.
struct Fields<each T> {
  var all: Box<repeat each T>? = nil
  var count: Int = 7
  var lists: (repeat [each T])
  var last: Box<Int, repeat each T>? = nil
}

private var failures = 0, total = 0
private func check(_ label: String, _ actual: Any.Type, _ expected: Any.Type) {
  total += 1
  if actual == expected { print("ok   \(label): \(_typeName(actual))") }
  else { failures += 1; print("FAIL \(label): got \(_typeName(actual)) want \(_typeName(expected))") }
}

private func mirror<each T>(_ label: String, _ value: repeat each T) {
  let fields = Fields<repeat each T>(lists: (repeat [each value]))
  let children = Array(Mirror(reflecting: fields).children)
  check("\(label) field all", type(of: children[0].value), opt(box(repeat (each T).self)))
  check("\(label) field count", type(of: children[1].value), Int.self)
  check("\(label) field lists", type(of: children[2].value), type(of: fields.lists as Any))
  check("\(label) field last", type(of: children[3].value), opt(box(Int.self, repeat (each T).self)))
}

@_cdecl("pack_lookup_test")
public func packLookupTest() {
  check("preferring/allowing", got(Scene.self), allowing(opt(box(String.self)), opt(box(String.self))))
  check("empty pack", got(Empty.self), opt(box()))
  check("nested", got(Nested.self), array(opt(box(box(String.self, Int.self), box(), opt(Int.self)))))
  check("pack witness tables", got(Witnesses.self), opt(need(String.self, Int.self)))
  check("existential/ObjC/C elements", got(Existentials.self),
        opt(box((any Hashable & Sendable).self, Int.Type.self, (any NSCopying).self, NSString.self, CGRect.self)))
  check("function of pack types", got(Functions.self), function(box(Int.self, String.self), Int.self, String.self))
  check("typed throws", got(Typed.self), typed(Failure.self))
  check("@isolated(any)", got(IsolatedAny.self), isolatedAny(Int.self))
  check("sending result", got(Sending.self), sendingResult(String.self))
  check("integer argument", got(Integers.self), opt(buf(String.self, Buf<3, String>.self)))
  check("context x/q_", got(Generic<String, Int>.self), opt(box(String.self, dict(String.self, Int.self), opt(Int.self))))
  check("context qd__", got(Outer<Int>.Inner<String>.self), box(String.self, Int.self))
  check("context member type", got(Member<[Int]>.self), box(Int.self, [Int].self))
  check("pack context", got(Packs<Int, String>.self), box(Int?.self, String?.self))
  check("pack context, one", got(Packs<Int>.self), box(Int?.self))
  check("pack context, none", got(Packs< >.self), box())
  check("pack context tuple", got(Wrapped<Bool, Int, String>.self), ([Int], [String], Bool).self)
  check("pack context, no pack in name", got(Plain<Bool, Int, String>.self), [Bool].self)
  check("pack context requirements", got(Around<Double, Bool>.self), need(Int.self, Double.self, Bool.self, String.self))
  check("pack member types", got(Elements<[Int], Set<String>>.self), box(Int.self, String.self))
  check("pack function", got(Callbacks<Int, String>.self), function(box(Int.self, String.self), Int.self, String.self))
  check("opaque in pack context", gotBody(OpaquePack<Int, String>.self), box(Int.self, String.self))
  check("opaque with pack underlying", gotBody(OpaqueFixed<String>.self), box(String.self, Int.self))
  expect("distinct packs", "\(box(Int.self) != box(String.self) && box(Int.self) != box())", "true")
  check("pack conditional conformance", got(Conditional.self), opt(holder(tup(Int.self, String.self))))
  expect("pack witness table used", name(of: tup(Int.self, String.self, Int.self)), "Int;String;Int;")
  expect("pack conformance, empty", name(of: tup()), "")
  expect("pack conformance, absent", name(of: tup(Int.self, Double.self)), "not Named")
  // Identity only: iOS 16's swift_getTypeName aborts on a type nested in a pack-generic type.
  expect("nested in pack type", "\(got(NestedInPack.self) == opt(nestedInPack(Bool.self, Int.self, String.self)))", "true")
  mirror("Mirror <Int, String>", 1, "a")
  mirror("Mirror <Double>", 2.0)
  print("pack_lookup_test: \(total - failures)/\(total) passed")
}
