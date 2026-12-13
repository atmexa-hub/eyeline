import Foundation

public enum ScriptAlignment: String, Codable, Equatable, Sendable, CaseIterable {
    case center
    case leading
}

public enum ScrollMode: String, Codable, Equatable, Sendable, CaseIterable {
    case voice
    case continuous
    case manual
}

public enum PromptFont: String, Codable, Equatable, Sendable, CaseIterable {
    case system
    case rounded
    case serif
    case mono
}

public enum PromptWeight: String, Codable, Equatable, Sendable, CaseIterable {
    case regular
    case medium
    case semibold
    case bold
}

public enum ReadHighlight: String, Codable, Equatable, Sendable, CaseIterable {
    case none
    case line
    case word
}

public enum AppearanceMode: String, Codable, Equatable, Sendable, CaseIterable {
    case system
    case light
    case dark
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

    /// Eyeline's own speaking-light palette. These are hearth colors, not a navy scale.
    public static let ember = PromptColor(red: 1.0, green: 0.45, blue: 0.28)
    public static let lagoon = PromptColor(red: 0.18, green: 0.78, blue: 0.70)
    public static let orchid = PromptColor(red: 0.78, green: 0.42, blue: 0.74)
    public static let honey = PromptColor(red: 0.98, green: 0.76, blue: 0.32)
    public static let aurora = PromptColor(red: 0.42, green: 0.90, blue: 0.55)

    public static let textSwatches: [PromptColor] = [.paper, .mist, .amber, .lens]
    public static let glowSwatches: [PromptColor] = [.ember, .lagoon, .orchid, .honey, .aurora]
}

public struct KeyChord: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Carbon `controlKey | optionKey`.
    public static let controlOption: UInt32 = 0x1800
}

public struct ShortcutMap: Codable, Equatable, Sendable {
    public var startPause: KeyChord
    public var faster: KeyChord
    public var slower: KeyChord
    public var nextCue: KeyChord
    public var previousCue: KeyChord
    public var showHide: KeyChord

    public init(
        startPause: KeyChord,
        faster: KeyChord,
        slower: KeyChord,
        nextCue: KeyChord,
        previousCue: KeyChord,
        showHide: KeyChord
    ) {
        self.startPause = startPause
        self.faster = faster
        self.slower = slower
        self.nextCue = nextCue
        self.previousCue = previousCue
        self.showHide = showHide
    }

    public static let `default` = ShortcutMap(
        startPause: KeyChord(keyCode: 49, modifiers: KeyChord.controlOption),
        faster: KeyChord(keyCode: 126, modifiers: KeyChord.controlOption),
        slower: KeyChord(keyCode: 125, modifiers: KeyChord.controlOption),
        nextCue: KeyChord(keyCode: 124, modifiers: KeyChord.controlOption),
        previousCue: KeyChord(keyCode: 123, modifiers: KeyChord.controlOption),
        showHide: KeyChord(keyCode: 35, modifiers: KeyChord.controlOption)
    )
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

