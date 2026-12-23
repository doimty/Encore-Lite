import ObjectiveC
private struct Pair { let id: Int; let text: String }
private final class Box { let count = 711; var name = "alpha" }

@main
enum Check {
    static func main() {
        let key1 = encoreStoredPath(root: Void.self, value: Void.self, offset: 1)
        let key2 = encoreStoredPath(root: Void.self, value: Void.self, offset: 2)
        precondition(key1 != key2)
        let pair = Pair(id: 3, text: "beta")
        let box = Box()
        let path = encoreStoredPath(root: Pair.self, value: String.self, offset: MemoryLayout<Pair>.offset(of: \Pair.text)!) as! KeyPath<Pair,String>
        let cx = encoreStoredPath(root: Box.self, value: Int.self, offset: 16) as! KeyPath<Box,Int>
        let name = encoreStoredPath(root: Box.self, value: String.self, offset: 24) as! KeyPath<Box,String>
        precondition(pair[keyPath:path] == pair.text && path == \Pair.text)
        precondition(box[keyPath:cx] == box.count && box[keyPath:name] == box.name)
        box.name = "delta"
        precondition(box[keyPath:name] == "delta")
        for _ in 0..<2000 {
            precondition(encoreStoredPath(root: Pair.self,value: String.self,offset: 8) == path)
        }
        print("Passed stored struct, object, change, equality and lifetime tests")
    }
}
