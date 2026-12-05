import Foundation

public struct ScriptLine: Hashable, Identifiable, Sendable {
    public enum Kind: Hashable, Sendable {
        case text
        case heading
        case divider
        case blank
    }

    public let id: Int
    public let utf16Offset: Int
    public let text: String
    public let kind: Kind
    public let cueID: Int?

    public init(id: Int, utf16Offset: Int, text: String, kind: Kind, cueID: Int?) {
        self.id = id
        self.utf16Offset = utf16Offset
        self.text = text
        self.kind = kind
        self.cueID = cueID
    }
}

public struct Cue: Hashable, Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let utf16Offset: Int

    public init(id: Int, title: String, utf16Offset: Int) {
        self.id = id
        self.title = title
        self.utf16Offset = utf16Offset
    }
}

public struct ParsedScript: Hashable, Sendable {
    public var lines: [ScriptLine]
    public var cues: [Cue]

    public init(lines: [ScriptLine], cues: [Cue]) {
        self.lines = lines
        self.cues = cues
    }

    public func cue(atUTF16 location: Int) -> Cue? {
        var current: Cue?
        for cue in cues where cue.utf16Offset <= location {
            current = cue
        }
        return current
    }
}

public enum ScriptMarkup {
    public static func parse(_ text: String) -> ParsedScript {
        let raws = splitLines(text)
        if raws.isEmpty {
            return ParsedScript(lines: [], cues: [])
        }

        var cueIndexes: [Int] = []
        var titles: [Int: String] = [:]

        for index in raws.indices {
            switch classify(raws[index].content) {
            case .heading(let title):
                cueIndexes.append(index)
                titles[index] = title
            case .divider:
                if let next = nextContentIndex(in: raws, after: index),
                   case .heading = classify(raws[next].content) {
                    continue
                }
                cueIndexes.append(index)
                titles[index] = titleAfterDivider(in: raws, after: index)
            case .text, .blank:
                break
            }
        }

        if let first = cueIndexes.first, first > 0, hasReadableText(in: raws, through: first) {
            cueIndexes.insert(0, at: 0)
            titles[0] = firstText(in: raws, through: first) ?? "Start"
        } else if cueIndexes.isEmpty, hasReadableText(in: raws, through: raws.count) {
            cueIndexes = [0]
            titles[0] = firstText(in: raws, through: raws.count) ?? "Script"
        }

        let cueSet = Set(cueIndexes)
        var active: Int?
        var cueForLine: [Int?] = Array(repeating: nil, count: raws.count)
        var cues: [Cue] = []

        for index in raws.indices {
            if cueSet.contains(index) {
                let offset = raws[index].offset
                let title = clip(titles[index] ?? "Cue")
                cues.append(Cue(id: offset, title: title, utf16Offset: offset))
                active = offset
            }
            cueForLine[index] = active
        }

        var lines: [ScriptLine] = []
        lines.reserveCapacity(raws.count)
        for index in raws.indices {
            let raw = raws[index]
            let kind: ScriptLine.Kind
            let display: String
            switch classify(raw.content) {
            case .blank:
                kind = .blank
                display = ""
            case .divider:
                kind = .divider
                display = ""
            case .heading(let title):
                kind = .heading
                display = title
            case .text(let value):
                kind = .text
                display = value
            }
            lines.append(
                ScriptLine(
                    id: raw.offset,
                    utf16Offset: raw.offset,
                    text: display,
                    kind: kind,
                    cueID: cueForLine[index] ?? nil
                )
            )
        }

        return ParsedScript(lines: lines, cues: cues)
    }

    public static func isHeadingLine(_ line: String) -> Bool {
        if case .heading = classify(line) { return true }
        return false
    }

    public static func isDividerLine(_ line: String) -> Bool {
        if case .divider = classify(line) { return true }
        return false
    }

    private struct RawLine {
        var offset: Int
        var content: String
    }

    private enum Mark {
        case text(String)
        case heading(String)
        case divider
        case blank
    }

    private static func splitLines(_ text: String) -> [RawLine] {
        let ns = text as NSString
        let count = ns.length
        if count == 0 { return [] }
        var lines: [RawLine] = []
        var index = 0
        while index < count {
            let start = index
            while index < count {
                let unit = ns.character(at: index)
                if unit == 10 || unit == 13 { break }
                index += 1
            }
            let content = ns.substring(with: NSRange(location: start, length: index - start))
            lines.append(RawLine(offset: start, content: content))
            if index >= count { break }
            if ns.character(at: index) == 13, index + 1 < count, ns.character(at: index + 1) == 10 {
                index += 2
            } else {
                index += 1
            }
        }
        return lines
    }

    private static func classify(_ content: String) -> Mark {
        let trimmed = content.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .blank }
        if isDivider(trimmed) { return .divider }
        if let title = headingTitle(trimmed) { return .heading(title) }
        return .text(trimmed)
    }

    private static func isDivider(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3 else { return false }
        guard let first = trimmed.first else { return false }
        guard first == "-" || first == "*" || first == "_" else { return false }
        return trimmed.allSatisfy { $0 == first }
    }

    private static func headingTitle(_ trimmed: String) -> String? {
        guard trimmed.first == "#" else { return nil }
        var hashes = 0
        for character in trimmed {
            if character == "#" {
                hashes += 1
            } else {
                break
            }
        }
        guard (1...6).contains(hashes) else { return nil }
        let title = trimmed.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "Untitled cue" : title
    }

    private static func nextContentIndex(in raws: [RawLine], after index: Int) -> Int? {
        var cursor = index + 1
        while cursor < raws.count {
            switch classify(raws[cursor].content) {
            case .blank, .divider:
                cursor += 1
            case .heading, .text:
                return cursor
            }
        }
        return nil
    }

    private static func titleAfterDivider(in raws: [RawLine], after index: Int) -> String {
        guard let next = nextContentIndex(in: raws, after: index) else { return "Cue" }
        switch classify(raws[next].content) {
        case .text(let value), .heading(let value):
            return value
        case .blank, .divider:
            return "Cue"
        }
    }

    private static func hasReadableText(in raws: [RawLine], through end: Int) -> Bool {
        for raw in raws.prefix(end) {
            if case .text = classify(raw.content) { return true }
        }
        return false
    }

    private static func firstText(in raws: [RawLine], through end: Int) -> String? {
        for raw in raws.prefix(end) {
            if case .text(let value) = classify(raw.content) { return value }
            if case .heading(let value) = classify(raw.content) { return value }
        }
        return nil
    }

    private static func clip(_ title: String) -> String {
        let collapsed = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if collapsed.count <= 48 { return collapsed }
        return String(collapsed.prefix(47)) + "…"
    }
}
