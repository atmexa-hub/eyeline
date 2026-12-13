import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum PromptFont: String, Codable, Equatable, Sendable, CaseIterable {
    case sans
    case round
    case serif
    case mono

    public var title: String {
        switch self {
        case .sans: "Eyeline Sans"
        case .round: "Eyeline Round"
        case .serif: "Eyeline Serif"
        case .mono: "Eyeline Mono"
        }
    }

    /// Relative to the system sans. Mono is wider, so wrapping must know.
    public var widthFactor: Double {
        switch self {
        case .sans: 1
        case .round: 1.02
        case .serif: 0.98
        case .mono: 1.18
        }
    }
}

public enum PromptWeight: String, Codable, Equatable, Sendable, CaseIterable {
    case regular
    case medium
    case semibold
    case bold

    public var title: String {
        switch self {
        case .regular: "Regular"
        case .medium: "Medium"
        case .semibold: "Semibold"
        case .bold: "Bold"
        }
    }

    public var widthFactor: Double {
        switch self {
        case .regular: 1
        case .medium: 1.04
        case .semibold: 1.08
        case .bold: 1.14
        }
    }
}

public enum LineHighlight: String, Codable, Equatable, Sendable, CaseIterable {
    case none
    case line
    case word

    public var title: String {
        switch self {
        case .none: "Off"
        case .line: "Line"
        case .word: "Word"
        }
    }
}

public enum ScrollMode: String, Codable, Equatable, Sendable, CaseIterable {
    case voice
    case continuous
    case manual

    public var title: String {
        switch self {
        case .voice: "Voice"
        case .continuous: "Continuous"
        case .manual: "Manual"
        }
    }
}

public enum InterfaceStyle: String, Codable, Equatable, Sendable, CaseIterable {
    case system
    case light
    case dark

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

public enum MotionPreference: String, Codable, Equatable, Sendable, CaseIterable {
    case system
    case reduce
    case full

    public var title: String {
        switch self {
        case .system: "System"
        case .reduce: "Reduce"
        case .full: "Full"
        }
    }
}

/// Eyeline's own speaking-light colors. These are not borrowed from another teleprompter.
public enum GlowPalette: String, Codable, Equatable, Sendable, CaseIterable {
    case copper
    case harbor
    case violet
    case frost
    case signal

    public var title: String {
        switch self {
        case .copper: "Copper"
        case .harbor: "Harbor"
        case .violet: "Violet"
        case .frost: "Frost"
        case .signal: "Signal"
        }
    }

    public var color: PromptColor {
        switch self {
        case .copper: PromptColor(red: 0.93, green: 0.48, blue: 0.24)
        case .harbor: PromptColor(red: 0.18, green: 0.72, blue: 0.68)
        case .violet: PromptColor(red: 0.56, green: 0.40, blue: 0.90)
        case .frost: PromptColor(red: 0.74, green: 0.84, blue: 0.96)
        case .signal: PromptColor(red: 0.32, green: 0.80, blue: 0.46)
        }
    }

    public static func nearest(to color: PromptColor) -> GlowPalette {
        allCases.min { lhs, rhs in
            lhs.color.distanceSquared(to: color) < rhs.color.distanceSquared(to: color)
        } ?? .copper
    }
}

public struct LookPreset: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var font: PromptFont
    public var textSize: Double
    public var weight: PromptWeight
    public var lineSpacing: Double
    public var letterSpacing: Double
    public var alignment: ScriptAlignment
    public var margin: Double
    public var textColor: PromptColor
    public var highlight: LineHighlight
    public var readDim: Double
    public var fadeAmount: Double
    public var showGuide: Bool
    public var mirrorText: Bool
    public var flipVertical: Bool
    public var visibleLines: Int
    public var autoFit: Bool
    public var glow: GlowPalette
    public var glowIntensity: Double

    public init(
        id: UUID = UUID(),
        name: String,
        font: PromptFont,
        textSize: Double,
        weight: PromptWeight,
        lineSpacing: Double,
        letterSpacing: Double,
        alignment: ScriptAlignment,
        margin: Double,
        textColor: PromptColor,
        highlight: LineHighlight,
        readDim: Double,
        fadeAmount: Double,
        showGuide: Bool,
        mirrorText: Bool,
        flipVertical: Bool,
        visibleLines: Int,
        autoFit: Bool,
        glow: GlowPalette,
        glowIntensity: Double
    ) {
        self.id = id
        self.name = name
        self.font = font
        self.textSize = textSize
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.letterSpacing = letterSpacing
        self.alignment = alignment
        self.margin = margin
        self.textColor = textColor
        self.highlight = highlight
        self.readDim = readDim
        self.fadeAmount = fadeAmount
        self.showGuide = showGuide
        self.mirrorText = mirrorText
        self.flipVertical = flipVertical
        self.visibleLines = visibleLines
        self.autoFit = autoFit
        self.glow = glow
        self.glowIntensity = glowIntensity
    }

