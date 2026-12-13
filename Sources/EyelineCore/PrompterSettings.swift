import Foundation

public enum ScriptAlignment: String, Codable, Equatable, Sendable, CaseIterable {
    case center
    case leading

    public var title: String {
        switch self {
        case .center: "Center"
        case .leading: "Left"
        }
    }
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
    public var font: PromptFont
    public var weight: PromptWeight
    public var lineSpacing: Double
    public var letterSpacing: Double
    public var margin: Double
    public var highlight: LineHighlight
    public var readDim: Double
    public var fadeAmount: Double
    public var showGuide: Bool
    public var flipVertical: Bool
    public var visibleLines: Int
    public var autoFit: Bool
    public var glow: GlowPalette
    public var glowIntensity: Double
    public var panelFill: PromptColor
    public var panelOpacity: Double
    public var highlightTint: PromptColor
    public var scrollMode: ScrollMode
    public var adaptiveTempo: Bool
    public var noiseSuppression: Bool
    public var countdownSeconds: Int
    public var hideFromCapture: Bool
    public var launchAtLogin: Bool
    public var interfaceStyle: InterfaceStyle
    public var motion: MotionPreference
    public var largerText: Bool
    public var displayID: Int
    public var presets: [LookPreset]
    public var customShortcuts: [SavedShortcut]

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
        font: PromptFont = .sans,
        weight: PromptWeight = .medium,
        lineSpacing: Double = 1.32,
        letterSpacing: Double = 0,
        margin: Double = 28,
        highlight: LineHighlight = .line,
        readDim: Double = 0.45,
        fadeAmount: Double = 0.65,
        showGuide: Bool = true,
        flipVertical: Bool = false,
        visibleLines: Int = 0,
        autoFit: Bool = true,
        glow: GlowPalette = .copper,
        glowIntensity: Double = 0.85,
        panelFill: PromptColor = PromptColor(red: 0, green: 0, blue: 0),
        panelOpacity: Double = 1,
        highlightTint: PromptColor = GlowPalette.copper.color,
        scrollMode: ScrollMode = .voice,
        adaptiveTempo: Bool = true,
        noiseSuppression: Bool = false,
        countdownSeconds: Int = 3,
        hideFromCapture: Bool = true,
        launchAtLogin: Bool = false,
        interfaceStyle: InterfaceStyle = .system,
        motion: MotionPreference = .system,
        largerText: Bool = false,
        displayID: Int = 0,
        presets: [LookPreset] = [],
        customShortcuts: [SavedShortcut] = []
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
        self.font = font
        self.weight = weight
        self.lineSpacing = lineSpacing
        self.letterSpacing = letterSpacing
        self.margin = margin
        self.highlight = highlight
        self.readDim = readDim
        self.fadeAmount = fadeAmount
        self.showGuide = showGuide
        self.flipVertical = flipVertical
        self.visibleLines = visibleLines
        self.autoFit = autoFit
        self.glow = glow
        self.glowIntensity = glowIntensity
        self.panelFill = panelFill
        self.panelOpacity = panelOpacity
        self.highlightTint = highlightTint
        self.scrollMode = scrollMode
        self.adaptiveTempo = adaptiveTempo
        self.noiseSuppression = noiseSuppression
        self.countdownSeconds = countdownSeconds
        self.hideFromCapture = hideFromCapture
        self.launchAtLogin = launchAtLogin
        self.interfaceStyle = interfaceStyle
        self.motion = motion
        self.largerText = largerText
        self.displayID = displayID
        self.presets = presets
        self.customShortcuts = customShortcuts
    }

    public static let `default` = PrompterSettings()

    public static let referenceWidth: Double = 680
    public static let referenceHeight: Double = 300

    public var sizePercent: Double {
        width / Self.referenceWidth * 100
    }

    public mutating func apply(percent: Double) {
        let factor = min(max(percent, 90), 140) / 100
        width = Self.referenceWidth * factor
        height = Self.referenceHeight * factor
    }

    public mutating func apply(_ preset: LookPreset) {
        font = preset.font
        textSize = preset.textSize
        weight = preset.weight
        lineSpacing = preset.lineSpacing
        letterSpacing = preset.letterSpacing
        alignment = preset.alignment
        margin = preset.margin
        textColor = preset.textColor
        highlight = preset.highlight
        readDim = preset.readDim
        fadeAmount = preset.fadeAmount
        showGuide = preset.showGuide
        mirrorText = preset.mirrorText
        flipVertical = preset.flipVertical
        visibleLines = preset.visibleLines
        autoFit = preset.autoFit
        glow = preset.glow
        glowIntensity = preset.glowIntensity
        beamColor = preset.glow.color
    }

    public func capturingLook(named name: String) -> LookPreset {
        LookPreset(
            name: name,
            font: font,
            textSize: textSize,
            weight: weight,
            lineSpacing: lineSpacing,
            letterSpacing: letterSpacing,
            alignment: alignment,
            margin: margin,
            textColor: textColor,
            highlight: highlight,
            readDim: readDim,
            fadeAmount: fadeAmount,
            showGuide: showGuide,
            mirrorText: mirrorText,
            flipVertical: flipVertical,
            visibleLines: visibleLines,
            autoFit: autoFit,
            glow: glow,
            glowIntensity: glowIntensity
        )
    }

    public func layoutMetrics(containerWidth: Double, viewportHeight: Double) -> LayoutMetrics {
        LayoutMetrics(
            containerWidth: containerWidth,
            viewportHeight: viewportHeight,
            fontSize: textSize + (largerText ? 4 : 0),
            minimumFontSize: 12,
            widthFactor: font.widthFactor * weight.widthFactor,
            letterSpacing: letterSpacing,
            lineSpacing: lineSpacing,
            margin: margin,
            autoFit: autoFit
        )
    }

    public mutating func sanitize() {
        width = min(max(width, 180), 1800)
        height = min(max(height, 120), 1400)
        textSize = min(max(textSize, 16), 96)
        speed = SpeedSteps.nearest(speed)
        sensitivity = min(max(sensitivity, 0), 1)
        if microphoneID.count > 256 { microphoneID = "" }
        lineSpacing = min(max(lineSpacing, 0.9), 2.2)
        letterSpacing = min(max(letterSpacing, -1), 8)
        margin = min(max(margin, 12), 96)
        readDim = min(max(readDim, 0), 0.85)
        fadeAmount = min(max(fadeAmount, 0), 1)
        glowIntensity = min(max(glowIntensity, 0), 1)
        panelOpacity = min(max(panelOpacity, 0.45), 1)
        countdownSeconds = min(max(countdownSeconds, 0), 10)
        visibleLines = min(max(visibleLines, 0), 18)
        if displayID < 0 { displayID = 0 }
        if presets.count > 30 { presets = Array(presets.prefix(30)) }
        if customShortcuts.count > 32 { customShortcuts = Array(customShortcuts.prefix(32)) }
        countdownEnabled = countdownSeconds > 0
        if scrollMode == .voice { voiceEnabled = true }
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
        try container.encode(font, forKey: .font)
        try container.encode(weight, forKey: .weight)
        try container.encode(lineSpacing, forKey: .lineSpacing)
        try container.encode(letterSpacing, forKey: .letterSpacing)
        try container.encode(margin, forKey: .margin)
        try container.encode(highlight, forKey: .highlight)
        try container.encode(readDim, forKey: .readDim)
        try container.encode(fadeAmount, forKey: .fadeAmount)
        try container.encode(showGuide, forKey: .showGuide)
        try container.encode(flipVertical, forKey: .flipVertical)
        try container.encode(visibleLines, forKey: .visibleLines)
        try container.encode(autoFit, forKey: .autoFit)
        try container.encode(glow, forKey: .glow)
        try container.encode(glowIntensity, forKey: .glowIntensity)
        try container.encode(panelFill, forKey: .panelFill)
        try container.encode(panelOpacity, forKey: .panelOpacity)
        try container.encode(highlightTint, forKey: .highlightTint)
        try container.encode(scrollMode, forKey: .scrollMode)
        try container.encode(adaptiveTempo, forKey: .adaptiveTempo)
        try container.encode(noiseSuppression, forKey: .noiseSuppression)
        try container.encode(countdownSeconds, forKey: .countdownSeconds)
        try container.encode(hideFromCapture, forKey: .hideFromCapture)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(interfaceStyle, forKey: .interfaceStyle)
        try container.encode(motion, forKey: .motion)
        try container.encode(largerText, forKey: .largerText)
        try container.encode(displayID, forKey: .displayID)
        try container.encode(presets, forKey: .presets)
        try container.encode(customShortcuts, forKey: .customShortcuts)
    }

    private enum CodingKeys: String, CodingKey {
        case width, height, textSize, textColor, beamColor, speed, voiceEnabled, sensitivity, gainBoost
        case microphoneID, countdownEnabled, mirrorText, loopScript, invertTrackpad, alignment, floating
        case floatingX, floatingY, font, weight, lineSpacing, letterSpacing, margin, highlight, readDim
        case fadeAmount, showGuide, flipVertical, visibleLines, autoFit, glow, glowIntensity, scrollMode
        case adaptiveTempo, noiseSuppression, countdownSeconds, hideFromCapture, launchAtLogin
        case panelFill, panelOpacity, highlightTint
        case interfaceStyle, motion, largerText, displayID, presets, customShortcuts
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
        microphoneID = try container.decodeIfPresent(String.self, forKey: .microphoneID) ?? ""
        countdownEnabled = try container.decodeIfPresent(Bool.self, forKey: .countdownEnabled) ?? true
        mirrorText = try container.decodeIfPresent(Bool.self, forKey: .mirrorText) ?? false
        loopScript = try container.decodeIfPresent(Bool.self, forKey: .loopScript) ?? false
        invertTrackpad = try container.decodeIfPresent(Bool.self, forKey: .invertTrackpad) ?? false
        alignment = try container.decodeIfPresent(ScriptAlignment.self, forKey: .alignment) ?? .center
        floating = try container.decodeIfPresent(Bool.self, forKey: .floating) ?? false
        floatingX = try container.decodeIfPresent(Double.self, forKey: .floatingX)
        floatingY = try container.decodeIfPresent(Double.self, forKey: .floatingY)
        font = try container.decodeIfPresent(PromptFont.self, forKey: .font) ?? .sans
        weight = try container.decodeIfPresent(PromptWeight.self, forKey: .weight) ?? .medium
        lineSpacing = try container.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? fallback.lineSpacing
        letterSpacing = try container.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? 0
        margin = try container.decodeIfPresent(Double.self, forKey: .margin) ?? fallback.margin
        highlight = try container.decodeIfPresent(LineHighlight.self, forKey: .highlight) ?? .line
        readDim = try container.decodeIfPresent(Double.self, forKey: .readDim) ?? fallback.readDim
        fadeAmount = try container.decodeIfPresent(Double.self, forKey: .fadeAmount) ?? fallback.fadeAmount
        showGuide = try container.decodeIfPresent(Bool.self, forKey: .showGuide) ?? true
        flipVertical = try container.decodeIfPresent(Bool.self, forKey: .flipVertical) ?? false
        visibleLines = try container.decodeIfPresent(Int.self, forKey: .visibleLines) ?? 0
        autoFit = try container.decodeIfPresent(Bool.self, forKey: .autoFit) ?? true
        if let storedGlow = try container.decodeIfPresent(GlowPalette.self, forKey: .glow) {
            glow = storedGlow
        } else {
            glow = GlowPalette.nearest(to: beamColor)
        }
        glowIntensity = try container.decodeIfPresent(Double.self, forKey: .glowIntensity) ?? fallback.glowIntensity
        panelFill = try container.decodeIfPresent(PromptColor.self, forKey: .panelFill) ?? fallback.panelFill
        panelOpacity = try container.decodeIfPresent(Double.self, forKey: .panelOpacity) ?? fallback.panelOpacity
        highlightTint = try container.decodeIfPresent(PromptColor.self, forKey: .highlightTint) ?? fallback.highlightTint
        if let storedMode = try container.decodeIfPresent(ScrollMode.self, forKey: .scrollMode) {
            scrollMode = storedMode
        } else {
            scrollMode = voiceEnabled ? .voice : .continuous
        }
        adaptiveTempo = try container.decodeIfPresent(Bool.self, forKey: .adaptiveTempo) ?? true
        noiseSuppression = try container.decodeIfPresent(Bool.self, forKey: .noiseSuppression) ?? false
        if let seconds = try container.decodeIfPresent(Int.self, forKey: .countdownSeconds) {
            countdownSeconds = seconds
        } else {
            countdownSeconds = countdownEnabled ? 3 : 0
        }
        hideFromCapture = try container.decodeIfPresent(Bool.self, forKey: .hideFromCapture) ?? true
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        interfaceStyle = try container.decodeIfPresent(InterfaceStyle.self, forKey: .interfaceStyle) ?? .system
        motion = try container.decodeIfPresent(MotionPreference.self, forKey: .motion) ?? .system
        largerText = try container.decodeIfPresent(Bool.self, forKey: .largerText) ?? false
        displayID = try container.decodeIfPresent(Int.self, forKey: .displayID) ?? 0
        presets = try container.decodeIfPresent([LookPreset].self, forKey: .presets) ?? []
        customShortcuts = try container.decodeIfPresent([SavedShortcut].self, forKey: .customShortcuts) ?? []
        sanitize()
    }
}

