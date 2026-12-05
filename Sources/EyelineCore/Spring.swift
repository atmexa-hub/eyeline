import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public struct DampedSpring: Equatable, Sendable {
    public var value: Double
    public var velocity: Double
    public var target: Double
    public var response: Double
    public var dampingFraction: Double

    public init(
        value: Double,
        target: Double? = nil,
        response: Double = 0.42,
        dampingFraction: Double = 0.84
    ) {
        self.value = value
        self.velocity = 0
        self.target = target ?? value
        self.response = response
        self.dampingFraction = dampingFraction
    }

    public var settled: Bool {
        value == target && velocity == 0
    }

    public mutating func snap(to newValue: Double) {
        value = newValue
        target = newValue
        velocity = 0
    }

    public mutating func step(_ rawDT: Double) {
        let dt = min(max(rawDT, 0), 1.0 / 30.0)
        if dt == 0 || settled { return }
        let omega = 2 * Double.pi / max(response, 0.01)
        let stiffness = omega * omega
        let damping = 2 * dampingFraction * omega
        let displacement = value - target
        let acceleration = (-stiffness * displacement) - (damping * velocity)
        velocity += acceleration * dt
        value += velocity * dt
        if abs(value - target) < 0.12 && abs(velocity) < 0.12 {
            value = target
            velocity = 0
        }
    }
}
