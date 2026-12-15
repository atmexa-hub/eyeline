import Foundation

public struct LayoutMetrics: Equatable, Sendable {
    public var containerWidth: Double
    public var viewportHeight: Double
    public var fontSize: Double
    public var minimumFontSize: Double
    public var widthFactor: Double
    public var letterSpacing: Double
    public var lineSpacing: Double
    public var margin: Double
    public var autoFit: Bool

    public init(
        containerWidth: Double,
        viewportHeight: Double,
        fontSize: Double,
        minimumFontSize: Double = 12,
        widthFactor: Double = 1,
        letterSpacing: Double = 0,
        lineSpacing: Double = 1.32,
        margin: Double = 28,
        autoFit: Bool = true
    ) {
        self.containerWidth = containerWidth
        self.viewportHeight = viewportHeight
        self.fontSize = fontSize
        self.minimumFontSize = minimumFontSize
        self.widthFactor = widthFactor
        self.letterSpacing = letterSpacing
        self.lineSpacing = lineSpacing
        self.margin = margin
        self.autoFit = autoFit
    }
}

public struct LayoutResult: Equatable, Sendable {
    public var fontSize: Double
    public var lineHeight: Double
    public var margin: Double
    public var contentWidth: Double
    public var lines: [String]

    public init(fontSize: Double, lineHeight: Double, margin: Double, contentWidth: Double, lines: [String]) {
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.margin = margin
        self.contentWidth = contentWidth
        self.lines = lines
    }
}

public struct WordSpan: Equatable, Sendable {
    public var text: String
    public var x: Double
    public var width: Double

    public init(text: String, x: Double, width: Double) {
        self.text = text
        self.x = x
        self.width = width
    }
}

public struct GuidePlacement: Equatable, Sendable {
    public var guide: Double
    public var bandTop: Double
    public var bandHeight: Double
    public var fadeTop: Double
    public var fadeBottom: Double
    public var fullyVisible: Bool

    public init(
        guide: Double,
        bandTop: Double,
        bandHeight: Double,
        fadeTop: Double,
        fadeBottom: Double,
        fullyVisible: Bool
    ) {
        self.guide = guide
        self.bandTop = bandTop
        self.bandHeight = bandHeight
        self.fadeTop = fadeTop
        self.fadeBottom = fadeBottom
        self.fullyVisible = fullyVisible
    }
}

public enum TextLayout {
    /// A break we inserted. The prompter draws it as a hyphen; reconstruction strips it.
    public static let softBreak: Character = "\u{00AD}"

    /// One size for a whole script, so a long word scales every line together and a wider panel scales them back up.
    public static func unifiedFontSize(lines: [String], metrics: LayoutMetrics) -> Double {
        let seeds = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !seeds.isEmpty else { return max(metrics.fontSize, 1) }
        var size = max(metrics.fontSize, 1)
        for line in seeds {
            var trial = metrics
            trial.fontSize = size
            size = min(size, layout(text: line, metrics: trial).fontSize)
        }
        return size
    }

    public static func layout(text: String, metrics: LayoutMetrics) -> LayoutResult {
        let container = max(metrics.containerWidth, 1)
        let requested = max(metrics.fontSize, 1)
        let minimum = min(max(metrics.minimumFontSize, 8), requested)
        let spacing = min(max(metrics.lineSpacing, 0.9), 2.4)
        var size = requested

        if metrics.autoFit {
            size = largestComfortableSize(text: text, metrics: metrics, requested: requested, minimum: minimum, spacing: spacing)
        }
        size = sizeThatFitsOneGlyph(text: text, metrics: metrics, starting: size, minimum: minimum, spacing: spacing)

        let box = measureBox(container: container, margin: metrics.margin)
        let lines = wrap(
            text: text,
            contentWidth: box.content,
            fontSize: size,
            letterSpacing: metrics.letterSpacing,
            factor: metrics.widthFactor
        )
        return LayoutResult(
            fontSize: size,
            lineHeight: size * spacing,
            margin: box.margin,
            contentWidth: box.content,
            lines: lines.isEmpty ? [""] : lines
        )
    }

