import Foundation

/// Column geometry for the prompter. Text is wrapped into this width and inset
/// from both edges so a rounded corner cannot cut a glyph.
public enum PanelChrome {
    /// The speaking light is painted inside the panel. The window matches the panel.
    public static let exteriorBleed: Double = 0

    public static func column(panelWidth: Double, margin: Double) -> (width: Double, inset: Double) {
        let panel = max(panelWidth, 1)
        let minInset = 12.0
        var inset = min(max(margin, minInset), panel * 0.4)
        if panel - inset * 2 < 64 {
            inset = max(8, (panel - 64) / 2)
        }
        if panel - inset * 2 < 20 {
            inset = max(6, panel * 0.08)
        }
        let width = max(8, panel - inset * 2)
        return (width, inset)
    }
}

public enum TextMetrics {
    /// Width of one glyph as a fraction of the font size. Estimates are deliberately
    /// a little wide so a line that fits here also fits in SF Pro.
    public static func em(_ character: Character) -> Double {
        if character == " " { return 0.36 }
        if character == "\t" { return 1.1 }
        let scalars = character.unicodeScalars
        if let scalar = scalars.first, scalars.count == 1 {
            let value = scalar.value
            if value > 0x2E80 { return 1.05 }
            if (0x1F000...0x1FAFF).contains(value) { return 1.25 }
        }
        switch character {
        case "i", "l", "I", "j", "t", "f", "r", ".", ",", ":", ";", "'", "|", "!":
            return 0.42
        case "m", "w", "M", "W":
            return 0.98
        case "-":
            return 0.46
        default:
            return 0.64
        }
    }

    public static func width(of text: String, fontSize: Double, tracking: Double) -> Double {
        let size = max(fontSize, 1)
        let chars = Array(text)
        if chars.isEmpty { return 0 }
        var total = 0.0
        for (index, character) in chars.enumerated() {
            total += em(character) * size
            if index > 0 { total += tracking }
        }
        return max(0, total)
    }
}

public struct MeasuredLine: Equatable, Sendable {
    public var text: String
    public var width: Double

    public init(text: String, width: Double) {
        self.text = text
        self.width = width
    }
}

public enum TextLayout {
    public static let minimumFontSize: Double = 13

    public static func fittedSize(
        settings: PrompterSettings,
        panelWidth: Double,
        panelHeight: Double
    ) -> Double {
        var preferred = min(max(settings.textSize, 16), 96)
        if settings.largerText {
            preferred = min(preferred * 1.25, 96)
        }
        guard settings.autoFitText else { return preferred }
        let column = PanelChrome.column(panelWidth: panelWidth, margin: settings.margin).width
        var size = preferred
        while size > minimumFontSize + 0.01 {
            let average = TextMetrics.width(
                of: "abcdefghijklmnopqrstuvwxyz",
                fontSize: size,
                tracking: settings.letterSpacing
            ) / 26
            let lineHeight = size * (1 + settings.lineSpacing)
            let fitsLine = column >= average * 18
            let fitsHeight = lineHeight <= max(48, panelHeight * 0.58)
            let glyph = TextMetrics.width(of: "M", fontSize: size, tracking: 0)
            if glyph <= column && fitsLine && fitsHeight {
                break
            }
            size = max(minimumFontSize, size - 0.5)
        }
        return size
    }

    public static func wrap(
        _ text: String,
        maxWidth: Double,
        fontSize: Double,
        tracking: Double
    ) -> [MeasuredLine] {
        let limit = max(maxWidth, 1)
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if words.isEmpty {
            return []
        }
        var lines: [MeasuredLine] = []
        var current = ""

        func commit() {
            guard !current.isEmpty else { return }
            lines.append(
                MeasuredLine(
                    text: current,
                    width: TextMetrics.width(of: current, fontSize: fontSize, tracking: tracking)
                )
            )
            current = ""
        }

        for word in words {
            let candidate = current.isEmpty ? word : current + " " + word
            if TextMetrics.width(of: candidate, fontSize: fontSize, tracking: tracking) <= limit + 0.01 {
                current = candidate
                continue
            }
            commit()
            if TextMetrics.width(of: word, fontSize: fontSize, tracking: tracking) <= limit + 0.01 {
                current = word
                continue
            }
            let pieces = hyphenate(word, maxWidth: limit, fontSize: fontSize, tracking: tracking)
            if pieces.count > 1 {
                lines.append(contentsOf: pieces.dropLast())
            }
            current = pieces.last?.text ?? ""
        }
        commit()
        return lines
    }