public struct ScriptRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date
    public var pinned: Bool
    public var folder: String
    public var tags: [String]
    public var lastOpenedAt: Date?

    public init(
        id: UUID,
        title: String,
        body: String,
        createdAt: Date,
        updatedAt: Date,
        pinned: Bool = false,
        folder: String = "",
        tags: [String] = [],
        lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.pinned = pinned
        self.folder = folder
        self.tags = tags
        self.lastOpenedAt = lastOpenedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, body, createdAt, updatedAt, pinned, folder, tags, lastOpenedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        body = try container.decode(String.self, forKey: .body)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        folder = try container.decodeIfPresent(String.self, forKey: .folder) ?? ""
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        lastOpenedAt = try container.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(body, forKey: .body)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(pinned, forKey: .pinned)
        try container.encode(folder, forKey: .folder)
        try container.encode(tags, forKey: .tags)
        try container.encodeIfPresent(lastOpenedAt, forKey: .lastOpenedAt)
    }
}

public struct ScriptLibrary: Codable, Equatable, Sendable {
    public var version: Int
    public var scripts: [ScriptRecord]
    public var selectedID: UUID?
    public var folders: [String]
    public var versions: [ScriptVersion]
    public var sessions: [SessionRecord]
    public var sort: ScriptSort

    public init(
        version: Int = 2,
        scripts: [ScriptRecord],
        selectedID: UUID?,
        folders: [String] = [],
        versions: [ScriptVersion] = [],
        sessions: [SessionRecord] = [],
        sort: ScriptSort = .recent
    ) {
        self.version = version
        self.scripts = scripts
        self.selectedID = selectedID
        self.folders = folders
        self.versions = versions
        self.sessions = sessions
        self.sort = sort
    }

    private enum CodingKeys: String, CodingKey {
        case version, scripts, selectedID, folders, versions, sessions, sort
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        scripts = try container.decodeIfPresent([ScriptRecord].self, forKey: .scripts) ?? []
        selectedID = try container.decodeIfPresent(UUID.self, forKey: .selectedID)
        folders = try container.decodeIfPresent([String].self, forKey: .folders) ?? []
        versions = try container.decodeIfPresent([ScriptVersion].self, forKey: .versions) ?? []
        sessions = try container.decodeIfPresent([SessionRecord].self, forKey: .sessions) ?? []
        sort = try container.decodeIfPresent(ScriptSort.self, forKey: .sort) ?? .recent
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(scripts, forKey: .scripts)
        try container.encodeIfPresent(selectedID, forKey: .selectedID)
        try container.encode(folders, forKey: .folders)
        try container.encode(versions, forKey: .versions)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(sort, forKey: .sort)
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
