import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public func rubberBand(excess: Double, dimension: Double, coefficient: Double = 0.55) -> Double {
    let limit = max(dimension, 1)
    let distance = abs(excess)
    let scaled = (1 - (1 / ((distance * coefficient / limit) + 1))) * limit
    return excess < 0 ? -scaled : scaled
}

public struct ScrollModel: Equatable, Sendable {
    public var offset: Double
    public var overscroll: Double
    public var velocity: Double
    public var contentHeight: Double
    public var viewportHeight: Double
    public var dragging: Bool
    public var cueTarget: Double?
    public private(set) var atEnd: Bool

    public init(
        offset: Double = 0,
        overscroll: Double = 0,
        velocity: Double = 0,
        contentHeight: Double = 0,
        viewportHeight: Double = 0,
        dragging: Bool = false,
        cueTarget: Double? = nil,
        atEnd: Bool = false
    ) {
        self.offset = offset
        self.overscroll = overscroll
        self.velocity = velocity
        self.contentHeight = contentHeight
        self.viewportHeight = viewportHeight
        self.dragging = dragging
        self.cueTarget = cueTarget
        self.atEnd = atEnd
    }

    public var maxOffset: Double {
        max(0, contentHeight - viewportHeight)
    }

    public var displayOffset: Double {
        let base = min(max(offset, 0), maxOffset)
        guard overscroll != 0 else { return base }
        return base + rubberBand(excess: overscroll, dimension: max(viewportHeight, 1))
    }

    public mutating func tick(dt rawDT: Double, desiredSpeed: Double, settleOverscroll: Bool) {
        let dt = min(max(rawDT, 0), 1.0 / 20.0)
        if let target = cueTarget {
            let clamped = min(max(target, 0), maxOffset)
            let delta = clamped - offset
            if abs(delta) < 0.6 {
                offset = clamped
                velocity = 0
                overscroll = 0
                cueTarget = nil
            } else {
                let follow = 1 - exp(-dt / 0.12)
                offset += delta * follow
                velocity = 0
                overscroll = 0
            }
            atEnd = offset >= maxOffset - 0.5
            return
        }

        let tau = desiredSpeed == 0 ? 0.045 : 0.09
        let blend = dt == 0 ? 1 : (1 - exp(-dt / tau))
        velocity += (desiredSpeed - velocity) * blend
        if desiredSpeed == 0, abs(velocity) < 0.35 {
            velocity = 0
        }

        if !dragging {
            offset += velocity * dt
        }

        if overscroll != 0, settleOverscroll, !dragging {
            let settle = 1 - exp(-dt / 0.16)
            overscroll += (0 - overscroll) * settle
            if abs(overscroll) < 0.4 {
                overscroll = 0
            }
        }

        if !dragging, overscroll == 0 {
            if offset < 0 {
                offset = 0
                velocity = 0
            } else if offset > maxOffset {
                offset = maxOffset
                velocity = 0
            }
        }

        atEnd = offset >= maxOffset - 0.5 && overscroll <= 0 && maxOffset > 0
    }

    public mutating func drag(by delta: Double) {
        cueTarget = nil
        velocity = 0
        dragging = true
        let proposed = offset + overscroll + delta
        if proposed < 0 {
            offset = 0
            overscroll = proposed
        } else if proposed > maxOffset {
            offset = maxOffset
            overscroll = proposed - maxOffset
        } else {
            offset = proposed
            overscroll = 0
        }
        atEnd = offset >= maxOffset - 0.5 && overscroll >= 0 && maxOffset > 0
    }

    public mutating func endDrag() {
        dragging = false
    }

    public mutating func jump(to target: Double) {
        dragging = false
        overscroll = 0
        velocity = 0
        cueTarget = min(max(target, 0), maxOffset)
    }

    public mutating func reset() {
        offset = 0
        overscroll = 0
        velocity = 0
        dragging = false
        cueTarget = nil
        atEnd = false
    }
}
