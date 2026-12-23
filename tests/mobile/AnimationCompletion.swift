import SwiftUI
import Foundation
import UIKit
import QuartzCore

private struct ProgressProbe: AnimatableModifier {
    var animatableData: Double
    let sample: (Double) -> Void
    func body(content: Content) -> some View {
        sample(animatableData)
        return content.opacity(animatableData)
    }
}
private struct Fade: View {
    var opacity = SwiftUI.State(initialValue: 0.2)
    let ready: (Binding<Double>) -> Void
    let sample: (Double) -> Void
    var body: some View {
        Color.red.modifier(ProgressProbe(animatableData: opacity.wrappedValue, sample: sample)).onAppear { ready(opacity.projectedValue) }
    }
}

@main struct AnimationCompletion {
    @MainActor static func main() {
        var calls: [Int] = []
        let value = withAnimation(nil, completionCriteria: .logicallyComplete) {
            var transaction = Transaction(animation: nil)
            transaction.addAnimationCompletion(criteria: .removed) { calls.append(1) }
            transaction.addAnimationCompletion(criteria: .logicallyComplete) { calls.append(2) }
            return 42
        } completion: {
            calls.append(3)
        }
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        print("Animation returned", value, "callbacks", calls)
        guard value == 42, calls == [1, 2, 3] else { exit(1) }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        var samples: [Double] = []
        var binding: Binding<Double>!
        let content = Fade(ready: { binding = $0 }) { samples.append($0) }
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        CATransaction.flush()
        let start = CACurrentMediaTime()
        var elapsed: [Double] = []
        var finalSample: Double?
        withAnimation(.linear(duration: 0.3), completionCriteria: .removed) {
            binding.wrappedValue = 1
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
        } completion: {
            finalSample = samples.last
            elapsed.append(CACurrentMediaTime() - start)
        }
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        print("Fade completion", elapsed, "frames", samples.count, "at completion", finalSample ?? -1)
        guard elapsed.count == 1, elapsed[0] >= 0.27, finalSample == 1,
              samples.contains(where: { $0 > 0.2 && $0 < 1 }) else { exit(2) }
        let secondStart = CACurrentMediaTime()
        var transaction = Transaction(animation: .easeOut(duration: 0.4).delay(0.2).speed(2))
        var transactionTimes: [Double] = []
        var endValue: Double?
        transaction.addAnimationCompletion(criteria: .logicallyComplete) {
            transactionTimes.append(CACurrentMediaTime() - secondStart)
            endValue = samples.last
        }
        // Building a transaction and applying it can be separated by work.
        Thread.sleep(forTimeInterval: 0.18)
        withTransaction(transaction) {
            binding.wrappedValue = 0
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
        }
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.7))
        print("Delayed transaction", transactionTimes, "at completion", endValue ?? -1)
        guard transactionTimes.count == 1, transactionTimes[0] >= 0.27,
              endValue == 0 else { exit(3) }
        // Hold the main queue across the deadline after interpolation
        // starts. A timer can become ready before SwiftUI draws again.
        var stalled: [Double] = []
        withAnimation(.linear(duration: 0.2), completionCriteria: .removed) {
            binding.wrappedValue = 1
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
        } completion: {
            stalled.append(samples.last ?? -1)
        }
        CATransaction.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        let midpoint = samples.last ?? -1
        Thread.sleep(forTimeInterval: 0.25)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        print("Stalled fade", midpoint, "at completion", stalled, "final", samples.last ?? -1)
        guard midpoint > 0, midpoint < 1, stalled == [1] else { exit(4) }
        withExtendedLifetime(window) {}
    }
}