    public var sizeScale: Double
    public var scrollMode: ScrollMode
    public var adaptiveTempo: Bool
    public var noiseSuppression: Bool
    public var font: PromptFont
    public var weight: PromptWeight
    public var lineSpacing: Double
    public var letterSpacing: Double
    public var margin: Double
    public var highlight: ReadHighlight
    public var readDim: Double
    public var fade: Double
    public var showGuide: Bool
    public var flipText: Bool
    public var visibleLines: Int
    public var autoFitText: Bool
    public var glowColor: PromptColor
    public var glowIntensity: Double
    public var countdownSeconds: Int
    public var launchAtLogin: Bool
    public var hideFromCapture: Bool
    public var appearance: AppearanceMode
    public var largerText: Bool
    public var reduceMotion: Bool
    public var displayID: String
    public var finishedOnboarding: Bool
    public var customPresets: [NamedStyle]
    public var shortcuts: ShortcutMap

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
        floatingY: Double? = nil,
        sizeScale: Double = 1,
        scrollMode: ScrollMode = .voice,
        adaptiveTempo: Bool = true,
        noiseSuppression: Bool = true,
        font: PromptFont = .system,
        weight: PromptWeight = .medium,
        lineSpacing: Double = 0.28,
        letterSpacing: Double = 0,
        margin: Double = 40,
        highlight: ReadHighlight = .line,
        readDim: Double = 0.42,
        fade: Double = 0.55,
        showGuide: Bool = true,
        flipText: Bool = false,
        visibleLines: Int = 0,
        autoFitText: Bool = true,
        glowColor: PromptColor = .ember,
        glowIntensity: Double = 0.9,
        countdownSeconds: Int = 3,
        launchAtLogin: Bool = false,
        hideFromCapture: Bool = true,
        appearance: AppearanceMode = .system,
        largerText: Bool = false,
        reduceMotion: Bool = false,
        displayID: String = "",
        finishedOnboarding: Bool = false,
        customPresets: [NamedStyle] = [],
        shortcuts: ShortcutMap = .default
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
        self.sizeScale = sizeScale
        self.scrollMode = scrollMode
        self.adaptiveTempo = adaptiveTempo
        self.noiseSuppression = noiseSuppression
        self.font = font
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.letterSpacing = letterSpacing
        self.margin = margin
        self.highlight = highlight
        self.readDim = readDim
        self.fade = fade
        self.showGuide = showGuide
        self.flipText = flipText
        self.visibleLines = visibleLines
        self.autoFitText = autoFitText
        self.glowColor = glowColor
        self.glowIntensity = glowIntensity
        self.countdownSeconds = countdownSeconds
        self.launchAtLogin = launchAtLogin
        self.hideFromCapture = hideFromCapture
        self.appearance = appearance
        self.largerText = largerText
        self.reduceMotion = reduceMotion
        self.displayID = displayID
        self.finishedOnboarding = finishedOnboarding
        self.customPresets = customPresets
        self.shortcuts = shortcuts
    }

    public static let `default` = PrompterSettings()

    public var promptStyle: PromptStyle {
        get {
            PromptStyle(
                font: font,
                weight: weight,
                textSize: textSize,
                lineSpacing: lineSpacing,
                letterSpacing: letterSpacing,
                alignment: alignment,
                margin: margin,
                textColor: textColor,
                highlight: highlight,
                readDim: readDim,
                fade: fade,
                showGuide: showGuide,
                mirrorText: mirrorText,
                flipText: flipText,
                visibleLines: visibleLines,
                autoFitText: autoFitText
            )
        }
        set {
            font = newValue.font
            weight = newValue.weight
            textSize = newValue.textSize
            lineSpacing = newValue.lineSpacing
            letterSpacing = newValue.letterSpacing
            alignment = newValue.alignment
            margin = newValue.margin
            textColor = newValue.textColor
            highlight = newValue.highlight
            readDim = newValue.readDim
            fade = newValue.fade
            showGuide = newValue.showGuide
            mirrorText = newValue.mirrorText
            flipText = newValue.flipText
            visibleLines = newValue.visibleLines
            autoFitText = newValue.autoFitText
        }
    }

    public mutating func apply(_ preset: EyelinePreset) {
        promptStyle = preset.style
    }

    public mutating func applySizePreset(_ scale: Double) {
        let clamped = min(max(scale, 0.9), 1.4)
        sizeScale = clamped
        width = 680 * clamped
        height = 300 * clamped
    }

    public mutating func sanitize() {
        width = min(max(width, 320), 1800)
        height = min(max(height, 150), 1400)
        textSize = min(max(textSize, 16), 96)
        speed = SpeedSteps.nearest(speed)
        sensitivity = min(max(sensitivity, 0), 1)
        if microphoneID.count > 256 { microphoneID = "" }
        if displayID.count > 64 { displayID = "" }
        sizeScale = min(max(sizeScale, 0.9), 1.4)
        lineSpacing = min(max(lineSpacing, 0), 1.2)
        letterSpacing = min(max(letterSpacing, -1), 12)
        margin = min(max(margin, 12), 120)
        readDim = min(max(readDim, 0), 1)
        fade = min(max(fade, 0), 1)
        glowIntensity = min(max(glowIntensity, 0), 1)
        countdownSeconds = min(max(countdownSeconds, 0), 10)
        visibleLines = min(max(visibleLines, 0), 40)
        if customPresets.count > 24 {
            customPresets = Array(customPresets.prefix(24))
        }
    }

    private enum CodingKeys: String, CodingKey {
        case width, height, textSize, textColor, beamColor, speed, voiceEnabled, sensitivity, gainBoost
        case microphoneID, countdownEnabled, mirrorText, loopScript, invertTrackpad, alignment
        case floating, floatingX, floatingY
        case sizeScale, scrollMode, adaptiveTempo, noiseSuppression, font, weight, lineSpacing, letterSpacing
        case margin, highlight, readDim, fade, showGuide, flipText, visibleLines, autoFitText
        case glowColor, glowIntensity, countdownSeconds, launchAtLogin, hideFromCapture, appearance
        case largerText, reduceMotion, displayID, finishedOnboarding, customPresets, shortcuts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = PrompterSettings()
        width = try container.decodeIfPresent(Double.self, forKey: .width) ?? fallback.width
        height = try container.decodeIfPresent(Double.self, forKey: .height) ?? fallback.height
        textSize = try container.decodeIfPresent(Double.self, forKey: .textSize) ?? fallback.textSize
        textColor = try container.decodeIfPresent(PromptColor.self, forKey: .textColor) ?? fallback.textColor
        beamColor = try container.decodeIfPresent(PromptColor.self, forKey: .beamColor) ?? fallback.beamColor
        speed = try container.decodeIfPresent(Double.self, forKey: .speed) ?? fallback.speed
        voiceEnabled = try container.decodeIfPresent(Bool.self, forKey: .voiceEnabled) ?? fallback.voiceEnabled
        sensitivity = try container.decodeIfPresent(Double.self, forKey: .sensitivity) ?? fallback.sensitivity
        gainBoost = try container.decodeIfPresent(Bool.self, forKey: .gainBoost) ?? fallback.gainBoost
        microphoneID = try container.decodeIfPresent(String.self, forKey: .microphoneID) ?? fallback.microphoneID
        countdownEnabled = try container.decodeIfPresent(Bool.self, forKey: .countdownEnabled) ?? fallback.countdownEnabled
        mirrorText = try container.decodeIfPresent(Bool.self, forKey: .mirrorText) ?? fallback.mirrorText
        loopScript = try container.decodeIfPresent(Bool.self, forKey: .loopScript) ?? fallback.loopScript
        invertTrackpad = try container.decodeIfPresent(Bool.self, forKey: .invertTrackpad) ?? fallback.invertTrackpad
        alignment = try container.decodeIfPresent(ScriptAlignment.self, forKey: .alignment) ?? fallback.alignment
        floating = try container.decodeIfPresent(Bool.self, forKey: .floating) ?? fallback.floating
        floatingX = try container.decodeIfPresent(Double.self, forKey: .floatingX)
        floatingY = try container.decodeIfPresent(Double.self, forKey: .floatingY)
        sizeScale = try container.decodeIfPresent(Double.self, forKey: .sizeScale) ?? fallback.sizeScale
        if let stored = try container.decodeIfPresent(ScrollMode.self, forKey: .scrollMode) {
            scrollMode = stored
        } else {
            scrollMode = voiceEnabled ? .voice : .continuous
        }
        adaptiveTempo = try container.decodeIfPresent(Bool.self, forKey: .adaptiveTempo) ?? true
        noiseSuppression = try container.decodeIfPresent(Bool.self, forKey: .noiseSuppression) ?? true
        font = try container.decodeIfPresent(PromptFont.self, forKey: .font) ?? fallback.font
        weight = try container.decodeIfPresent(PromptWeight.self, forKey: .weight) ?? fallback.weight
        lineSpacing = try container.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? fallback.lineSpacing
        letterSpacing = try container.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? fallback.letterSpacing
        margin = try container.decodeIfPresent(Double.self, forKey: .margin) ?? fallback.margin
        highlight = try container.decodeIfPresent(ReadHighlight.self, forKey: .highlight) ?? fallback.highlight
        readDim = try container.decodeIfPresent(Double.self, forKey: .readDim) ?? fallback.readDim
        fade = try container.decodeIfPresent(Double.self, forKey: .fade) ?? fallback.fade
        showGuide = try container.decodeIfPresent(Bool.self, forKey: .showGuide) ?? fallback.showGuide
        flipText = try container.decodeIfPresent(Bool.self, forKey: .flipText) ?? fallback.flipText
        visibleLines = try container.decodeIfPresent(Int.self, forKey: .visibleLines) ?? fallback.visibleLines
        autoFitText = try container.decodeIfPresent(Bool.self, forKey: .autoFitText) ?? true
        glowColor = try container.decodeIfPresent(PromptColor.self, forKey: .glowColor) ?? .ember
        glowIntensity = try container.decodeIfPresent(Double.self, forKey: .glowIntensity) ?? fallback.glowIntensity
        countdownSeconds = try container.decodeIfPresent(Int.self, forKey: .countdownSeconds) ?? fallback.countdownSeconds
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        hideFromCapture = try container.decodeIfPresent(Bool.self, forKey: .hideFromCapture) ?? true
        appearance = try container.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? fallback.appearance
        largerText = try container.decodeIfPresent(Bool.self, forKey: .largerText) ?? false
        reduceMotion = try container.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
        displayID = try container.decodeIfPresent(String.self, forKey: .displayID) ?? ""
        // Missing key means a file written before onboarding existed, so don't show it again.
        finishedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .finishedOnboarding) ?? true
        customPresets = try container.decodeIfPresent([NamedStyle].self, forKey: .customPresets) ?? []
        shortcuts = try container.decodeIfPresent(ShortcutMap.self, forKey: .shortcuts) ?? .default
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(textSize, forKey: .textSize)
        try container.encode(textColor, forKey: .textColor)
        try container.encode(beamColor, forKey: .beamColor)
        try container.encode(speed, forKey: .speed)
        try container.encode(voiceEnabled, forKey: .voiceEnabled)
        try container.encode(sensitivity, forKey: .sensitivity)
        try container.encode(gainBoost, forKey: .gainBoost)
        try container.encode(microphoneID, forKey: .microphoneID)
        try container.encode(countdownEnabled, forKey: .countdownEnabled)
        try container.encode(mirrorText, forKey: .mirrorText)
        try container.encode(loopScript, forKey: .loopScript)
        try container.encode(invertTrackpad, forKey: .invertTrackpad)
        try container.encode(alignment, forKey: .alignment)
        try container.encode(floating, forKey: .floating)
        try container.encodeIfPresent(floatingX, forKey: .floatingX)
        try container.encodeIfPresent(floatingY, forKey: .floatingY)
        try container.encode(sizeScale, forKey: .sizeScale)
        try container.encode(scrollMode, forKey: .scrollMode)
        try container.encode(adaptiveTempo, forKey: .adaptiveTempo)
        try container.encode(noiseSuppression, forKey: .noiseSuppression)
        try container.encode(font, forKey: .font)
        try container.encode(weight, forKey: .weight)
        try container.encode(lineSpacing, forKey: .lineSpacing)
        try container.encode(letterSpacing, forKey: .letterSpacing)
        try container.encode(margin, forKey: .margin)
        try container.encode(highlight, forKey: .highlight)
        try container.encode(readDim, forKey: .readDim)
        try container.encode(fade, forKey: .fade)
        try container.encode(showGuide, forKey: .showGuide)
        try container.encode(flipText, forKey: .flipText)
        try container.encode(visibleLines, forKey: .visibleLines)
        try container.encode(autoFitText, forKey: .autoFitText)
        try container.encode(glowColor, forKey: .glowColor)
        try container.encode(glowIntensity, forKey: .glowIntensity)
        try container.encode(countdownSeconds, forKey: .countdownSeconds)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(hideFromCapture, forKey: .hideFromCapture)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(largerText, forKey: .largerText)
        try container.encode(reduceMotion, forKey: .reduceMotion)
        try container.encode(displayID, forKey: .displayID)
        try container.encode(finishedOnboarding, forKey: .finishedOnboarding)
        try container.encode(customPresets, forKey: .customPresets)
        try container.encode(shortcuts, forKey: .shortcuts)
    }
}