    public static func readingGuide(
        viewport: Double,
        preferred: Double,
        fade: Double,
        lineHeight: Double
    ) -> Double {
        let view = max(viewport, 1)
        let fadeAmount = min(max(fade, 0), 1)
        let top = fadeAmount * min(72, view * 0.22)
        let bottom = fadeAmount * min(96, view * 0.30)
        let lower = top + 2
        let upper = max(lower, view - bottom - max(lineHeight, 1) - 2)
        return min(max(preferred, lower), upper)
    }

    public static func lineFullyVisible(
        lineTop: Double,
        lineHeight: Double,
        offset: Double,
        viewport: Double,
        topGuard: Double,
        bottomGuard: Double
    ) -> Bool {
        let top = offset + topGuard
        let bottom = offset + viewport - bottomGuard
        return lineTop + 0.5 >= top && lineTop + lineHeight <= bottom + 0.5
    }

    private static func hyphenate(
        _ word: String,
        maxWidth: Double,
        fontSize: Double,
        tracking: Double
    ) -> [MeasuredLine] {
        let chars = Array(word)
        if chars.isEmpty { return [] }
        var lines: [MeasuredLine] = []
        var start = 0
        while start < chars.count {
            var best = start + 1
            var end = start + 1
            while end <= chars.count {
                let slice = String(chars[start..<end])
                let shown = end < chars.count ? slice + "-" : slice
                let measured = TextMetrics.width(of: shown, fontSize: fontSize, tracking: tracking)
                if measured <= maxWidth + 0.01 {
                    best = end
                    end += 1
                } else {
                    break
                }
            }
            if best <= start {
                best = min(start + 1, chars.count)
            }
            let slice = String(chars[start..<best])
            let shown = best < chars.count ? slice + "-" : slice
            lines.append(
                MeasuredLine(
                    text: shown,
                    width: TextMetrics.width(of: shown, fontSize: fontSize, tracking: tracking)
                )
            )
            start = best
        }
        return lines
    }
}

public enum PromptBlockRole: String, Equatable, Sendable {
    case text
    case heading
    case divider
    case blank
    case ending
}

public struct PromptBlock: Equatable, Sendable, Identifiable {
    public var id: Int
    public var sourceID: Int
    public var role: PromptBlockRole
    public var text: String
    public var y: Double
    public var height: Double
    public var width: Double

    public init(
        id: Int,
        sourceID: Int,
        role: PromptBlockRole,
        text: String,
        y: Double,
        height: Double,
        width: Double
    ) {
        self.id = id
        self.sourceID = sourceID
        self.role = role
        self.text = text
        self.y = y
        self.height = height
        self.width = width
    }
}

public struct PromptLayout: Equatable, Sendable {
    public var fontSize: Double
    public var contentWidth: Double
    public var inset: Double
    public var lineHeight: Double
    public var guide: Double
    public var blocks: [PromptBlock]
    public var height: Double
    public var cueY: [Int: Double]

    public init(
        fontSize: Double,
        contentWidth: Double,
        inset: Double,
        lineHeight: Double,
        guide: Double,
        blocks: [PromptBlock],
        height: Double,
        cueY: [Int: Double]
    ) {
        self.fontSize = fontSize
        self.contentWidth = contentWidth
        self.inset = inset
        self.lineHeight = lineHeight
        self.guide = guide
        self.blocks = blocks
        self.height = height
        self.cueY = cueY
    }

