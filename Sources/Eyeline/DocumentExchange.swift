import AppKit
import CoreText
import Foundation
import PDFKit
import UniformTypeIdentifiers

enum DocumentKind: String, CaseIterable, Identifiable {
    case txt
    case md
    case rtf
    case docx
    case pdf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .txt: "Plain Text"
        case .md: "Markdown"
        case .rtf: "Rich Text"
        case .docx: "Word"
        case .pdf: "PDF"
        }
    }

    var contentType: UTType {
        switch self {
        case .txt: .plainText
        case .md: UTType(filenameExtension: "md") ?? .plainText
        case .rtf: .rtf
        case .docx: UTType(filenameExtension: "docx") ?? .data
        case .pdf: .pdf
        }
    }

    var pathExtension: String { rawValue }

    static func matching(_ url: URL) -> DocumentKind? {
        switch url.pathExtension.lowercased() {
        case "txt", "text": .txt
        case "md", "markdown": .md
        case "rtf": .rtf
        case "docx": .docx
        case "pdf": .pdf
        default: nil
        }
    }

    static var importTypes: [UTType] {
        var types: [UTType] = [.plainText, .utf8PlainText, .rtf, .pdf]
        for ext in ["md", "markdown", "txt", "docx"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        return types
    }
}

enum DocumentExchange {
    static func read(url: URL) throws -> String {
        let ext = url.pathExtension.lowercased()
        if ext == "rtf" {
            let attributed = try NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
            return attributed.string
        }
        if ext == "docx" {
            if let attributed = try? NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                documentAttributes: nil
            ), !attributed.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return attributed.string
            }
            return try readDocxFallback(url)
        }
        if ext == "pdf" {
            guard let document = PDFDocument(url: url), let text = document.string, !text.isEmpty else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return text
        }
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return try String(contentsOf: url, encoding: .utf16)
    }

    static func write(title: String, body: String, to url: URL, kind: DocumentKind) throws {
        switch kind {
        case .txt, .md:
            try body.data(using: .utf8)?.write(to: url, options: .atomic)
        case .rtf:
            let attributed = NSAttributedString(string: body, attributes: [
                .font: NSFont.systemFont(ofSize: 13),
            ])
            let range = NSRange(location: 0, length: attributed.length)
            let data = try attributed.data(
                from: range,
                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
            )
            try data.write(to: url, options: .atomic)
        case .docx:
            try writeDocx(title: title, body: body, to: url)
        case .pdf:
            try writePDF(title: title, body: body, to: url)
        }
    }

    private static func readDocxFallback(_ url: URL) throws -> String {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-o", "-q", url.path, "word/document.xml", "-d", directory.path]
        try task.run()
        task.waitUntilExit()
        let xmlURL = directory.appendingPathComponent("word/document.xml")
        let xml = try String(contentsOf: xmlURL, encoding: .utf8)
        return plainText(fromDocxXML: xml)
    }

    static func plainText(fromDocxXML xml: String) -> String {
        var text = ""
        var index = xml.startIndex
        while let open = xml.range(of: "<w:t", range: index..<xml.endIndex) {
            guard let close = xml.range(of: ">", range: open.upperBound..<xml.endIndex),
                  let end = xml.range(of: "</w:t>", range: close.upperBound..<xml.endIndex) else { break }
            let raw = xml[close.upperBound..<end.lowerBound]
            text += decodeXML(String(raw))
            index = end.upperBound
            if xml[index...].hasPrefix("<w:p") || xml[end.upperBound...].contains("<w:p") {
                // Paragraph breaks are inserted when the next tag is a paragraph.
            }
        }
        if text.isEmpty { return text }
        var paragraphs: [String] = []
        var cursor = xml.startIndex
        while let paragraph = xml.range(of: "<w:p", range: cursor..<xml.endIndex) {
            guard let end = xml.range(of: "</w:p>", range: paragraph.upperBound..<xml.endIndex) else { break }
            let slice = xml[paragraph.lowerBound..<end.upperBound]
            paragraphs.append(plainTextRuns(in: String(slice)))
            cursor = end.upperBound
        }
        let joined = paragraphs.joined(separator: "\n")
        return joined.isEmpty ? text : joined
    }

    private static func plainTextRuns(in paragraph: String) -> String {
        var text = ""
        var index = paragraph.startIndex
        while let open = paragraph.range(of: "<w:t", range: index..<paragraph.endIndex) {
            guard let close = paragraph.range(of: ">", range: open.upperBound..<paragraph.endIndex),
                  let end = paragraph.range(of: "</w:t>", range: close.upperBound..<paragraph.endIndex) else { break }
            text += decodeXML(String(paragraph[close.upperBound..<end.lowerBound]))
            index = end.upperBound
        }
        return text
    }

    private static func decodeXML(_ raw: String) -> String {
        raw.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func writeDocx(title: String, body: String, to url: URL) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let word = directory.appendingPathComponent("word", isDirectory: true)
        let rels = directory.appendingPathComponent("_rels", isDirectory: true)
        try FileManager.default.createDirectory(at: word, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: rels, withIntermediateDirectories: true)
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
        </Types>
        """
        let relationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        </Relationships>
        """
        let paragraphs = body.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            "<w:p><w:r><w:t xml:space=\"preserve\">\(escapeXML(String(line)))</w:t></w:r></w:p>"
        }.joined()
        let document = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        <w:body>\(paragraphs)<w:sectPr><w:titlePg/></w:sectPr></w:body>
        </w:document>
        """
        try contentTypes.write(to: directory.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)
        try relationships.write(to: rels.appendingPathComponent(".rels"), atomically: true, encoding: .utf8)
        try document.write(to: word.appendingPathComponent("document.xml"), atomically: true, encoding: .utf8)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        task.arguments = ["-X", "-q", "-r", url.path, "[Content_Types].xml", "_rels", "word"]
        task.currentDirectoryURL = directory
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        _ = title
    }

    private static func writePDF(title: String, body: String, to url: URL) throws {
        var media = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &media, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let text = title.isEmpty ? body : title + "\n\n" + body
        let attributed = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.black,
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        var remaining = CFRange(location: 0, length: attributed.length)
        while remaining.location < attributed.length {
            context.beginPDFPage(nil)
            let inset = media.insetBy(dx: 54, dy: 54)
            let path = CGPath(rect: inset, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, remaining, path, nil)
            CTFrameDraw(frame, context)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length <= 0 { break }
            remaining.location += visible.length
            remaining.length = attributed.length - remaining.location
            context.endPDFPage()
        }
        context.closePDF()
    }

    private static func escapeXML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
