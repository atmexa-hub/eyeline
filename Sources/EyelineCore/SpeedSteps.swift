import Foundation

public enum SpeedSteps {
    /// Points per second. The slow end matches a careful read; the fast end is a skim.
    public static let values: [Double] = [8, 12, 16, 24, 32, 40, 52, 68, 84, 104, 128]

    public static let `default`: Double = 40

    public static func nearest(_ value: Double) -> Double {
        values.min(by: { abs($0 - value) < abs($1 - value) }) ?? Self.default
    }

    public static func next(after value: Double) -> Double {
        let current = nearest(value)
        guard let index = values.firstIndex(of: current) else { return current }
        return values[min(index + 1, values.count - 1)]
    }

    public static func previous(before value: Double) -> Double {
        let current = nearest(value)
        guard let index = values.firstIndex(of: current) else { return current }
        return values[max(index - 1, 0)]
    }
}