    public func block(atContentY y: Double) -> PromptBlock? {
        var found: PromptBlock?
        for block in blocks where block.role == .text || block.role == .heading {
            if block.y <= y {
                found = block
            }
        }
        return found ?? blocks.first { $0.role == .text || $0.role == .heading }
    }
}

extension TextLayout {
    public static func layout(
        lines: [ScriptLine],
        settings: PrompterSettings,
        panelWidth: Double,
        panelHeight: Double,
        preferredInset: Double
    ) -> PromptLayout {
        let fontSize = fittedSize(settings: settings, panelWidth: panelWidth, panelHeight: panelHeight)
        let column = PanelChrome.column(panelWidth: panelWidth, margin: settings.margin)
        let lineHeight = max(fontSize * (1 + settings.lineSpacing), fontSize)
        let guide = readingGuide(
            viewport: panelHeight,
            preferred: preferredInset,
            fade: settings.fade,
            lineHeight: lineHeight
        )
        var blocks: [PromptBlock] = []
        var cueY: [Int: Double] = [:]
        var cursor = guide
        var nextID = 1

        func append(_ block: PromptBlock) {
            blocks.append(block)
            if cueY[block.sourceID] == nil, block.role == .text || block.role == .heading || block.role == .divider {
                cueY[block.sourceID] = block.y
            }
            cursor += block.height
        }

        let readable = lines.contains { $0.kind == .text || $0.kind == .heading }
        if readable {
            for line in lines {
                switch line.kind {
                case .blank:
                    append(
                        PromptBlock(
                            id: nextID,
                            sourceID: line.id,
                            role: .blank,
                            text: "",
                            y: cursor,
                            height: fontSize * 0.45,
                            width: 0
                        )
                    )
                    nextID += 1
                case .divider:
                    append(
                        PromptBlock(
                            id: nextID,
                            sourceID: line.id,
                            role: .divider,
                            text: "",
                            y: cursor,
                            height: fontSize * 0.7,
                            width: 42
                        )
                    )
                    nextID += 1
                case .heading, .text:
                    let heading = line.kind == .heading
                    let size = heading ? fontSize * 0.72 : fontSize
                    let wrapped = wrap(
                        line.text,
                        maxWidth: column.width,
                        fontSize: size,
                        tracking: settings.letterSpacing
                    )
                    let rows = wrapped.isEmpty
                        ? [MeasuredLine(text: "", width: 0)]
                        : wrapped
                    for row in rows {
                        let height = heading ? lineHeight * 0.82 : lineHeight
                        append(
                            PromptBlock(
                                id: nextID,
                                sourceID: line.id,
                                role: heading ? .heading : .text,
                                text: row.text,
                                y: cursor,
                                height: height,
                                width: row.width
                            )
                        )
                        nextID += 1
                    }
                }
            }
            append(
                PromptBlock(
                    id: nextID,
                    sourceID: -1,
                    role: .ending,
                    text: "End",
                    y: cursor,
                    height: lineHeight,
                    width: TextMetrics.width(of: "End", fontSize: fontSize * 0.4, tracking: 1.4)
                )
            )
        } else {
            append(
                PromptBlock(
                    id: nextID,
                    sourceID: -1,
                    role: .text,
                    text: "This script is empty.",
                    y: cursor,
                    height: lineHeight,
                    width: TextMetrics.width(of: "This script is empty.", fontSize: fontSize * 0.7, tracking: 0)
                )
            )
        }

        let trailing = max(panelHeight - guide, lineHeight)
        let height = cursor + trailing
        return PromptLayout(
            fontSize: fontSize,
            contentWidth: column.width,
            inset: column.inset,
            lineHeight: lineHeight,
            guide: guide,
            blocks: blocks,
            height: height,
            cueY: cueY
        )
    }
}

