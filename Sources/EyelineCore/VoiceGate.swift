import Foundation

public func voiceThreshold(sensitivity: Double) -> Double {
    let clamped = min(max(sensitivity, 0), 1)
    return 0.22 + (0.03 - 0.22) * clamped
}

public func normalizedVoiceLevel(rms: Double, gainBoost: Bool) -> Double {
    let gain = gainBoost ? 22.0 : 12.0
    let scaled = max(0, rms) * gain
    return scaled / (1 + scaled)
}

public struct VoiceGate: Equatable, Sendable {
    public var isOpen: Bool
    public var quietTime: Double

    public init(isOpen: Bool = false, quietTime: Double = 0) {
        self.isOpen = isOpen
        self.quietTime = quietTime
    }

    public mutating func update(level: Double, threshold: Double, dt: Double) -> Bool {
        let step = max(dt, 0)
        let closeBelow = threshold * 0.62
        if isOpen {
            if level < closeBelow {
                quietTime += step
                if quietTime >= 0.20 {
                    isOpen = false
                }
            } else {
                quietTime = 0
            }
        } else if level >= threshold {
            isOpen = true
            quietTime = 0
        }
        return isOpen
    }
}
