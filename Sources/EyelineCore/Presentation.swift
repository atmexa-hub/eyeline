import Foundation

public struct NoiseFloor: Equatable, Sendable {
    public var estimate: Double

    public init(estimate: Double = 0) {
        self.estimate = estimate
    }

    /// Subtracts a slowly learned floor so a steady hum does not count as speech.
    public mutating func process(level: Double, enabled: Bool) -> Double {
        let sample = min(max(level, 0), 1)
        guard enabled else { return sample }
        let speech = sample > estimate + 0.12 && sample > 0.18
        if speech {
            estimate *= 0.99
        } else {
            estimate += (sample - estimate) * 0.12
        }
        if estimate < 0 { estimate = 0 }
        if estimate > 0.30 { estimate = 0.30 }
        return max(0, sample - estimate * 0.85)
    }
}

public func adaptiveSpeed(base: Double, level: Double, enabled: Bool) -> Double {
    guard enabled else { return base }
    let amount = min(max(level, 0), 1)
    let scale = 0.72 + 0.56 * amount
    return max(0, base) * scale
}

public func sessionProgress(offset: Double, maxOffset: Double) -> Double {
    guard maxOffset > 1 else { return offset > 0.5 ? 1 : 0 }
    return min(max(offset / maxOffset, 0), 1)
}

public enum ReadingEstimate {
    public static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.reduce(into: 0) { count, token in
            let trimmed = token.trimmingCharacters(in: CharacterSet(charactersIn: "#-*_>`"))
            if !trimmed.isEmpty { count += 1 }
        }
    }

    public static func wordsPerMinute(
        pointsPerSecond: Double,
        fontSize: Double,
        lineSpacing: Double,
        columnWidth: Double
    ) -> Double {
        let size = max(fontSize, 1)
        let lineHeight = max(size * (1 + lineSpacing), 1)
        let linesPerSecond = max(pointsPerSecond, 0) / lineHeight
        let charWidth = max(TextMetrics.width(of: "n", fontSize: size, tracking: 0), 0.5)
        let wordsPerLine = max(columnWidth / charWidth / 5.2, 1)
        let wpm = linesPerSecond * wordsPerLine * 60
        if wpm < 1 { return 150 }
        return wpm
    }

    public static func seconds(
        text: String,
        settings: PrompterSettings,
        columnWidth: Double
    ) -> Double {
        let words = wordCount(text)
        guard words > 0 else { return 0 }
        let wpm = wordsPerMinute(
            pointsPerSecond: settings.speed,
            fontSize: settings.textSize,
            lineSpacing: settings.lineSpacing,
            columnWidth: max(columnWidth, 80)
        )
        return Double(words) / wpm * 60
    }
}

public enum VersionCompare {
    public static func components(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = trimmed.hasPrefix("v") ? String(trimmed.dropFirst()) : trimmed
        return body.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// True when `remote` is a newer dotted version than `local`.
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        let left = components(remote)
        let right = components(local)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}

public struct PromptStyle: Codable, Equatable, Sendable {
    public var font: PromptFont
    public var weight: PromptWeight
    public var textSize: Double
    public var lineSpacing: Double
    public var letterSpacing: Double
    public var alignment: ScriptAlignment
    public var margin: Double
    public var textColor: PromptColor
    public var highlight: ReadHighlight
    public var readDim: Double
    public var fade: Double
    public var showGuide: Bool
    public var mirrorText: Bool
    public var flipText: Bool
    public var visibleLines: Int
    public var autoFitText: Bool

    public init(
        font: PromptFont,
        weight: PromptWeight,
        textSize: Double,
        lineSpacing: Double,
        letterSpacing: Double,
        alignment: ScriptAlignment,
        margin: Double,
        textColor: PromptColor,
        highlight: ReadHighlight,
        readDim: Double,
        fade: Double,
        showGuide: Bool,
        mirrorText: Bool,
        flipText: Bool,
        visibleLines: Int,
        autoFitText: Bool
    ) {
        self.font = font
        self.weight = weight
        self.textSize = textSize
        self.lineSpacing = lineSpacing
        self.letterSpacing = letterSpacing
        self.alignment = alignment
        self.margin = margin
        self.textColor = textColor
        self.highlight = highlight
        self.readDim = readDim
        self.fade = fade
        self.showGuide = showGuide
        self.mirrorText = mirrorText
        self.flipText = flipText
        self.visibleLines = visibleLines
        self.autoFitText = autoFitText
    }
}

public struct NamedStyle: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var style: PromptStyle

    public init(id: UUID, name: String, style: PromptStyle) {
        self.id = id
        self.name = name
        self.style = style
    }
}

public enum EyelinePreset: String, CaseIterable, Sendable {
    case investorPitch
    case videoCall
    case rig

    public var title: String {
        switch self {
        case .investorPitch: "Investor pitch"
        case .videoCall: "Video call"
        case .rig: "Rig"
        }
    }

    public var detail: String {
        switch self {
        case .investorPitch: "Large centered type for a camera close-up."
        case .videoCall: "A calmer size for the notch on a call."
        case .rig: "Mirrored, with room at the edges for a glass rig."
        }
    }

    public var style: PromptStyle {
        switch self {
        case .investorPitch:
            return PromptStyle(
                font: .system,
                weight: .semibold,
                textSize: 44,
                lineSpacing: 0.34,
                letterSpacing: 0.2,
                alignment: .center,
                margin: 48,
                textColor: .paper,
                highlight: .line,
                readDim: 0.38,
                fade: 0.5,
                showGuide: true,
                mirrorText: false,
                flipText: false,
                visibleLines: 0,
                autoFitText: true
            )
        case .videoCall:
            return PromptStyle(
                font: .system,
                weight: .medium,
                textSize: 32,
                lineSpacing: 0.28,
                letterSpacing: 0,
                alignment: .center,
                margin: 40,
                textColor: .paper,
                highlight: .line,
                readDim: 0.42,
                fade: 0.55,
                showGuide: true,
                mirrorText: false,
                flipText: false,
                visibleLines: 0,
                autoFitText: true
            )
        case .rig:
            return PromptStyle(
                font: .system,
                weight: .medium,
                textSize: 40,
                lineSpacing: 0.32,
                letterSpacing: 0.15,
                alignment: .center,
                margin: 56,
                textColor: .paper,
                highlight: .word,
                readDim: 0.34,
                fade: 0.4,
                showGuide: true,
                mirrorText: true,
                flipText: false,
                visibleLines: 0,
                autoFitText: true
            )
        }
    }
}