public enum PanelClipHarness {
    public static let passage = """
    This sentence has to stay fully visible no matter how the window is sized.

    Supercalifragilisticexpialidocious belongs on the line without running past the edge.

    # Open
    Look into the lens and read every word of the line.
    """

    public static let sizes: [(name: String, width: Double, height: Double)] = [
        ("narrow", 240, 180),
        ("small", 320, 160),
        ("medium", 680, 300),
        ("large", 1400, 900),
    ]

    public static func failures(settings: PrompterSettings = .default) -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ message: String) {
            if !condition { failures.append(message) }
        }

        expect(PanelChrome.exteriorBleed == 0, "glow bleed must stay inside the panel")

        let parsed = ScriptMarkup.parse(passage)
        var narrowFont = 0.0
        var largeFont = 0.0
        for sample in sizes {
            let layout = TextLayout.layout(
                lines: parsed.lines,
                settings: settings,
                panelWidth: sample.width,
                panelHeight: sample.height,
                preferredInset: 36
            )
            let column = layout.contentWidth
            expect(layout.inset >= 6, "\(sample.name) inset \(layout.inset)")
            expect(column + layout.inset * 2 <= sample.width + 0.2, "\(sample.name) column exceeds panel")
            expect(layout.fontSize >= TextLayout.minimumFontSize - 0.01, "\(sample.name) font \(layout.fontSize)")
            expect(layout.fontSize <= settings.textSize + 0.01 || settings.largerText, "\(sample.name) grew past the chosen size")
            expect(layout.lineHeight < sample.height, "\(sample.name) line taller than the panel")
            for block in layout.blocks where block.role == .text || block.role == .heading || block.role == .ending {
                expect(block.width <= column + 0.6, "\(sample.name) line \(block.width) > \(column) “\(block.text)”")
                expect(!block.text.isEmpty || block.role == .ending, "\(sample.name) blank text line")
            }
            if let first = layout.blocks.first(where: { $0.role == .text }) {
                let fade = min(max(settings.fade, 0), 1)
                let top = fade * min(72, sample.height * 0.22)
                let bottom = fade * min(96, sample.height * 0.30)
                let visible = TextLayout.lineFullyVisible(
                    lineTop: first.y,
                    lineHeight: first.height,
                    offset: 0,
                    viewport: sample.height,
                    topGuard: top,
                    bottomGuard: bottom
                )
                expect(visible, "\(sample.name) reading line is clipped vertically")
            }
            let rebuilt = squash(layout.blocks.filter { $0.role == .text || $0.role == .heading }.map(\.text).joined())
            let source = squash(parsed.lines.filter { $0.kind == .text || $0.kind == .heading }.map(\.text).joined())
            expect(rebuilt == source, "\(sample.name) dropped or invented characters")
            if sample.name == "narrow" { narrowFont = layout.fontSize }
            if sample.name == "large" { largeFont = layout.fontSize }
        }
        expect(largeFont == settings.textSize, "large window should use the chosen size \(largeFont)")
        expect(narrowFont < settings.textSize, "narrow window should scale down from \(settings.textSize) to \(narrowFont)")
        expect(narrowFont >= TextLayout.minimumFontSize - 0.01, "narrow font \(narrowFont)")

        var fixed = settings
        fixed.autoFitText = false
        fixed.textSize = 40
        let locked = TextLayout.layout(
            lines: parsed.lines,
            settings: fixed,
            panelWidth: 320,
            panelHeight: 220,
            preferredInset: 28
        )
        expect(locked.fontSize == 40, "auto-fit off keeps 40, got \(locked.fontSize)")
        for block in locked.blocks where block.role == .text || block.role == .heading {
            expect(block.width <= locked.contentWidth + 0.6, "locked overflow \(block.text)")
        }

        let grown = TextLayout.fittedSize(settings: settings, panelWidth: 1400, panelHeight: 900)
        expect(grown == settings.textSize, "growing the window restores \(grown)")
        return failures
    }

    private static func squash(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace && $0 != "-" })
    }
}
