// Compiled using the SDK's own Swift.Array implementation. Optimized literal
// buffers must survive copies, mutation, slicing, growth and bridging to NSArray.
import Foundation

@inline(never) private func numbers() -> [Int] {
    [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53]
}

@inline(never) private func words() -> [String] {
    ["north", "south", "east", "west", "spring", "summer", "fall", "winter"]
}

@inline(never) private func mutate<T>(_ buffer: inout [T], with element: T) {
    buffer.reserveCapacity(128)
    buffer[0] = element
    buffer.append(element)
    buffer.removeLast()
}

@main struct StaticArrays {
    static func main() {
        for i in 0..<256 {
            let primes = numbers()
            let labels = words()
            precondition(primes.count == 16 && primes.reduce(0, +) == 381)
            var copy = primes
            var text = labels
            mutate(&copy, with: i)
            mutate(&text, with: String(i))
            precondition(copy[0] == i && primes[0] == 2 && numbers()[0] == 2)
            precondition(text[0] == String(i) && labels[0] == "north" && words()[0] == "north")
            precondition(Array(primes[2...4]) == [5, 7, 11])
            let bridged = labels as NSArray
            let values = primes as NSArray
            precondition(bridged.count == 8 && bridged[1] as? String == "south")
            precondition(values.count == 16 && values[6] as? Int == 17)
        }
        print("Static arrays passed 256 copy, mutation, slicing and Foundation bridge cycles")
    }
}
