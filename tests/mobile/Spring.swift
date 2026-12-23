import SwiftUI
import Foundation
@main struct SpringCheck {
    static func main() {
        var checks = 0
        for bounce in [-0.6, 0, 0.3, 0.8] {
            let spring = Spring(duration: 0.48, bounce: bounce)
            precondition(abs(spring.bounce - bounce) < 1e-8)
            var position = 0.0, speed = 0.25
            for n in 0...120 {
                let t = Double(n) / 60
                let x = spring.value(target: 1.0, initialVelocity: 0.25, time: t)
                let v = spring.velocity(target: 1.0, initialVelocity: 0.25, time: t)
                precondition(abs(position - x) < 1e-8 && abs(speed - v) < 1e-8)
                spring.update(value: &position, velocity: &speed, target: 1.0, deltaTime: 1.0/60)
                checks += 1
            }
            let t = spring.settlingDuration(target: 1.0, initialVelocity: 0.25, epsilon: 0.001)
            precondition(t.isFinite && abs(spring.value(target: 1.0, initialVelocity: 0.25, time: t) - 1) < 0.001)
        }
        print("Passed \(checks) spring steps")
    }
}
