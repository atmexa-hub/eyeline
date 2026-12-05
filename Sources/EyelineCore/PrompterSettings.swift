import Foundation

public enum ScriptAlignment: String, Codable, Equatable, Sendable, CaseIterable {
    case center
    case leading
}

public struct PromptColor: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    public static let paper = PromptColor(red: 0.96, green: 0.96, blue: 0.97)
    public static let mist = PromptColor(red: 0.78, green: 0.80, blue: 0.84)
    public static let amber = PromptColor(red: 1.0, green: 0.78, blue: 0.42)
    public static let lens = PromptColor(red: 0.47, green: 0.64, blue: 1.0)
}

public struct PrompterSettings: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var textSize: Double
    public var textColor: PromptColor
    public var beamColor: PromptColor
    public var speed: Double
    public var voiceEnabled: Bool
    public var sensitivity: Double
    public var gainBoost: Bool
    public var microphoneID: String
    public var countdownEnabled: Bool
    public var mirrorText: Bool
    public var loopScript: Bool
    public var invertTrackpad: Bool
    public var alignment: ScriptAlignment
    public var floating: Bool
    public var floatingX: Double?
    public var floatingY: Double?

    public init(
        width: Double = 680,
        height: Double = 300,
        textSize: Double = 32,
        textColor: PromptColor = .paper,
        beamColor: PromptColor = .lens,
        speed: Double = SpeedSteps.default,
        voiceEnabled: Bool = true,
        sensitivity: Double = 0.55,
        gainBoost: Bool = false,
        microphoneID: String = "",
        countdownEnabled: Bool = true,
        mirrorText: Bool = false,
        loopScript: Bool = false,
        invertTrackpad: Bool = false,
        alignment: ScriptAlignment = .center,
        floating: Bool = false,
        floatingX: Double? = nil,
        floatingY: Double? = nil
    ) {
        self.width = width
        self.height = height
        self.textSize = textSize
        self.textColor = textColor
        self.beamColor = beamColor
        self.speed = speed
        self.voiceEnabled = voiceEnabled
        self.sensitivity = sensitivity
        self.gainBoost = gainBoost
        self.microphoneID = microphoneID
        self.countdownEnabled = countdownEnabled
        self.mirrorText = mirrorText
        self.loopScript = loopScript
        self.invertTrackpad = invertTrackpad
        self.alignment = alignment
        self.floating = floating
        self.floatingX = floatingX
        self.floatingY = floatingY
    }

    public static let `default` = PrompterSettings()

    public mutating func sanitize() {
        width = min(max(width, 320), 1800)
        height = min(max(height, 150), 1400)
        textSize = min(max(textSize, 16), 96)
        speed = SpeedSteps.nearest(speed)
        sensitivity = min(max(sensitivity, 0), 1)
        if microphoneID.count > 256 { microphoneID = "" }
    }
}

public struct ScriptRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID, title: String, body: String, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct ScriptLibrary: Codable, Equatable, Sendable {
    public var version: Int
    public var scripts: [ScriptRecord]
    public var selectedID: UUID?

    public init(version: Int = 1, scripts: [ScriptRecord], selectedID: UUID?) {
        self.version = version
        self.scripts = scripts
        self.selectedID = selectedID
    }
}

public enum SampleScript {
    public static let title = "Welcome"
    public static let body = """
    # Open
    Look into the lens.
    The words sit just underneath it, so your eyes stay with the person you are talking to.

    # Pace
    Speak, and the script moves with you.
    Pause, and it waits.

    ---
    Jump to another cue when the room turns.
    Hover over the prompter to stop. Move away, and it continues.

    # Close
    That is the whole idea.
    Say the thing you meant to say.
    """
}