    public static let investorPitch = LookPreset(
        id: UUID(uuidString: "7C2A1B10-6E4D-4A1F-9C31-0A1B2C3D4E01") ?? UUID(),
        name: "Investor pitch",
        font: .serif,
        textSize: 34,
        weight: .medium,
        lineSpacing: 1.38,
        letterSpacing: 0.2,
        alignment: .center,
        margin: 36,
        textColor: .paper,
        highlight: .line,
        readDim: 0.42,
        fadeAmount: 0.62,
        showGuide: true,
        mirrorText: false,
        flipVertical: false,
        visibleLines: 0,
        autoFit: true,
        glow: .copper,
        glowIntensity: 0.7
    )

    public static let videoCall = LookPreset(
        id: UUID(uuidString: "7C2A1B10-6E4D-4A1F-9C31-0A1B2C3D4E02") ?? UUID(),
        name: "Video call",
        font: .sans,
        textSize: 30,
        weight: .medium,
        lineSpacing: 1.28,
        letterSpacing: 0,
        alignment: .center,
        margin: 28,
        textColor: .paper,
        highlight: .line,
        readDim: 0.5,
        fadeAmount: 0.55,
        showGuide: true,
        mirrorText: false,
        flipVertical: false,
        visibleLines: 0,
        autoFit: true,
        glow: .harbor,
        glowIntensity: 0.8
    )

    public static let rig = LookPreset(
        id: UUID(uuidString: "7C2A1B10-6E4D-4A1F-9C31-0A1B2C3D4E03") ?? UUID(),
        name: "Rig",
        font: .sans,
        textSize: 42,
        weight: .semibold,
        lineSpacing: 1.22,
        letterSpacing: 0.4,
        alignment: .center,
        margin: 40,
        textColor: .paper,
        highlight: .word,
        readDim: 0.55,
        fadeAmount: 0.4,
        showGuide: true,
        mirrorText: true,
        flipVertical: false,
        visibleLines: 5,
        autoFit: true,
        glow: .signal,
        glowIntensity: 0.55
    )

    public static let builtins: [LookPreset] = [.investorPitch, .videoCall, .rig]
}

extension PromptColor {
    public static let wheat = PromptColor(red: 0.96, green: 0.90, blue: 0.74)
    public static let tide = PromptColor(red: 0.62, green: 0.88, blue: 0.84)
    public static let blossom = PromptColor(red: 0.98, green: 0.74, blue: 0.70)

    public static let textSwatches: [PromptColor] = [.paper, .mist, .wheat, .amber, .tide, .blossom, .lens]

    func distanceSquared(to other: PromptColor) -> Double {
        let dr = red - other.red
        let dg = green - other.green
        let db = blue - other.blue
        return dr * dr + dg * dg + db * db
    }
}

public struct SavedShortcut: Codable, Equatable, Sendable, Identifiable {
    public var action: String
    public var keyCode: UInt32
    public var modifiers: UInt32

    public var id: String { action }

    public init(action: String, keyCode: UInt32, modifiers: UInt32) {
        self.action = action
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public enum ScrollPolicy {
    /// Points per second. Manual mode never auto-scrolls. Voice mode waits for the gate.
    /// Adaptive tempo only speeds up while there is audible level, so silence does not crawl.
    public static func pointsPerSecond(
        mode: ScrollMode,
        base: Double,
        voiceOpen: Bool,
        paused: Bool,
        adaptive: Bool,
        level: Double
    ) -> Double {
        if paused { return 0 }
        switch mode {
        case .manual:
            return 0
        case .continuous:
            guard adaptive, level > 0.05 else { return base }
            return adaptiveSpeed(base: base, level: level)
        case .voice:
            guard voiceOpen else { return 0 }
            guard adaptive else { return base }
            return adaptiveSpeed(base: base, level: level)
        }
    }

    public static func adaptiveSpeed(base: Double, level: Double) -> Double {
        let clamped = min(max(level, 0), 1)
        let factor = 0.78 + 0.5 * clamped
        return base * factor
    }
}

public struct NoiseFloor: Equatable, Sendable {
    public var floor: Double

    public init(floor: Double = 0) {
        self.floor = floor
    }

    /// Subtracts a slowly learned room tone. The returned level is what the gate should see.
    public mutating func cleaned(level: Double, dt: Double, enabled: Bool) -> Double {
        let sample = min(max(level, 0), 1)
        guard enabled else { return sample }
        let step = max(dt, 0)
        let quiet = sample < 0.22
        let tau = quiet ? 0.25 : 3.0
        let blend = step == 0 ? 1 : (1 - exp(-step / tau))
        if quiet {
            floor += (sample - floor) * blend
        } else {
            floor += (0 - floor) * blend * 0.05
        }
        floor = min(max(floor, 0), 0.35)
        return min(max(sample - floor * 0.85, 0), 1)
    }
}

public enum VersionCompare {
    public static func isNewer(_ latest: String, than current: String) -> Bool {
        let left = parts(latest)
        let right = parts(current)
        let count = max(left.count, right.count)
        guard count > 0 else { return false }
        for index in 0..<count {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l != r { return l > r }
        }
        return false
    }

    private static func parts(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        return stripped.split(separator: ".").map { piece in
            let digits = piece.prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
    }
}
