#if ENCORE_MOBILE
import SwiftUI
import Foundation

// Unit-mass damped oscillator. Evaluate the analytic solution to keep
// animations stable even when an application misses several frames.
public struct Spring: Equatable, Sendable {
    public let response: Double
    public let dampingRatio: Double
    public init(response: Double, dampingRatio: Double) {
        self.response = max(0.0001, response)
        self.dampingRatio = max(0, dampingRatio)
    }
    public init(duration: Double, bounce: Double) {
        let b = min(1, max(-0.999, bounce))
        self.init(response: duration, dampingRatio: b < 0 ? 1 / (1 + b) : 1 - b)
    }
    public var duration: Double { response }
    public var bounce: Double { dampingRatio > 1 ? 1 / dampingRatio - 1 : 1 - dampingRatio }
    public static func ==(lhs: Spring, rhs: Spring) -> Bool {
        lhs.response == rhs.response && lhs.dampingRatio == rhs.dampingRatio
    }
    fileprivate var omega: Double { 2 * Double.pi / response }

    // y(t) = a*y(0) + b*y'(0). Its derivative uses c and d.
    private func coefficients(_ time: Double) -> (a: Double, b: Double, c: Double, d: Double) {
        let w = omega, decay = w * dampingRatio
        let t = max(0, time)
        let cosTerm: Double, sinTerm: Double
        if abs(dampingRatio - 1) < 1e-7 {
            cosTerm = exp(-w * t)
            sinTerm = t * cosTerm
        } else if dampingRatio < 1 {
            let f = w * sqrt(1 - dampingRatio * dampingRatio)
            let e = exp(-decay * t)
            cosTerm = e * cos(f * t)
            sinTerm = e * sin(f * t) / f
        } else {
            let f = w * sqrt(dampingRatio * dampingRatio - 1)
            let slow = exp((-w * w / (decay + f)) * t)
            let fast = exp(-(decay + f) * t)
            cosTerm = (slow + fast) / 2
            sinTerm = (slow - fast) / (2 * f)
        }
        return (cosTerm + decay * sinTerm, sinTerm, -w * w * sinTerm, cosTerm - decay * sinTerm)
    }

    @_silgen_name("$s7SwiftUI6SpringV6update5value8velocity6target9deltaTimeyxz_xzxSdtAA16VectorArithmeticRzlF")
    public func update<V: VectorArithmetic>(value: inout V, velocity: inout V, target: V, deltaTime: Double) {
        let k = coefficients(deltaTime)
        let displacement = value - target
        let oldVelocity = velocity
        value = target + displacement.scaled(by: k.a) + oldVelocity.scaled(by: k.b)
        velocity = displacement.scaled(by: k.c) + oldVelocity.scaled(by: k.d)
    }
    @_silgen_name("$s7SwiftUI6SpringV5value6target15initialVelocity4timexx_xSdtAA16VectorArithmeticRzlF")
    public func value<V: VectorArithmetic>(target: V, initialVelocity: V, time: Double) -> V {
        let k = coefficients(time)
        return target.scaled(by: 1 - k.a) + initialVelocity.scaled(by: k.b)
    }
    @_silgen_name("$s7SwiftUI6SpringV8velocity6target15initialVelocity4timexx_xSdtAA16VectorArithmeticRzlF")
    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V, time: Double) -> V {
        let k = coefficients(time)
        return target.scaled(by: -k.c) + initialVelocity.scaled(by: k.d)
    }
    @_silgen_name("$s7SwiftUI6SpringV16settlingDuration6target15initialVelocity7epsilonSdx_xSdtAA16VectorArithmeticRzlF")
    public func settlingDuration<V: VectorArithmetic>(target: V, initialVelocity: V, epsilon: Double) -> Double {
        let scale = sqrt(target.magnitudeSquared) + sqrt(initialVelocity.magnitudeSquared) / omega
        let tolerance = max(1e-10, epsilon)
        guard scale > tolerance else { return 0 }
        guard dampingRatio > 0 else { return .infinity }
        let ratio = dampingRatio
        let rate = ratio <= 1 ? ratio : 1 / (ratio + sqrt(ratio * ratio - 1))
        // Bound the slowest mode and allow for the t*exp(-omega*t)
        // factor near critical damping.
        let cycles = log(2 * scale / tolerance)
        return (cycles + log(1 + cycles)) / (omega * rate)
    }
}

extension Animation {
    @_silgen_name("$s7SwiftUI9AnimationV19interpolatingSpring_15initialVelocityAcA0E0V_SdtFZ")
    public static func encoreInterpolating(_ model: Spring, initialVelocity: Double) -> Animation {
        .interpolatingSpring(mass: 1, stiffness: model.omega * model.omega,
                             damping: 2 * model.dampingRatio * model.omega, initialVelocity: initialVelocity)
    }
    @_silgen_name("$s7SwiftUI9AnimationV6spring_13blendDurationAcA6SpringV_SdtFZ")
    public static func encoreSpring(_ model: Spring, blendDuration: Double) -> Animation {
        .spring(response: model.response, dampingFraction: model.dampingRatio, blendDuration: blendDuration)
    }
}
#endif