public struct ScriptVersion: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var savedAt: Date
    public var title: String
    public var body: String

    public init(id: UUID, savedAt: Date, title: String, body: String) {
        self.id = id
        self.savedAt = savedAt
        self.title = title
        self.body = body
    }
}

public struct PromptSessionLog: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var scriptID: UUID
    public var scriptTitle: String
    public var cueTitle: String
    public var startedAt: Date
    public var duration: TimeInterval
    public var progress: Double
    public var averagePace: Double
    public var wordsPerMinute: Double

    public init(
        id: UUID,
        scriptID: UUID,
        scriptTitle: String,
        cueTitle: String,
        startedAt: Date,
        duration: TimeInterval,
        progress: Double,
        averagePace: Double,
        wordsPerMinute: Double
    ) {
        self.id = id
        self.scriptID = scriptID
        self.scriptTitle = scriptTitle
        self.cueTitle = cueTitle
        self.startedAt = startedAt
        self.duration = duration
        self.progress = progress
        self.averagePace = averagePace
        self.wordsPerMinute = wordsPerMinute
    }
}

public struct ScriptRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date
    public var pinned: Bool
    public var tags: [String]
    public var folder: String
    public var versions: [ScriptVersion]

    public init(
        id: UUID,
        title: String,
        body: String,
        createdAt: Date,
        updatedAt: Date,
        pinned: Bool = false,
        tags: [String] = [],
        folder: String = "",
        versions: [ScriptVersion] = []
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pinned = pinned
        self.tags = tags
        self.folder = folder
        self.versions = versions
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, body, createdAt, updatedAt, pinned, tags, folder, versions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "Untitled"
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        folder = try container.decodeIfPresent(String.self, forKey: .folder) ?? ""
        versions = try container.decodeIfPresent([ScriptVersion].self, forKey: .versions) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(body, forKey: .body)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(pinned, forKey: .pinned)
        try container.encode(tags, forKey: .tags)
        try container.encode(folder, forKey: .folder)
        try container.encode(versions, forKey: .versions)
    }
}

public struct ScriptLibrary: Codable, Equatable, Sendable {
    public var version: Int
    public var scripts: [ScriptRecord]
    public var selectedID: UUID?
    public var sessions: [PromptSessionLog]

    public init(
        version: Int = 2,
        scripts: [ScriptRecord],
        selectedID: UUID?,
        sessions: [PromptSessionLog] = []
    ) {
        self.version = version
        self.scripts = scripts
        self.selectedID = selectedID
        self.sessions = sessions
    }

    private enum CodingKeys: String, CodingKey {
        case version, scripts, selectedID, sessions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        scripts = try container.decodeIfPresent([ScriptRecord].self, forKey: .scripts) ?? []
        selectedID = try container.decodeIfPresent(UUID.self, forKey: .selectedID)
        sessions = try container.decodeIfPresent([PromptSessionLog].self, forKey: .sessions) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(scripts, forKey: .scripts)
        try container.encodeIfPresent(selectedID, forKey: .selectedID)
        try container.encode(sessions, forKey: .sessions)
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