    public static func lineWidth(
        _ line: String,
        fontSize: Double,
        letterSpacing: Double,
        factor: Double
    ) -> Double {
        var width = 0.0
        for character in line {
            width += unitWidth(character, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
        }
        return width
    }

    public static func wordSpans(
        in line: String,
        fontSize: Double,
        letterSpacing: Double,
        factor: Double
    ) -> [WordSpan] {
        var spans: [WordSpan] = []
        var cursor = 0.0
        var token = ""
        var tokenStart = 0.0
        func flush() {
            guard !token.isEmpty else { return }
            let width = lineWidth(token, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            spans.append(WordSpan(text: token, x: tokenStart, width: width))
            token = ""
        }
        for character in line {
            let piece = unitWidth(character, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            if character == " " || character == softBreak {
                flush()
                cursor += piece
                tokenStart = cursor
            } else {
                if token.isEmpty { tokenStart = cursor }
                token.append(character)
                cursor += piece
            }
        }
        flush()
        return spans
    }

    public static func wordIndex(spans: [WordSpan], progress: Double) -> Int {
        guard !spans.isEmpty else { return 0 }
        let clamped = min(max(progress, 0), 0.999)
        let total = max(spans.last.map { $0.x + $0.width } ?? 1, 1)
        let target = clamped * total
        for (index, span) in spans.enumerated() where target <= span.x + span.width {
            return index
        }
        return spans.count - 1
    }

    /// The first line is padded so it already sits on the marker. The opening offset is therefore zero.
    /// A measured line position must not be subtracted from the marker: that measurement is often still
    /// in screen coordinates, or from the small countdown window, and scrolls the script down by several rows.
    public static func openingOffset(firstLineTop: Double, guide: Double) -> Double {
        if abs(firstLineTop - guide) <= max(guide, 1) * 0.35 {
            return 0
        }
        return 0
    }

    /// Scrolling stays off through the countdown and until the panel has finished opening at its real size.
    public static func mayAdvance(isLive: Bool, holdingOpeningLine: Bool) -> Bool {
        isLive && !holdingOpeningLine
    }

    /// True when the first line covers the reading marker at this offset.
    public static func openingLineIsOnMarker(
        firstLineTop: Double,
        lineHeight: Double,
        guide: Double,
        offset: Double
    ) -> Bool {
        let top = firstLineTop - offset
        return top <= guide + 0.6 && top + max(lineHeight, 1) >= guide - 0.6
    }

    public static func placeGuide(
        viewport: Double,
        lineHeight: Double,
        fadeAmount: Double,
        visibleLines: Int
    ) -> GuidePlacement {
        let viewport = max(viewport, 1)
        let line = max(lineHeight, 1)
        let fade = min(max(fadeAmount, 0), 1)
        var fadeTop = viewport * 0.16 * fade
        var fadeBottom = viewport * 0.22 * fade
        var band = line
        if visibleLines > 0 {
            let spare = max(0, viewport - line * Double(visibleLines))
            fadeTop = min(fadeTop, spare * 0.42)
            fadeBottom = min(fadeBottom, spare * 0.58)
        }
        var guardrail = 0
        while fadeTop + fadeBottom + band > viewport, guardrail < 14 {
            fadeTop *= 0.65
            fadeBottom *= 0.65
            if fadeTop + fadeBottom < 0.5 {
                fadeTop = 0
                fadeBottom = 0
                break
            }
            guardrail += 1
        }
        if band > viewport {
            band = viewport
            fadeTop = 0
            fadeBottom = 0
        }
        let clearBottom = viewport - fadeBottom
        var bandTop = viewport * 0.30
        if bandTop < fadeTop { bandTop = fadeTop }
        if bandTop + band > clearBottom { bandTop = max(0, clearBottom - band) }
        if bandTop < 0 { bandTop = 0 }
        if bandTop + band > viewport { bandTop = max(0, viewport - band) }
        let guide = bandTop + band * 0.5
        let fullyVisible = bandTop >= -0.01 && bandTop + band <= viewport + 0.01
        return GuidePlacement(
            guide: guide,
            bandTop: bandTop,
            bandHeight: band,
            fadeTop: fadeTop,
            fadeBottom: fadeBottom,
            fullyVisible: fullyVisible
        )
    }

    public static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    /// Seconds to scroll a script at `pointsPerSecond`, using the same wrap the panel uses.
    public static func readSeconds(text: String, metrics: LayoutMetrics, pointsPerSecond: Double) -> Double {
        guard pointsPerSecond > 1 else { return 0 }
        let rows = text.split(whereSeparator: \.isNewline)
        if rows.isEmpty { return 0 }
        var height = 0.0
        for row in rows {
            let laid = layout(text: String(row), metrics: metrics)
            let count = max(laid.lines.filter { !$0.isEmpty }.count, row.trimmingCharacters(in: .whitespaces).isEmpty ? 1 : laid.lines.count)
            height += Double(count) * laid.lineHeight
        }
        return height / pointsPerSecond
    }

    public static func displayLine(_ line: String) -> String {
        line.replacingOccurrences(of: String(softBreak), with: "-")
    }

    /// Joins wrapped rows back into the original words. Inserted breaks disappear; source spaces do not.
    public static func reconstruct(_ lines: [String]) -> String {
        var result = ""
        var glue = false
        for line in lines {
            for part in line.split(separator: " ", omittingEmptySubsequences: true) {
                let raw = String(part)
                let broken = raw.hasSuffix(String(softBreak))
                let cleaned = raw.replacingOccurrences(of: String(softBreak), with: "")
                if glue {
                    result += cleaned
                } else {
                    if !result.isEmpty { result += " " }
                    result += cleaned
                }
                glue = broken
            }
        }
        return result
    }

    /// Failures are empty when every audited size keeps its lines inside the panel and the reading band on screen.
    public static func auditFailures() -> [String] {
        var failures: [String] = []
        let sample = "Look into the lens and read this sentence without losing a single word at the edge."
        let monster = "The uncharacteristically long token teleprompterization should stay inside."
        let widths: [Double] = [160, 280, 420, 680, 1100]
        let viewports: [Double] = [140, 300, 640]
        for width in widths {
            for viewport in viewports {
                for autoFit in [true, false] {
                    let metrics = LayoutMetrics(
                        containerWidth: width,
                        viewportHeight: viewport,
                        fontSize: 36,
                        minimumFontSize: 12,
                        widthFactor: 1.04,
                        letterSpacing: 0.2,
                        lineSpacing: 1.32,
                        margin: 28,
                        autoFit: autoFit
                    )
                    for text in [sample, monster] {
                        let result = layout(text: text, metrics: metrics)
                        if result.margin < 8 {
                            failures.append("padding \(result.margin) at \(width)×\(viewport)")
                        }
                        if result.margin * 2 + result.contentWidth > width + 0.05 {
                            failures.append("column exceeds the panel at \(width)")
                        }
                        if result.fontSize - metrics.fontSize > 0.01 {
                            failures.append("font grew past the chosen size")
                        }
                        for line in result.lines {
                            let measured = lineWidth(line, fontSize: result.fontSize, letterSpacing: metrics.letterSpacing, factor: metrics.widthFactor)
                            if measured > result.contentWidth + 0.05 {
                                failures.append("line \(measured) exceeds \(result.contentWidth) in \(width)×\(viewport) auto \(autoFit): \(line)")
                            }
                        }
                        let expected = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                        let got = reconstruct(result.lines)
                        if got != expected {
                            failures.append("rebuild mismatch “\(got)” vs “\(expected)”")
                        }
                        if autoFit, result.lineHeight > viewport + 0.5, result.fontSize > metrics.minimumFontSize + 0.2 {
                            failures.append("line \(result.lineHeight) taller than viewport \(viewport)")
                        }
                    }
                }
            }
        }
        let wide = layout(text: "Hello there", metrics: LayoutMetrics(
            containerWidth: 1000,
            viewportHeight: 400,
            fontSize: 32,
            autoFit: true
        ))
        if abs(wide.fontSize - 32) > 0.2 {
            failures.append("wide panel did not restore the chosen size \(wide.fontSize)")
        }
        let narrow = layout(text: monster, metrics: LayoutMetrics(
            containerWidth: 160,
            viewportHeight: 220,
            fontSize: 36,
            margin: 28,
            autoFit: true
        ))
        if narrow.fontSize >= 36 - 0.2 && !narrow.lines.contains(where: { $0.contains(softBreak) }) {
            failures.append("narrow panel neither scaled nor hyphenated")
        }
        for viewport in [120.0, 180, 300, 800] {
            for line in [18.0, 40, 64] {
                let placed = placeGuide(viewport: viewport, lineHeight: line, fadeAmount: 0.85, visibleLines: 0)
                if !placed.fullyVisible {
                    failures.append("guide clipped at viewport \(viewport) line \(line)")
                }
                if placed.bandTop + 0.01 < placed.fadeTop && placed.fadeTop > 0.5 {
                    failures.append("band sits inside the top fade")
                }
                if placed.bandTop + placed.bandHeight > viewport - placed.fadeBottom + 0.6 && placed.fadeBottom > 0.5 {
                    failures.append("band sits inside the bottom fade")
                }
            }
        }
        return failures
    }

    private struct Box {
        var margin: Double
        var content: Double
    }

    private static func measureBox(container: Double, margin requested: Double) -> Box {
        var margin = min(max(requested, 0), container / 2)
        var content = container - margin * 2
        if content < 48 {
            margin = max(8, min(margin, (container - 36) / 2))
            if margin < 8 { margin = max(4, container * 0.06) }
            content = max(8, container - margin * 2)
        }
        return Box(margin: margin, content: content)
    }

    private static func largestComfortableSize(
        text: String,
        metrics: LayoutMetrics,
        requested: Double,
        minimum: Double,
        spacing: Double
    ) -> Double {
        if fits(text: text, metrics: metrics, size: requested, spacing: spacing, allowHyphen: false) {
            return requested
        }
        var low = minimum
        var high = requested
        var best = minimum
        var steps = 0
        while high - low > 0.35, steps < 18 {
            let mid = (low + high) / 2
            if fits(text: text, metrics: metrics, size: mid, spacing: spacing, allowHyphen: false) {
                best = mid
                low = mid
            } else {
                high = mid
            }
            steps += 1
        }
        if fits(text: text, metrics: metrics, size: low, spacing: spacing, allowHyphen: false) {
            best = max(best, low)
        }
        return min(max(best, minimum), requested)
    }

    private static func sizeThatFitsOneGlyph(
        text: String,
        metrics: LayoutMetrics,
        starting: Double,
        minimum: Double,
        spacing: Double
    ) -> Double {
        var size = starting
        var steps = 0
        while size > minimum, steps < 40 {
            let box = measureBox(container: metrics.containerWidth, margin: metrics.margin)
            let lines = wrap(
                text: text,
                contentWidth: box.content,
                fontSize: size,
                letterSpacing: metrics.letterSpacing,
                factor: metrics.widthFactor
            )
            let widest = lines.map {
                lineWidth($0, fontSize: size, letterSpacing: metrics.letterSpacing, factor: metrics.widthFactor)
            }.max() ?? 0
            let tooTall = metrics.viewportHeight > 1 && size * spacing > metrics.viewportHeight - 8
            if widest <= box.content + 0.05, !tooTall {
                return size
            }
            size = max(minimum, size - 0.5)
            steps += 1
        }
        return max(size, minimum)
    }

    private static func fits(
        text: String,
        metrics: LayoutMetrics,
        size: Double,
        spacing: Double,
        allowHyphen: Bool
    ) -> Bool {
        if metrics.viewportHeight > 1, size * spacing > metrics.viewportHeight - 8 {
            return false
        }
        let box = measureBox(container: metrics.containerWidth, margin: metrics.margin)
        let words = tokens(in: text)
        for word in words where !word.isEmpty {
            let width = lineWidth(word, fontSize: size, letterSpacing: metrics.letterSpacing, factor: metrics.widthFactor)
            if width > box.content + 0.05 {
                if allowHyphen { continue }
                return false
            }
        }
        return true
    }

    private static func wrap(
        text: String,
        contentWidth: Double,
        fontSize: Double,
        letterSpacing: Double,
        factor: Double
    ) -> [String] {
        let contentWidth = max(contentWidth, 1)
        let words = tokens(in: text)
        if words.isEmpty { return [""] }
        var lines: [String] = []
        var current = ""
        func appendWordPiece(_ piece: String) {
            let candidate = current.isEmpty ? piece : current + " " + piece
            let candidateWidth = lineWidth(candidate, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            if candidateWidth <= contentWidth + 0.05 || current.isEmpty {
                if candidateWidth <= contentWidth + 0.05 {
                    current = candidate
                    return
                }
            }
            if !current.isEmpty {
                lines.append(current)
                current = ""
            }
            let alone = lineWidth(piece, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            if alone <= contentWidth + 0.05 {
                current = piece
            } else {
                let broken = breakApart(piece, contentWidth: contentWidth, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
                if broken.count > 1 {
                    lines.append(contentsOf: broken.dropLast())
                }
                current = broken.last ?? ""
            }
        }
        for word in words {
            let whole = lineWidth(word, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            if whole <= contentWidth + 0.05 {
                appendWordPiece(word)
            } else {
                let pieces = breakApart(word, contentWidth: contentWidth, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
                for piece in pieces {
                    appendWordPiece(piece)
                }
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    private static func breakApart(
        _ word: String,
        contentWidth: Double,
        fontSize: Double,
        letterSpacing: Double,
        factor: Double
    ) -> [String] {
        var pieces: [String] = []
        var rest = word
        var guardrail = 0
        while !rest.isEmpty, guardrail < 400 {
            guardrail += 1
            let whole = lineWidth(rest, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
            if whole <= contentWidth + 0.05 {
                pieces.append(rest)
                break
            }
            let characters = Array(rest)
            var cut = characters.count - 1
            var found = false
            while cut > 0 {
                let prefix = String(characters.prefix(cut)) + String(softBreak)
                let width = lineWidth(prefix, fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
                if width <= contentWidth + 0.05 {
                    pieces.append(prefix)
                    rest = String(characters.dropFirst(cut))
                    found = true
                    break
                }
                cut -= 1
            }
            if !found {
                let one = String(characters.prefix(1))
                pieces.append(one)
                rest = String(characters.dropFirst(1))
            }
        }
        return pieces
    }

    private static func tokens(in text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public static func unitWidth(
        _ character: Character,
        fontSize: Double,
        letterSpacing: Double,
        factor: Double
    ) -> Double {
        if character == softBreak {
            return unitWidth("-", fontSize: fontSize, letterSpacing: letterSpacing, factor: factor)
        }
        let base: Double
        switch character {
        case " ", "\t":
            base = 0.33
        case "i", "l", "I", "j", "t", ".", ",", "'", "|", "!", ":", ";":
            base = 0.32
        case "m", "w", "M", "W", "@", "%":
            base = 0.94
        case "r", "f", "s", "c", "z":
            base = 0.46
        default:
            if character.unicodeScalars.contains(where: { $0.properties.isEmoji }) {
                base = 1.05
            } else if String(character).uppercased() == String(character), String(character).lowercased() != String(character) {
                base = 0.72
            } else {
                base = 0.56
            }
        }
        return fontSize * base * max(factor, 0.5) + letterSpacing
    }
}
